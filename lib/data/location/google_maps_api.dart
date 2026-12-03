import 'package:dio/dio.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/models/models.dart';
import '../../core/network/google_endpoints.dart';
import 'maps_access.dart';

enum GoogleFailure {
  /// The key may not make this call.
  denied,
  quota,

  /// No answer.
  network,
  cancelled,
  other,
}

/// Either [value] or [failure].
class GoogleReply<T> {
  const GoogleReply.ok(T this.value) : failure = null;
  const GoogleReply.failed(GoogleFailure this.failure) : value = null;

  final T? value;
  final GoogleFailure? failure;

  /// Asking again in this app run would get the same answer.
  bool get isRefusal =>
      failure == GoogleFailure.denied || failure == GoogleFailure.quota;
}

/// Google Places (New) and Geocoding over their own client: no Connectum
/// token, header or interceptor ever reaches Google. A URL here carries the
/// key, a query or coordinates, so no request, answer or [DioException] is
/// ever logged: only the call's name and the kind of failure.
class GoogleMapsApi {
  GoogleMapsApi({Dio? dio}) : dio = dio ?? Dio() {
    this.dio.options
      ..connectTimeout = timeout
      ..sendTimeout = timeout
      ..receiveTimeout = timeout
      ..followRedirects = false
      ..validateStatus = (_) => true;
  }

  static const timeout = Duration(seconds: 8);
  static const maxSuggestions = 5;

  /// Suggestions near the map are preferred within this many metres.
  static const biasRadius = 20000.0;

  static const detailsFields = 'location,formattedAddress';

  final Dio dio;

  Future<GoogleReply<List<PlaceSuggestion>>> autocomplete(
    MapsAccess access, {
    required String input,
    required String sessionToken,
    required String language,
    GeoPlace? near,
    CancelToken? cancel,
  }) => _call(
    'autocomplete',
    () => dio.post<Object?>(
      GoogleEndpoints.placesAutocomplete,
      data: {
        'input': input,
        'sessionToken': sessionToken,
        'languageCode': language,
        if (near != null)
          'locationBias': {
            'circle': {
              'center': {'latitude': near.lat, 'longitude': near.lng},
              'radius': biasRadius,
            },
          },
      },
      options: Options(headers: _headers(access)),
      cancelToken: cancel,
    ),
    (body) {
      final list = body['suggestions'];
      final found = <PlaceSuggestion>[];
      for (final item in list is List ? list : const []) {
        final suggestion = _suggestion(item);
        if (suggestion != null) found.add(suggestion);
        if (found.length == maxSuggestions) break;
      }
      return GoogleReply.ok(found);
    },
  );

  Future<GoogleReply<GeoPlace>> placeDetails(
    MapsAccess access, {
    required String placeId,
    required String sessionToken,
    required String language,
  }) => _call(
    'details',
    () => dio.get<Object?>(
      GoogleEndpoints.placeDetails(placeId),
      queryParameters: {'sessionToken': sessionToken, 'languageCode': language},
      options: Options(
        headers: {..._headers(access), 'X-Goog-FieldMask': detailsFields},
      ),
    ),
    (body) {
      final at = body['location'];
      if (at is! Map) return const GoogleReply.failed(GoogleFailure.other);
      final lat = at['latitude'];
      final lng = at['longitude'];
      final place = GeoPlace.of(
        lat is num ? lat : null,
        lng is num ? lng : null,
        body['formattedAddress'],
      );
      return place == null
          ? const GoogleReply.failed(GoogleFailure.other)
          : GoogleReply.ok(place);
    },
  );

