import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';

import '../../core/config/app_config.dart';
import '../../core/crash/crash_service.dart';
import '../session_store.dart';
import 'api_log_interceptor.dart';
import '../../core/network/api_endpoints.dart';

class ApiException implements Exception {
  const ApiException(this.code, this.message, {this.status, this.details});

  final String code;
  final String message;
  final int? status;
  final Object? details;

  /// Per-field messages of an `invalid_values` error, if any.
  Map<String, String> get fieldErrors {
    final fields = details is Map ? (details as Map)['fields'] : null;
    if (fields is! Map) return {};
    return {for (final e in fields.entries) '${e.key}': '${e.value}'};
  }

  /// Seconds from the `Retry-After` header of a rate-limited answer.
  int? get retryAfterSeconds {
    final d = details;
    if (d is! Map) return null;
    final raw = d['retryAfter'];
    final n = raw is num ? raw.ceil() : int.tryParse('$raw');
    return n != null && n > 0 ? n : null;
  }

  /// The field a `400 invalid` names in `error.details.field` (`org`, `name`).
  String? get fieldName {
    final d = details;
    final name = d is Map ? d['field'] : null;
    return name is String && name.isNotEmpty ? name : null;
  }

  bool get isUnauthorized => status == 401 || code == 'unauthenticated';

  @override
  String toString() => 'ApiException($code, $status)';
}

class ApiClient {
  ApiClient(
    this._session, {
    Dio? dio,
    this.retryDelays = const [
      Duration(milliseconds: 500),
      Duration(milliseconds: 1500),
    ],
  }) {
    _dio =
        dio ??
        Dio(
          BaseOptions(
            baseUrl: AppConfig.isConfigured
                ? AppConfig.apiBase
                : 'http://unconfigured.invalid',
            connectTimeout: const Duration(seconds: 30),
            receiveTimeout: const Duration(seconds: 30),
            contentType: Headers.jsonContentType,
          ),
        );
    _dio.interceptors.add(ApiLogInterceptor());
    final adapter = _dio.httpClientAdapter;
    if (adapter is IOHttpClientAdapter) {
      adapter.createHttpClient = () {
        final client = HttpClient();
        if (kDebugMode) {
          client.badCertificateCallback = (_, host, _) =>
              AppConfig.trustedHosts.contains(host);
        }
        return client;
      };
    }
  }

  /// Waits between the tries of an idempotent call that met a restarting
  /// server (503 or a dropped connection): two retries by default.
  final List<Duration> retryDelays;

  final SessionStore _session;
  late final Dio _dio;
  final _unauthorized = StreamController<void>.broadcast();

  /// Fires when a call made with the stored session token gets a 401.
  Stream<void> get unauthorized => _unauthorized.stream;

