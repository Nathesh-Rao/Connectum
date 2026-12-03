import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:connectum/data/location/location_gateway.dart';
import 'package:connectum/data/location/location_service.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/forms/form_controller.dart';
import 'package:connectum/features/forms/form_view.dart';
import 'package:connectum/features/forms/location_picker_controller.dart';
import 'package:connectum/features/forms/models/form_launch.dart';
import 'package:connectum/features/forms/widgets/location_card.dart';
import 'package:connectum/features/forms/widgets/location_picker_sheet.dart';
import 'package:connectum/features/forms/widgets/location_texts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../support/fake_socket.dart';
import '../support/form_harness.dart';
import '../support/location_fakes.dart';

/// Every condition met and nothing calculated.
class _Logic extends Fake implements FormLogicService {
  @override
  final personVersion = 0.obs;

  @override
  Future<void> ensurePerson() async {}

  @override
  Future<FormLogicResult<void>> setDateFormat(String format) async =>
      const FormLogicResult.ok(null);

  @override
  Future<FormLogicResult<Map<String, dynamic>>> applyFormCalcs(
    List<Map<String, dynamic>> fields,
    List<Map<String, dynamic>> grids,
    Map<String, dynamic> values, {
    Map<String, dynamic>? put,
  }) async => FormLogicResult.ok(values);

  @override
  Future<FormLogicResult<Map<String, bool>>> evalConditions(
    Map<String, dynamic> values,
    List<Map<String, dynamic>> items,
  ) async =>
      FormLogicResult.ok({for (final i in items) i['k'] as String: true});
}

const _long =
    'Flat 4B, Sri Lakshmi Residency, 14th Cross, 1st Main Road, JP Nagar, '
    'Bengaluru, Karnataka, 560078, India';

void _screen(WidgetTester tester, [Size size = const Size(320, 640)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget _app(Widget home) => GetMaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: const TextScaler.linear(1.3)),
    child: child!,
  ),
  home: home,
);

