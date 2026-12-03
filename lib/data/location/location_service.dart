import 'dart:async';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/models/models.dart';
import 'location_gateway.dart';

enum LocationStatus {
  ok,

  /// The person said "Not now" to our own explanation.
  declined,
  denied,
  deniedForever,
  serviceOff,
  timeout,
  unavailable,
}

class LocationFix {
  const LocationFix(this.status, {this.place, this.isApproximate = false});

  final LocationStatus status;

  /// Set when [status] is [LocationStatus.ok].
  final GeoPlace? place;

  /// The phone gives only a rough position.
  final bool isApproximate;
}

/// The one way the app asks where it is: permission, services, accuracy and
/// the time limit. Positions are never logged.
class LocationService {
  const LocationService({
    this.gateway = const LocationGateway(),
    this.limit = const Duration(seconds: 10),
  });

  /// The purpose key of the iOS one-time exact position prompt.
  static const fullAccuracyKey = 'FormLocation';

  final LocationGateway gateway;
  final Duration limit;

  /// The person asked for their position. [explain] is shown before a system
  /// prompt; false stops there.
  Future<LocationFix> current({
    required Future<bool> Function() explain,
  }) async {
    try {
      if (!await gateway.isServiceOn()) {
        return const LocationFix(LocationStatus.serviceOff);
      }
      var grant = await gateway.check();
      if (grant == LocationGrant.denied) {
        if (!await explain()) return const LocationFix(LocationStatus.declined);
        grant = await gateway.request();
      }
      switch (grant) {
        case LocationGrant.denied:
          return const LocationFix(LocationStatus.denied);
        case LocationGrant.deniedForever:
          return const LocationFix(LocationStatus.deniedForever);
        case LocationGrant.granted:
          break;
      }
      var isApproximate = await _isReduced();
      if (isApproximate && gateway.canAskFullAccuracy) {
        isApproximate = !await _askFullAccuracy();
      }
      return await _read(isApproximate);
    } catch (e, st) {
      AppLog.e('location', e, st);
      return const LocationFix(LocationStatus.unavailable);
    }
  }

  /// The position only when nothing has to be asked: null otherwise.
  Future<GeoPlace?> currentIfAllowed() async {
    try {
      if (!await gateway.isServiceOn()) return null;
      if (await gateway.check() != LocationGrant.granted) return null;
      return (await _read(false)).place;
    } catch (e, st) {
      AppLog.e('location', e, st);
      return null;
    }
  }

  Future<LocationFix> _read(bool isApproximate) async {
    try {
      final p = await gateway.position(limit).timeout(limit);
      final place = GeoPlace.of(p.lat, p.lng);
      return place == null
          ? const LocationFix(LocationStatus.unavailable)
          : LocationFix(
              LocationStatus.ok,
              place: place,
              isApproximate: isApproximate,
            );
    } on TimeoutException {
      AppLog.w('location', 'position timed out');
      return const LocationFix(LocationStatus.timeout);
    } on LocationRefused catch (e) {
      return LocationFix(switch (e.reason) {
        LocationRefusal.serviceOff => LocationStatus.serviceOff,
        LocationRefusal.denied => LocationStatus.denied,
      });
    }
  }

  Future<bool> _isReduced() async {
    try {
      return await gateway.isReduced();
    } catch (e, st) {
      AppLog.e('location', e, st);
      return false;
    }
  }

  Future<bool> _askFullAccuracy() async {
    try {
      return await gateway.askFullAccuracy(fullAccuracyKey);
    } catch (e, st) {
      AppLog.e('location', e, st);
      return false;
    }
  }

  /// The settings page that can undo [status].
  Future<void> openSettingsFor(LocationStatus status) async {
    try {
      await (status == LocationStatus.serviceOff
          ? gateway.openLocationSettings()
          : gateway.openAppSettings());
    } catch (e, st) {
      AppLog.e('location', e, st);
    }
  }
}
