import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

enum LocationGrant { granted, denied, deniedForever }

/// The platform refused for a reason the person can act on.
enum LocationRefusal { serviceOff, denied }

class LocationRefused implements Exception {
  const LocationRefused(this.reason);

  final LocationRefusal reason;
}

/// The only place the location plugin is used. It decides nothing:
/// `LocationService` does.
class LocationGateway {
  const LocationGateway();

  Future<bool> isServiceOn() => Geolocator.isLocationServiceEnabled();

  Future<LocationGrant> check() async =>
      _grant(await Geolocator.checkPermission());

  /// Shows the system prompt.
  Future<LocationGrant> request() async =>
      _grant(await Geolocator.requestPermission());

  static LocationGrant _grant(LocationPermission p) => switch (p) {
    LocationPermission.always ||
    LocationPermission.whileInUse => LocationGrant.granted,
    LocationPermission.deniedForever => LocationGrant.deniedForever,
    LocationPermission.denied ||
    LocationPermission.unableToDetermine => LocationGrant.denied,
  };

  /// Only iOS can ask for the exact position for one session.
  bool get canAskFullAccuracy => defaultTargetPlatform == TargetPlatform.iOS;

  Future<bool> isReduced() async =>
      await Geolocator.getLocationAccuracy() == LocationAccuracyStatus.reduced;

  /// True when the exact position was given. [purposeKey] names the text in
  /// `NSLocationTemporaryUsageDescriptionDictionary`.
  Future<bool> askFullAccuracy(String purposeKey) async =>
      await Geolocator.requestTemporaryFullAccuracy(purposeKey: purposeKey) ==
      LocationAccuracyStatus.precise;

  /// The current position. No high accuracy, like the web.
  Future<({double lat, double lng})> position(Duration limit) async {
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: limit,
        ),
      );
      return (lat: p.latitude, lng: p.longitude);
    } on LocationServiceDisabledException {
      throw const LocationRefused(LocationRefusal.serviceOff);
    } on PermissionDeniedException {
      throw const LocationRefused(LocationRefusal.denied);
    }
  }

  Future<void> openAppSettings() => Geolocator.openAppSettings();

  Future<void> openLocationSettings() => Geolocator.openLocationSettings();
}