  /// The address at [place]; an empty one when Google knows none.
  Future<GoogleReply<String>> reverse(
    MapsAccess access, {
    required GeoPlace place,
    required String language,
  }) => _call(
    'reverse',
    () => dio.get<Object?>(
      GoogleEndpoints.reverseGeocode,
      queryParameters: {
        'latlng': '${place.lat},${place.lng}',
        'language': language,
        'key': access.key,
      },
      options: Options(headers: _headers(access)),
    ),
    (body) {
      switch (body['status']) {
        case 'OK':
          return GoogleReply.ok(_address(body['results']));
        case 'ZERO_RESULTS':
          return const GoogleReply.ok('');
        case 'REQUEST_DENIED':
          return const GoogleReply.failed(GoogleFailure.denied);
        case 'OVER_QUERY_LIMIT' || 'OVER_DAILY_LIMIT':
          return const GoogleReply.failed(GoogleFailure.quota);
        default:
          return const GoogleReply.failed(GoogleFailure.other);
      }
    },
  );

  static Map<String, String> _headers(MapsAccess access) => {
    'X-Goog-Api-Key': access.key,
    ...access.identityHeaders,
  };

  Future<GoogleReply<T>> _call<T>(
    String name,
    Future<Response<Object?>> Function() send,
    GoogleReply<T> Function(Map<dynamic, dynamic> body) read,
  ) async {
    GoogleReply<T> reply;
    try {
      final response = await send();
      final status = response.statusCode ?? 0;
      final body = response.data;
      if (status >= 200 && status < 300 && body is Map) {
        reply = read(body);
      } else {
        reply = GoogleReply.failed(_failureOf(status, body));
      }
    } on DioException catch (e) {
      reply = GoogleReply.failed(
        e.type == DioExceptionType.cancel
            ? GoogleFailure.cancelled
            : e.error is FormatException
            ? GoogleFailure.other
            : GoogleFailure.network,
      );
    } catch (e) {
      AppLog.w('google_maps', '$name failed: ${e.runtimeType}');
      return const GoogleReply.failed(GoogleFailure.other);
    }
    final failure = reply.failure;
    if (failure != null && failure != GoogleFailure.cancelled) {
      AppLog.w('google_maps', '$name failed: ${failure.name}');
    }
    return reply;
  }

  static GoogleFailure _failureOf(int status, Object? body) {
    final error = body is Map ? body['error'] : null;
    final code = error is Map ? error['status'] : null;
    final details = error is Map ? error['details'] : null;
    final isKeyProblem =
        details is List &&
        details.any((d) => d is Map && '${d['reason']}'.startsWith('API_KEY'));
    if (status == 429 || code == 'RESOURCE_EXHAUSTED') {
      return GoogleFailure.quota;
    }
    if (isKeyProblem ||
        status == 401 ||
        status == 403 ||
        code == 'PERMISSION_DENIED' ||
        code == 'UNAUTHENTICATED') {
      return GoogleFailure.denied;
    }
    return GoogleFailure.other;
  }

  static PlaceSuggestion? _suggestion(Object? item) {
    final p = item is Map ? item['placePrediction'] : null;
    if (p is! Map) return null;
    final id = p['placeId'];
    if (id is! String || id.isEmpty) return null;
    String textOf(Object? v) {
      final text = v is Map ? v['text'] : null;
      return text is String ? GeoPlace.cleanAddress(text) : '';
    }

    final format = p['structuredFormat'];
    var title = textOf(format is Map ? format['mainText'] : null);
    var detail = textOf(format is Map ? format['secondaryText'] : null);
    if (title.isEmpty) {
      title = textOf(p['text']);
      detail = '';
    }
    return title.isEmpty
        ? null
        : PlaceSuggestion(title: title, detail: detail, placeId: id);
  }

  /// The first address that is not only a plus code, else the first.
  static String _address(Object? results) {
    if (results is! List) return '';
    final found = results.whereType<Map<dynamic, dynamic>>().toList();
    bool isPlusCode(Map<dynamic, dynamic> r) {
      final types = r['types'];
      return types is List && types.contains('plus_code');
    }

    final best =
        found.where((r) => !isPlusCode(r)).firstOrNull ?? found.firstOrNull;
    final text = best?['formatted_address'];
    return text is String ? GeoPlace.cleanAddress(text) : '';
  }
}
