import 'dart:async';
import 'dart:io';

import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:connectum/data/location/location_gateway.dart';
import 'package:connectum/data/location/location_service.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/forms/form_controller.dart';
import 'package:connectum/features/forms/models/field_input.dart';
import 'package:connectum/features/forms/models/form_launch.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_socket.dart';
import '../support/form_harness.dart';
import '../support/location_fakes.dart';
import '../support/native_form_logic.dart';

const _here = {'lat': 12.918567, 'lng': 77.574457};

Map<String, Object?> _place([Map<String, Object?> extra = const {}]) => {
  'name': 'place',
  'type': 'location',
  'defaultNow': false,
  ...extra,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final root = Directory.current.path;
  late FormLogicService logic;
  late FakePlaces fake;
  String? unusable;

  setUpAll(() {
    unusable = useNativeFormLogic();
    logic = FormLogicService(FakeStore(), FakeSocket());
  });
  tearDownAll(() {
    logic.onClose();
    if (unusable == null) leaveNativeFormLogic(root);
  });
  setUp(() => fake = FakePlaces());

  Future<FormController> open(
    List<Map<String, Object?>> fields, {
    List<Map<String, Object?>> sections = const [],
    FormLaunch? launch,
  }) async {
    final c = await openForm(
      formOf({'sections': sections, 'fields': fields}),
      logic,
      launch: launch,
      places: fake.places,
    );
    addTearDown(c.onClose);
    await settle();
    return c;
  }

  Future<void> capture(FormController c, {RowInput? row}) => c.captureLocation(
    row?.fields['place'] ?? c.fields['place']!,
    row: row,
    explain: () async => true,
  );

  test('the point is saved first, then its address', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final c = await open([_place()]);
    expect(c.hasMap.value, isTrue);
    fake.geocoder.gate = Completer<void>();
    await capture(c);
    expect(c.buildValues(), {'place': _here});
    fake.geocoder.gate!.complete();
    await settle();
    expect(c.buildValues(), {
      'place': {..._here, 'address': fakeAddress},
    });
  });

  test('a failed address lookup keeps the point', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final c = await open([
      _place({'required': true}),
    ]);
    expect(await c.validate(), isFalse);
    fake.geocoder.isFailing = true;
    c.setPlace(c.fields['place']!, GeoPlace.of(1, 2));
    await settle();
    expect(c.buildValues(), {
      'place': {'lat': 1, 'lng': 2},
    });
    expect(await c.validate(), isTrue);
    c.setPlace(c.fields['place']!, null);
    expect(c.buildValues(), isEmpty);
  });

  test('a refusal is kept on the field; a change meanwhile wins', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final c = await open([_place()]);
    final input = c.fields['place']!;
    fake.location.serviceOn = false;
    await capture(c);
    expect(input.locationProblem.value, LocationStatus.serviceOff);
    expect(input.value.value, isNull);
    fake.location
      ..serviceOn = true
      ..gate = Completer<void>();
    final reading = capture(c);
    c.setPlace(input, GeoPlace.of(1, 2, 'Picked'));
    fake.location.gate!.complete();
    await reading;
    expect(input.value.value, {'lat': 1, 'lng': 2, 'address': 'Picked'});
    expect(input.isLocating.value, isFalse);
  });

  test(
    'defaultNow with permission starts on here, and is not a change',
    () async {
      if (unusable != null) return markTestSkipped(unusable!);
      final c = await open([
        {'name': 'place', 'type': 'location'},
      ]);
      expect(c.buildValues(), {
        'place': {..._here, 'address': fakeAddress},
      });
      expect(c.isDirty, isFalse);
      expect(fake.location.calls, ['position']);
    },
  );

  test('defaultNow without permission asks nothing', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    fake.location.grant = LocationGrant.denied;
    final c = await open([
      {'name': 'place', 'type': 'location'},
    ]);
    expect(c.fields['place']!.value.value, isNull);
    expect(c.fields['place']!.locationProblem.value, isNull);
    expect(fake.location.calls, isEmpty);
  });

  test('defaultNow false, hidden and edits read nothing', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    await open([
      _place(),
      {'name': 'h', 'type': 'location', 'hidden': true},
    ]);
    final edit = await open(
      [
        {'name': 'place', 'type': 'location'},
      ],
      launch: FormLaunch(
        name: 'f',
        scope: 'user',
        caption: 'F',
        mode: FormMode.edit,
        submissionId: '1',
        savedValues: const {},
      ),
    );
    expect(edit.fields['place']!.value.value, isNull);
    expect(fake.location.calls, isEmpty);
  });

  test('a read-only location keeps what the form put there', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final c = await open([
      {'name': 'place', 'type': 'location', 'readOnly': true},
    ]);
    expect(c.isLocked(c.fields['place']!.def), isTrue);
    expect((c.buildValues()['place'] as Map)['lat'], _here['lat']);
  });

  test('requiredWhen and condition work as on other fields', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final c = await open([
      {'name': 'visit', 'type': 'toggle'},
      _place({
        'requiredWhen': {'field': 'visit', 'op': 'eq', 'value': 'Yes'},
      }),
      {
        'name': 'note',
        'type': 'text',
        'condition': {'field': 'place', 'op': 'notempty'},
      },
    ]);
    final place = c.fields['place']!.def;
    expect(c.isRequiredNow(place), isFalse);
    expect(c.isVisible(c.fields['note']!.def), isFalse);
    c.setValue(c.fields['visit']!, 'Yes');
    c.setPlace(c.fields['place']!, GeoPlace.of(1, 2, 'x'));
    await settle();
    expect(c.isRequiredNow(place), isTrue);
    expect(c.isVisible(c.fields['note']!.def), isTrue);
  });

  test('a grid row holds its own place', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final c = await open(
      [
        {'name': 'place', 'type': 'location', 'section': 'g'},
        {'name': 'what', 'type': 'text', 'section': 'g'},
      ],
      sections: [
        {'name': 'g', 'grid': true},
      ],
    );
    final grid = c.grids['g']!;
    // Only the form's own place: nobody filled the row in.
    expect(grid.rows.single.fields['place']!.value.value, isNotNull);
    expect(c.buildValues(), {
      'g': [<String, dynamic>{}],
    });
    expect(c.isDirty, isFalse);
    final second = c.addRow(grid)!;
    await settle();
    c.setPlace(second.fields['place']!, GeoPlace.of(3, 4, 'Four'), row: second);
    c.setValue(grid.rows.first.fields['what']!, 'a', row: grid.rows.first);
    final rows = c.buildValues()['g'] as List;
    expect(rows[0], {
      'place': {..._here, 'address': fakeAddress},
      'what': 'a',
    });
    expect(rows[1], {
      'place': {'lat': 3, 'lng': 4, 'address': 'Four'},
    });
    fake.location.gate = Completer<void>();
    final reading = capture(c, row: second);
    c.removeRow(grid, second);
    fake.location.gate!.complete();
    await reading;
    expect(c.buildValues()['g'], hasLength(1));
  });

  test('Open in Maps falls back to the web map', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final c = await open([_place()]);
    fake.launcher.takes = false;
    await c.openInMaps(GeoPlace.of(1, 2)!);
    expect(fake.launcher.opened, hasLength(2));
  });
}