  /// For a call made outside this client (a file download) that the server
  /// refused with a 401 for the stored session token.
  void reportUnauthorized() => _unauthorized.add(null);

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
    String? bearer,
    Duration? timeout,
    bool shouldRetry = true,
  }) => _send(
    'GET',
    path,
    query: query,
    bearer: bearer,
    timeout: timeout,
    shouldRetry: shouldRetry,
  );

  /// A POST is never retried unless the caller says the call is safe to
  /// repeat (`shouldRetry`: only the sign-in start calls).
  Future<Map<String, dynamic>> post(
    String path, {
    Object? body,
    String? bearer,
    bool shouldRetry = false,
  }) => _send(
    'POST',
    path,
    body: body ?? <String, dynamic>{},
    bearer: bearer,
    shouldRetry: shouldRetry,
  );

  /// A call whose body and answer must never reach a crash report (a scanned
  /// document and what came out of it): tried once, nothing is reported.
  /// A cancelled one throws the code `cancelled`.
  Future<Map<String, dynamic>> unreported(
    String method,
    String path, {
    Object? body,
    String? contentType,
    int? contentLength,
    Duration? timeout,
    CancelToken? cancel,
  }) async {
    final token = _session.token;
    try {
      final response = await _dio.request<Object?>(
        path,
        data: body,
        cancelToken: cancel,
        options: Options(
          method: method,
          contentType: contentType,
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
            if (contentLength != null)
              Headers.contentLengthHeader: contentLength,
          },
          sendTimeout: timeout,
          receiveTimeout: timeout,
        ),
      );
      final data = response.data;
      if (data is Map && data['ok'] == true) {
        final inner = data['data'];
        return inner is Map ? inner.cast<String, dynamic>() : {};
      }
      throw ApiException(
        'bad_response',
        'Unexpected response',
        status: response.statusCode,
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) throw const ApiException('cancelled', '');
      throw _toException(e, null);
    }
  }

  bool _isRestart(DioException e) =>
      e.response?.statusCode == 503 ||
      e.type == DioExceptionType.connectionError ||
      e.error is SocketException;

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    String? bearer,
    Duration? timeout,
    bool shouldRetry = false,
  }) async {
    var tries = 0;
    while (true) {
      try {
        return await _attempt(
          method,
          path,
          body: body,
          query: query,
          bearer: bearer,
          timeout: timeout,
        );
      } on DioException catch (e, s) {
        if (shouldRetry && _isRestart(e) && tries < retryDelays.length) {
          await Future<void>.delayed(retryDelays[tries++]);
          continue;
        }
        final failure = _toException(e, bearer);
        CrashService.nonFatal(e, s);
        throw failure;
      }
    }
  }

  Future<Map<String, dynamic>> _attempt(
    String method,
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    String? bearer,
    Duration? timeout,
  }) async {
    final token = bearer ?? _session.token;
    final response = await _dio.request<Object?>(
      path,
      data: body,
      queryParameters: query,
      options: Options(
        method: method,
        headers: token == null ? null : {'Authorization': 'Bearer $token'},
        sendTimeout: timeout,
        receiveTimeout: timeout,
      ),
    );
    return _unwrap(response.data, response.statusCode);
  }

  ApiException _toException(DioException e, String? bearer) {
    final isSessionCall = bearer == null && _session.token != null;
    final data = e.response?.data;
    final status = e.response?.statusCode;
    final retryAfter = int.tryParse(
      e.response?.headers.value('retry-after') ?? '',
    );
    if (data is Map && data['ok'] == false) {
      final body = data['error'];
      final inBody = body is Map ? body['retryAfter'] : null;
      final given = body is Map ? body['details'] : null;
      final wait = inBody ?? retryAfter;
      final error = ApiException(
        '${body is Map ? body['code'] ?? 'error' : 'error'}',
        '${body is Map ? body['message'] ?? '' : ''}',
        status: status,
        details: wait == null
            ? given
            : {if (given is Map) ...given, 'retryAfter': wait},
      );
      if (isSessionCall &&
          error.isUnauthorized &&
          !_isCredentialRefusal(error.code)) {
        _unauthorized.add(null);
      }
      return error;
    }
    if (isSessionCall && status == 401) _unauthorized.add(null);
    if (status == 429) {
      return ApiException(
        'rate_limited',
        '',
        status: status,
        details: retryAfter == null ? null : {'retryAfter': retryAfter},
      );
    }
    return ApiException(
      'network',
      e.message ?? 'Network error',
      status: status,
    );
  }

  /// A 401 that answers a wrong code or password is about that attempt, not
  /// about the stored session.
  static bool _isCredentialRefusal(String code) =>
      code == 'otp_invalid' || code == 'invalid_credentials';

  Map<String, dynamic> _unwrap(Object? data, int? status) {
    if (data is Map && data['ok'] == true) {
      return (data['data'] as Map?)?.cast<String, dynamic>() ?? {};
    }
    final failure = ApiException(
      'bad_response',
      'Unexpected response',
      status: status,
    );
    CrashService.nonFatal(failure);
    throw failure;
  }

  Future<Map<String, dynamic>> enter(
    String identityToken,
    String enterprise,
    String deviceId,
  ) => post(
    ApiEndpoints.enter,
    body: {'enterprise': enterprise, 'deviceId': deviceId, 'client': 'mobile'},
    bearer: identityToken,
  );

  Future<Map<String, dynamic>> session() => get(ApiEndpoints.session);

  Future<Map<String, dynamic>> version(Duration timeout) =>
      get(ApiEndpoints.version, timeout: timeout, shouldRetry: false);

  Future<void> logout() async {
    await post(ApiEndpoints.logout);
  }
}