Future<void> _frames(WidgetTester tester, [int n = 15]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<FormController> _form(
  WidgetTester tester,
  FakePlaces fake,
  Map<String, Object?> raw,
) async {
  addTearDown(Get.reset);
  final def = formOf(raw.cast<String, dynamic>());
  final launch = FormLaunch(name: 'f', scope: 'user', caption: 'Visit');
  final c = Get.put(
    FormController(
      launch: launch,
      submissions: HarnessSubmissions(def),
      options: HarnessOptions(),
      loader: idleLoader(),
      store: FakeStore(),
      connectivity: FakeConnectivity(),
      logic: _Logic(),
      files: FakeFiles(),
      places: fake.places,
    ),
    tag: launch.tag,
  );
  await tester.pumpWidget(_app(FormView(launch: launch)));
  await _frames(tester);
  return c;
}

const _single = {
  'fields': [
    {'name': 'p', 'caption': 'Where', 'type': 'location', 'defaultNow': false},
  ],
};

void main() {
  testWidgets('empty: two ways, the explanation, then the filled card', (
    tester,
  ) async {
    _screen(tester);
    final fake = FakePlaces()..location.grant = LocationGrant.denied;
    final c = await _form(tester, fake, _single);
    expect(find.byTooltip('Use my location'), findsOneWidget);
    expect(find.byTooltip('Pick on map'), findsOneWidget);
    expect(find.text('Set location'), findsOneWidget);
    await tester.tap(find.byTooltip('Use my location'));
    await _frames(tester, 8);
    expect(find.text('Use your location?'), findsOneWidget);
    expect(fake.location.calls, isEmpty);
    await tester.tap(find.text('Continue'));
    await _frames(tester);
    expect(fake.location.calls, ['request', 'position']);
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
    expect(find.text(fakeAddress), findsOneWidget);
    expect(find.byTooltip('Change location'), findsOneWidget);
    expect(find.byTooltip('Clear location'), findsOneWidget);
    expect(find.byTooltip('Open in Maps'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Clear location'));
    await _frames(tester, 5);
    expect(c.fields['p']!.value.value, isNull);
    expect(find.byTooltip('Use my location'), findsOneWidget);
  });

  testWidgets('a long press copies the coordinates', (tester) async {
    _screen(tester);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    final c = await _form(tester, FakePlaces(), _single);
    c.setPlace(c.fields['p']!, GeoPlace.of(1.5, 2.25, _long));
    await _frames(tester, 3);
    await tester.longPress(find.text(_long));
    await _frames(tester, 3);
    expect(copied, '1.500000, 2.250000');
  });

  testWidgets('required has no Clear; read only has no actions', (
    tester,
  ) async {
    _screen(tester, const Size(320, 1400));
    final fake = FakePlaces()..geocoder.parts = [_long];
    await _form(tester, fake, {
      'sections': [
        {'name': 'g', 'caption': 'Stops', 'grid': true},
      ],
      'fields': [
        {'name': 'need', 'type': 'location', 'required': true},
        {'name': 'fixed', 'type': 'location', 'readOnly': true},
        {'name': 'stop', 'type': 'location', 'section': 'g'},
      ],
    });
    expect(find.byType(LocationCard), findsNWidgets(3));
    expect(find.text(_long), findsNWidgets(3));
    expect(find.byTooltip('Change location'), findsNWidgets(2));
    expect(find.byTooltip('Clear location'), findsOneWidget);
    expect(find.byTooltip('Open in Maps'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('read only and still empty offers only to fill it', (
    tester,
  ) async {
    _screen(tester);
    final fake = FakePlaces()..location.grant = LocationGrant.denied;
    await _form(tester, fake, {
      'fields': [
        {'name': 'fixed', 'type': 'location', 'readOnly': true},
        {
          'name': 'never',
          'type': 'location',
          'readOnly': true,
          'defaultNow': false,
        },
      ],
    });
    expect(find.text('No location yet'), findsNWidgets(2));
    expect(find.byIcon(Icons.lock_outline), findsNothing);
    expect(find.byTooltip('Use my location'), findsOneWidget);
    expect(find.byTooltip('Pick on map'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('problems say what to do', (tester) async {
    _screen(tester);
    final fake = FakePlaces()..location.grant = LocationGrant.deniedForever;
    await _form(tester, fake, _single);
    await tester.tap(find.byTooltip('Use my location'));
    await _frames(tester, 5);
    expect(
      find.text(LocationTexts.problem(LocationStatus.deniedForever)),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Open Settings'));
    await _frames(tester, 3);
    expect(fake.location.calls, ['appSettings']);
    fake.location.serviceOn = false;
    await tester.tap(find.byTooltip('Use my location'));
    await _frames(tester, 5);
    expect(find.byTooltip('Open location settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without a key: the card says so and still works', (
    tester,
  ) async {
    _screen(tester);
    final fake = FakePlaces()..maps.available = false;
    await _form(tester, fake, _single);
    await tester.tap(find.byTooltip('Use my location'));
    await _frames(tester);
    expect(find.text(LocationTexts.noMap), findsOneWidget);
    expect(find.byKey(const Key('fake-preview')), findsNothing);
    expect(find.text(fakeAddress), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  Future<(LocationPickerController, List<GeoPlace?>)> picker(
    WidgetTester tester,
    FakePlaces fake, {
    GeoPlace? initial,
    Size size = const Size(320, 640),
  }) async {
    _screen(tester, size);
    addTearDown(Get.reset);
    final c = LocationPickerController(places: fake.places, initial: initial);
    final answers = <GeoPlace?>[];
    await tester.pumpWidget(
      _app(
        Builder(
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

  testWidgets('the picker: drag, confirm the point with its address', (
    tester,
  ) async {
    final fake = FakePlaces()..location.grant = LocationGrant.denied;
    final (c, answers) = await picker(tester, fake);
    expect(find.byKey(const Key('fake-map')), findsOneWidget);
    // The world view at rest is not a choice.
    fake.maps.drag(20, 0);
    await _frames(tester, 3);
    expect(c.point.value, isNull);
    fake.maps.drag(13.05, 80.25);
    await _frames(tester);
    expect(find.text(fakeAddress), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Confirm'));
    await _frames(tester);
    expect(answers.single!.toValue(), {
      'lat': 13.05,
      'lng': 80.25,
      'address': fakeAddress,
    });
  });

  testWidgets('the picker: a failed lookup still confirms the point', (
    tester,
  ) async {
    final fake = FakePlaces()
      ..location.grant = LocationGrant.denied
      ..geocoder.isFailing = true;
    final (_, answers) = await picker(tester, fake);
    fake.maps.drag(13.05, 80.25);
    await _frames(tester);
    expect(find.text('13.050000, 80.250000'), findsOneWidget);
    await tester.tap(find.text('Confirm'));
    await _frames(tester);
    expect(answers.single!.toValue(), {'lat': 13.05, 'lng': 80.25});
  });

  testWidgets('the picker: opens on me, search moves the map', (tester) async {
    final fake = FakePlaces()..geocoder.parts = [_long];
    final (c, _) = await picker(tester, fake);
    expect(fake.maps.moves.single.lat, 12.918567);
    expect(fake.location.calls, ['position']);
    fake.geocoder.found = [for (var i = 1; i < 9; i++) (lat: i * 1.0, lng: 0)];
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.enterText(find.byType(TextField), 'residency');
    await _frames(tester);
    expect(c.results, hasLength(5));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Flat 4B').first);
    tester.view.viewInsets = FakeViewPadding.zero;
    await _frames(tester);
    expect(c.results, isEmpty);
    expect(fake.maps.moves.last.lat, 1);
    // Coming to rest where it was sent keeps the searched address.
    fake.maps.drag(1.000001, 0);
    await _frames(tester, 3);
    expect(c.point.value!.address, _long);
  });

  testWidgets('the picker without a key still locates', (tester) async {
    final fake = FakePlaces()
      ..maps.available = false
      ..location.grant = LocationGrant.denied;
    final (c, _) = await picker(tester, fake);
    expect(find.text(LocationTexts.noMap), findsOneWidget);
    expect(find.byKey(const Key('fake-map')), findsNothing);
    await tester.tap(find.bySemanticsLabel('Locate me'));
    await _frames(tester, 8);
    await tester.tap(find.text('Continue'));
    await _frames(tester);
    expect(c.point.value!.lat, 12.918567);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the picker fits a short, wide screen', (tester) async {
    final fake = FakePlaces()..geocoder.parts = [_long];
    await picker(tester, fake, size: const Size(640, 320));
    expect(find.text('Confirm'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
