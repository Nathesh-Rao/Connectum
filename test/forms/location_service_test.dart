import 'dart:async';

import 'package:connectum/data/location/location_gateway.dart';
import 'package:connectum/data/location/location_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/location_fakes.dart';

void main() {
  late FakePlaces fake;
  late FakeLocationGateway gateway;
  var explained = 0;
  var goesOn = true;

  Future<LocationFix> ask() => fake.places.locations.current(
    explain: () async {
      explained++;
      return goesOn;
    },
  );

  setUp(() {
    fake = FakePlaces();
    gateway = fake.location;
    explained = 0;
    goesOn = true;
  });

  test('already granted: no explanation, no prompt', () async {
    final fix = await ask();
    expect(fix.status, LocationStatus.ok);
    expect(fix.place!.lat, 12.918567);
    expect(fix.isApproximate, isFalse);
    expect(explained, 0);
    expect(gateway.calls, ['position']);
  });

  test('the explanation comes before the system prompt', () async {
    gateway.grant = LocationGrant.denied;
    expect((await ask()).status, LocationStatus.ok);
    expect(explained, 1);
    expect(gateway.calls, ['request', 'position']);
  });

  test('"Not now" asks the system nothing', () async {
    gateway.grant = LocationGrant.denied;
    goesOn = false;
    expect((await ask()).status, LocationStatus.declined);
    expect(gateway.calls, isEmpty);
  });

  test('denied and permanently denied', () async {
    gateway
      ..grant = LocationGrant.denied
      ..afterRequest = LocationGrant.denied;
    expect((await ask()).status, LocationStatus.denied);
    gateway
      ..grant = LocationGrant.denied
      ..afterRequest = LocationGrant.deniedForever;
    expect((await ask()).status, LocationStatus.deniedForever);
    explained = 0;
    expect((await ask()).status, LocationStatus.deniedForever);
    expect(explained, 0);
    expect(gateway.calls, isNot(contains('position')));
  });

  test('location services off', () async {
    gateway.serviceOn = false;
    expect((await ask()).status, LocationStatus.serviceOff);
    expect(gateway.calls, isEmpty);
  });

  test('a position that never comes times out', () async {
    gateway.gate = Completer<void>();
    expect((await ask()).status, LocationStatus.timeout);
  });

  test('what the platform refuses while reading', () async {
    gateway.failure = const LocationRefused(LocationRefusal.serviceOff);
    expect((await ask()).status, LocationStatus.serviceOff);
    gateway.failure = const LocationRefused(LocationRefusal.denied);
    expect((await ask()).status, LocationStatus.denied);
    gateway.failure = StateError('no provider');
    expect((await ask()).status, LocationStatus.unavailable);
  });

  test('reduced accuracy on iOS asks once, and goes on either way', () async {
    gateway
      ..reduced = true
      ..canAskFullAccuracy = true;
    var fix = await ask();
    expect(fix.status, LocationStatus.ok);
    expect(fix.isApproximate, isTrue);
    expect(gateway.calls, ['full:FormLocation', 'position']);
    gateway.fullGiven = true;
    fix = await ask();
    expect(fix.isApproximate, isFalse);
  });

  test('reduced accuracy elsewhere is only reported', () async {
    gateway.reduced = true;
    final fix = await ask();
    expect(fix.isApproximate, isTrue);
    expect(gateway.calls, ['position']);
  });

  test('currentIfAllowed never prompts', () async {
    final service = fake.places.locations;
    gateway.grant = LocationGrant.denied;
    expect(await service.currentIfAllowed(), isNull);
    gateway
      ..grant = LocationGrant.granted
      ..serviceOn = false;
    expect(await service.currentIfAllowed(), isNull);
    gateway
      ..serviceOn = true
      ..reduced = true
      ..canAskFullAccuracy = true;
    expect(await service.currentIfAllowed(), isNotNull);
    expect(gateway.calls, ['position']);
  });

  test('the settings page that fixes each problem', () async {
    final service = fake.places.locations;
    await service.openSettingsFor(LocationStatus.serviceOff);
    await service.openSettingsFor(LocationStatus.deniedForever);
    expect(gateway.calls, ['locationSettings', 'appSettings']);
  });
}
