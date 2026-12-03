import 'dart:async';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/location/geocoder_gateway.dart';
import 'package:connectum/data/location/geocoder_service.dart';
import 'package:connectum/data/location/location_gateway.dart';
import 'package:connectum/data/location/location_service.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/forms/models/form_places.dart';
import 'package:flutter/material.dart';

class FakeLocationGateway implements LocationGateway {
  bool serviceOn = true;
  LocationGrant grant = LocationGrant.granted;
  LocationGrant afterRequest = LocationGrant.granted;
  bool reduced = false;
  bool fullGiven = false;
  @override
  bool canAskFullAccuracy = false;
  ({double lat, double lng}) here = (lat: 12.918567, lng: 77.574457);
  Object? failure;

  /// Set to hold the position back until completed.
  Completer<void>? gate;
  final calls = <String>[];

  @override
  Future<bool> isServiceOn() async => serviceOn;

  @override
  Future<LocationGrant> check() async => grant;

  @override
  Future<LocationGrant> request() async {
    calls.add('request');
    return grant = afterRequest;
  }

  @override
  Future<bool> isReduced() async => reduced;

  @override
  Future<bool> askFullAccuracy(String purposeKey) async {
    calls.add('full:$purposeKey');
    return fullGiven;
  }

  @override
  Future<({double lat, double lng})> position(Duration limit) async {
    calls.add('position');
    await gate?.future;
    final f = failure;
    if (f != null) throw f;
    return here;
  }

  @override
  Future<void> openAppSettings() async => calls.add('appSettings');

  @override
  Future<void> openLocationSettings() async => calls.add('locationSettings');
}

class FakeGeocoderGateway implements GeocoderGateway {
  List<String?> parts = ['1st Main Road', 'Bengaluru', 'India'];
  List<({double lat, double lng})> found = const [];
  bool isFailing = false;
  Completer<void>? gate;
  int lookups = 0;

  @override
  Future<List<String?>> addressParts(double lat, double lng) async {
    lookups++;
    await gate?.future;
    if (isFailing) throw StateError('offline');
    return parts;
  }

  @override
  Future<List<({double lat, double lng})>> find(String query) async {
    if (isFailing) throw StateError('offline');
    return found;
  }
}

const fakeAddress = '1st Main Road, Bengaluru, India';

/// A map the test moves by hand.
class FakeMaps implements MapKit {
  FakeMaps({this.available = true});

  bool available;
  MapPickerSpec? spec;
  final moves = <GeoPlace>[];

  @override
  Future<bool> isAvailable() async => available;

  @override
  Widget preview(GeoPlace place) => const ColoredBox(
    key: Key('fake-preview'),
    color: AppColors.surfaceSubtle,
  );

  @override
  Widget picker(MapPickerSpec spec) {
    if (this.spec == null) {
      this.spec = spec;
      spec.onReady(moves.add);
    }
    return const ColoredBox(key: Key('fake-map'), color: AppColors.fill);
  }

  /// The person drags the map and lets go.
  void drag(double lat, double lng) {
    spec!.onMove(lat, lng);
    spec!.onIdle();
  }
}

class FakeLauncher implements LinkLauncher {
  final opened = <String>[];
  bool takes = true;

  @override
  Future<bool> Function(Uri uri) get launch =>
      (uri) async => takes;

  @override
  Future<bool> openExternal(String url) async {
    opened.add(url);
    return takes;
  }
}

class FakePlaces {
  final location = FakeLocationGateway();
  final geocoder = FakeGeocoderGateway();
  final maps = FakeMaps();
  final launcher = FakeLauncher();

  late final places = FormPlaces(
    locations: LocationService(
      gateway: location,
      limit: const Duration(milliseconds: 200),
    ),
    geocoder: GeocoderService(
      gateway: geocoder,
      limit: const Duration(seconds: 2),
    ),
    maps: maps,
    launcher: launcher,
  );
}
