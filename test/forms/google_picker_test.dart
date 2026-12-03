import 'dart:async';

import 'package:connectum/data/location/geocoder_service.dart';
import 'package:connectum/data/location/location_gateway.dart';
import 'package:connectum/data/location/location_service.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/forms/location_picker_controller.dart';
import 'package:connectum/features/forms/models/form_places.dart';
import 'package:connectum/features/forms/widgets/location_picker_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../support/google_fakes.dart';
import '../support/location_fakes.dart';

const _long =
    'Flat 4B, Sri Lakshmi Residency, 14th Cross, 1st Main Road, JP Nagar, '
    'Bengaluru, Karnataka, 560078, India';

Future<void> _frames(WidgetTester tester, [int n = 15]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late FakeGoogle google;
  late FakeGeocoderGateway device;
  late FakeMaps maps;

  setUp(() {
    google = FakeGoogle();
    device = FakeGeocoderGateway();
    maps = FakeMaps();
  });

  Future<(LocationPickerController, List<GeoPlace?>)> open(
    WidgetTester tester, {
    GeoPlace? initial,
  }) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(Get.reset);
    final c = LocationPickerController(
      initial: initial,
      places: FormPlaces(
        locations: LocationService(
          gateway: FakeLocationGateway()..grant = LocationGrant.denied,
        ),
        geocoder: GeocoderService(gateway: device, google: google.lookup()),
        maps: maps,
      ),
    );
    final answers = <GeoPlace?>[];
    await tester.pumpWidget(
      GetMaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async =>
                  answers.add(await LocationPickerSheet.show(context, c)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await _frames(tester);
    return (c, answers);
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
  }

  testWidgets('search waits 300 ms and for three characters', (tester) async {
    await open(tester);
    await type(tester, 'ca');
    await _frames(tester, 5);
    await type(tester, 'caf');
    await tester.pump(const Duration(milliseconds: 200));
    await type(tester, 'cafe');
    await tester.pump(const Duration(milliseconds: 299));
    expect(google.calls, isEmpty);
    await _frames(tester, 3);
    expect(google.calls.single.body!['input'], 'cafe');
    // The world view is not somewhere to search near.
    expect(google.calls.single.body!.containsKey('locationBias'), isFalse);
  });

  testWidgets('an old answer never replaces a newer one', (tester) async {
    final (c, _) = await open(tester);
    final gate = google.gate = Completer<void>();
    await type(tester, 'old one');
    await _frames(tester, 5);
    google
      ..gate = null
      ..bodies['autocomplete'] = suggestionsBody(1, prefix: 'Newer');
    await type(tester, 'new one');
    await _frames(tester, 5);
    google.bodies['autocomplete'] = suggestionsBody(3, prefix: 'Older');
    gate.complete();
    await _frames(tester, 5);
    expect(c.results.single.title, 'Newer 0');
  });

  testWidgets('five results in two lines; picking moves the map', (
    tester,
  ) async {
    google.bodies['autocomplete'] = suggestionsBody(8, prefix: _long);
    google.bodies['details'] = detailsBody('$_long ' * 5);
    final (c, answers) = await open(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await type(tester, 'residency');
    await _frames(tester, 8);
    expect(c.results, hasLength(5));
    expect(find.text('Harbour Walk'), findsWidgets);
    expect(find.text('Google Maps', skipOffstage: false), findsOneWidget);
    expect(tester.takeException(), isNull);
    final first = find.text('$_long 0');
    await tester.tap(first);
    await tester.tap(first, warnIfMissed: false);
    tester.view.viewInsets = FakeViewPadding.zero;
    await _frames(tester);
    expect(google.of('details'), hasLength(1));
    expect(maps.moves.single.lat, 11.5);
    expect(c.point.value!.address, hasLength(GeoPlace.maxAddress));
    // Resting where it was sent, or a nudge, looks nothing up.
    maps.drag(11.5, 22.25);
    maps.drag(11.50005, 22.25);
    await _frames(tester);
    expect(google.of('reverse'), isEmpty);
    expect(c.point.value!.lat, 11.50005);
    expect(c.point.value!.hasAddress, isTrue);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Confirm'));
    await _frames(tester);
    expect(answers.single!.lat, 11.50005);
  });

  testWidgets('looks up once the map rests, never while it moves', (
    tester,
  ) async {
    final (c, _) = await open(tester);
    maps.drag(13, 80);
    await tester.pump(const Duration(milliseconds: 400));
    // Dragged again before the delay passed.
    maps.spec!.onMove(13.01, 80);
    await _frames(tester, 10);
    expect(google.calls, isEmpty);
    maps.spec!.onIdle();
    await tester.pump(const Duration(milliseconds: 599));
    expect(google.calls, isEmpty);
    await _frames(tester, 3);
    expect(google.of('reverse'), hasLength(1));
    expect(c.point.value!.address, '9 Mill Lane, Oldtown');
    // About 11 m: the address is kept.
    maps.drag(13.0101, 80);
    await _frames(tester, 10);
    expect(google.of('reverse'), hasLength(1));
    expect(c.point.value!.lat, 13.0101);
    expect(c.point.value!.address, '9 Mill Lane, Oldtown');
    // About 100 m: asked again.
    maps.drag(13.011, 80);
    await _frames(tester, 10);
    expect(google.of('reverse'), hasLength(2));
  });

  testWidgets('resting back where it was resumes the waiting lookup', (
    tester,
  ) async {
    await open(tester);
    maps.drag(13, 80);
    await tester.pump(const Duration(milliseconds: 100));
    maps.drag(13, 80);
    await _frames(tester, 10);
    expect(google.of('reverse'), hasLength(1));
  });

  testWidgets('a saved place with its address is not looked up', (
    tester,
  ) async {
    await open(tester, initial: GeoPlace.of(13, 80, 'Stored'));
    maps.drag(13, 80);
    await _frames(tester, 10);
    expect(google.calls, isEmpty);
    expect(find.text('Stored'), findsOneWidget);
  });

  testWidgets('a failed lookup confirms the point alone', (tester) async {
    google.isOffline = true;
    final (_, answers) = await open(tester);
    maps.drag(13, 80);
    await _frames(tester, 10);
    await tester.tap(find.text('Confirm'));
    await _frames(tester);
    expect(answers.single!.toValue(), {'lat': 13, 'lng': 80});
  });

  testWidgets('no results is said', (tester) async {
    google.bodies['autocomplete'] = <String, dynamic>{};
    await open(tester);
    await type(tester, 'zzzz');
    await _frames(tester, 6);
    expect(find.text(LocationPickerController.noResults), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unavailable is said', (tester) async {
    google.isOffline = true;
    await open(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await type(tester, 'cafe');
    await _frames(tester, 6);
    expect(find.text(LocationPickerController.unavailable), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a place that cannot be fetched keeps the list', (tester) async {
    final (c, _) = await open(tester);
    await type(tester, 'cafe');
    await _frames(tester, 6);
    google.isOffline = true;
    await tester.tap(find.text('Cafe 0'));
    await _frames(tester, 6);
    expect(c.results, hasLength(2));
    expect(find.text(LocationPickerController.unavailable), findsOneWidget);
    expect(maps.moves, isEmpty);
  });
}
