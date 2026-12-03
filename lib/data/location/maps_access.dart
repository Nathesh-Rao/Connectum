import 'package:flutter/services.dart';

import 'package:connectum/core/log/log.dart';

/// The Google Maps key built into the app and what Google's key restriction
/// checks in a web call. Never logged.
class MapsAccess {
  const MapsAccess({
    required this.key,
    this.androidPackage = '',
    this.androidCert = '',
    this.iosBundleId = '',
  });

  /// Null without a key.
  static MapsAccess? tryParse(Object? v) {
    if (v is! Map) return null;
    String text(String name) {
      final value = v[name];
      return value is String ? value.trim() : '';
    }

    final key = text('key');
    if (key.isEmpty) return null;
    return MapsAccess(
      key: key,
      androidPackage: text('package'),
      androidCert: text('certSha1'),
      iosBundleId: text('bundleId'),
    );
  }

  final String key;
  final String androidPackage;

  /// SHA-1 of the installed app's signing certificate: upper-case hex, no
  /// colons.
  final String androidCert;
  final String iosBundleId;

  Map<String, String> get identityHeaders => {
    if (androidPackage.isNotEmpty) 'X-Android-Package': androidPackage,
    if (androidCert.isNotEmpty) 'X-Android-Cert': androidCert,
    if (iosBundleId.isNotEmpty) 'X-Ios-Bundle-Identifier': iosBundleId,
  };

  @override
  String toString() => 'MapsAccess';
}

/// Reads [MapsAccess] from the native side once and keeps it in memory.
class MapsAccessGateway {
  MapsAccessGateway({this.channel = const MethodChannel('connectum/device')});

  final MethodChannel channel;
  Future<MapsAccess?>? _cached;

  Future<MapsAccess?> read() => _cached ??= _read();

  Future<MapsAccess?> _read() async {
    try {
      return MapsAccess.tryParse(
        await channel.invokeMethod<Object?>('mapsAccess'),
      );
    } catch (e) {
      AppLog.w('maps_access', 'read failed: ${e.runtimeType}');
      _cached = null;
      return null;
    }
  }
}
