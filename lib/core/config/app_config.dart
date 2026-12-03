import 'package:flutter/foundation.dart';

import '../log/log.dart';
import '../network/api_endpoints.dart';

class AppConfig {
  AppConfig._();

  /// Production by default (an Xcode archive passes no dart-defines). Local
  /// builds override with `--dart-define=BASE_URL=... --dart-define=WS_URL=...`.
  static const baseUrl = String.fromEnvironment(
    'BASE_URL',
    defaultValue: 'https://connectum.app',
  );
  static const wsUrl = String.fromEnvironment(
    'WS_URL',
    defaultValue: 'wss://connectum.app/ws',
  );

  /// Debug only: START_ROUTE=/gallery or /debug/socket opens that screen first.
  static const startRoute = String.fromEnvironment('START_ROUTE');

  static bool get isConfigured => baseUrl.isNotEmpty && wsUrl.isNotEmpty;

  static String get apiBase =>
      '${baseUrl.replaceAll(RegExp(r'/+$'), '')}${ApiEndpoints.prefix}';

  static Set<String> get trustedHosts => {
    for (final url in [baseUrl, wsUrl])
      if (url.isNotEmpty) Uri.parse(url).host,
  };

  /// Host that dev builds may call over plain http/ws (the BE dev machine).
  static const devHost = String.fromEnvironment(
    'DEV_HOST',
    defaultValue: '10.0.2.113',
  );

  /// Null when the build is configured; otherwise what is wrong. Only release
  /// builds are strict: debug and profile builds may run unconfigured or on
  /// plain http/ws.
  static String? validate({
    bool isRelease = kReleaseMode,
    String base = baseUrl,
    String ws = wsUrl,
  }) {
    if (!isRelease) return null;
    if (base.isEmpty || ws.isEmpty) {
      return 'BASE_URL and WS_URL were not set for this build.';
    }
    final isSecure =
        Uri.tryParse(base)?.scheme == 'https' &&
        Uri.tryParse(ws)?.scheme == 'wss';
    return isSecure ? null : 'BASE_URL must be https and WS_URL must be wss.';
  }

  /// Logs the active server host once (host only, no path) and, in a release
  /// build, an error when the URLs are cleartext (the app then refuses to start).
  static void logActive({
    bool isRelease = kReleaseMode,
    String base = baseUrl,
    String ws = wsUrl,
  }) {
    AppLog.i('config', 'server host: ${Uri.tryParse(base)?.host ?? 'invalid'}');
    final error = validate(isRelease: isRelease, base: base, ws: ws);
    if (error != null) {
      AppLog.e('config', StateError(error), null, 'cleartext url in release');
    }
  }
}
