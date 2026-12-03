import 'dart:io';

import 'package:flutter/services.dart';

/// One record the App Clip saved in the shared App Group, exactly as the
/// native side holds it. Every field may be missing or of the wrong type;
/// [AppClipInviteImporter] decides whether it is usable.
class AppClipRecord {
  const AppClipRecord({this.version, this.id, this.url, this.receivedAtMs});

  final int? version;
  final String? id;
  final String? url;
  final int? receivedAtMs;
}

enum AppClipReadKind { record, none, failure }

/// What one read of the shared invite found. A failure (native storage
/// unavailable, not configured) is not the same as "no invite".
class AppClipRead {
  const AppClipRead.record(AppClipRecord this.record)
    : kind = AppClipReadKind.record,
      failure = null;
  const AppClipRead.none()
    : kind = AppClipReadKind.none,
      record = null,
      failure = null;
  const AppClipRead.failure(String this.failure)
    : kind = AppClipReadKind.failure,
      record = null;

  final AppClipReadKind kind;
  final AppClipRecord? record;

  /// A short error code, never an invite or a URL.
  final String? failure;
}

/// Where the App Clip's saved invite comes from. Reading never removes it;
/// [ack] clears only the record with that exact id.
abstract interface class AppClipInviteSource {
  Future<AppClipRead> read();

  /// True when the native side answered: the record was cleared, or none
  /// matched (both are fine). False when the native side failed.
  Future<bool> ack(String id);
}

/// Every platform but iOS: no App Clip, the channel is never called.
class NoAppClipInviteSource implements AppClipInviteSource {
  const NoAppClipInviteSource();

  @override
  Future<AppClipRead> read() async => const AppClipRead.none();

  @override
  Future<bool> ack(String id) async => true;
}

/// iOS: the record in the App Group container, through the
/// `connectum/device` channel (`readAppClipInvite`, `ackAppClipInvite`).
class IosAppClipInviteSource implements AppClipInviteSource {
  IosAppClipInviteSource({MethodChannel? channel, bool? isIos})
    : _channel = channel ?? const MethodChannel('connectum/device'),
      _isIos = isIos ?? Platform.isIOS;

  final MethodChannel _channel;
  final bool _isIos;

  @override
  Future<AppClipRead> read() async {
    if (!_isIos) return const AppClipRead.none();
    try {
      final answer = await _channel.invokeMapMethod<String, Object?>(
        'readAppClipInvite',
      );
      if (answer == null) return const AppClipRead.none();
      return AppClipRead.record(
        AppClipRecord(
          version: _int(answer['version']),
          id: _text(answer['id']),
          url: _text(answer['url']),
          receivedAtMs: _int(answer['receivedAtMs']),
        ),
      );
    } on PlatformException catch (e) {
      return AppClipRead.failure(e.code);
    } on MissingPluginException {
      return const AppClipRead.failure('missing');
    }
  }

  @override
  Future<bool> ack(String id) async {
    if (!_isIos) return true;
    try {
      await _channel.invokeMethod<bool>('ackAppClipInvite', id);
      return true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static String? _text(Object? value) => value is String ? value : null;

  static int? _int(Object? value) => value is int ? value : null;
}
