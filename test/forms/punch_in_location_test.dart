// Bug 1 (Punch In): the location field is the location control, reads the
// device position on its own and never asks for a typed number.
import 'dart:convert';
import 'dart:io';

import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:connectum/data/location/location_gateway.dart';
import 'package:connectum/data/location/location_service.dart';
import 'package:connectum/data/models/form_definition.dart';
import 'package:connectum/features/forms/form_controller.dart';
import 'package:connectum/features/forms/widgets/form_field_row.dart';
import 'package:connectum/features/forms/widgets/form_location_field.dart';
import 'package:connectum/features/forms/widgets/location_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../support/form_harness.dart';
import '../support/location_fakes.dart';
import '../support/options_fakes.dart';

/// The location and time fields of the real Punch In definition
/// (`docs/form-samples/punch_in.json`).
List<Map<String, Object?>> _punchFields({bool? isRequired}) {
  final raw =
      jsonDecode(File('docs/form-samples/punch_in.json').readAsStringSync())
          as Map;
  final fields = ((raw['data'] as Map)['tstruct'] as Map)['fields'] as List;
  return [
    for (final f in fields.cast<Map>())
      if (const {
        'punchInDate',
        'punchInTime',
        'punchInLocation',
      }.contains(f['name']))
        {
          ...f.cast<String, Object?>(),
          if (f['name'] == 'punchInLocation') 'required': ?isRequired,
          if (f['name'] == 'punchInTime') 'rule': null,
        },
  ];
}

FormDefinition _def({bool? isRequired}) =>
    formOf({'fields': _punchFields(isRequired: isRequired)});

class _Logic extends CalcLogic {
  @override
  Future<FormLogicResult<Map<String, dynamic>>> withBlanks(
    List<String> ids,
    Map<String, dynamic> values,
  ) async => FormLogicResult.ok(values);

  @override
  Future<FormLogicResult<String?>> fieldRuleError(
    Map<String, dynamic> field,
    Object? value,
    Map<String, dynamic> context,
  ) async => const FormLogicResult.ok(null);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakePlaces fake;
  setUp(() => fake = FakePlaces());

  test('the sample definition has a location field, not a number', () {
    final f = _def().fieldOf('punchInLocation')!;
    expect(f.type, 'location');
    expect(f.isRequired, isTrue);
    expect(f.isReadOnly, isTrue);
  });

  Future<FormController> open(WidgetTester tester, {bool? isRequired}) async {
    late FormController c;
    await tester.runAsync(() async {
      c = await openForm(
        _def(isRequired: isRequired),
        _Logic(),
        places: fake.places,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(c.onClose);
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                for (final input in c.fields.values)
                  FormFieldRow(controller: c, input: input),
              ],
            ),
          ),
        ),
      ),
    );
    return c;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  testWidgets('permission granted: filled on its own, no typed box', (
    tester,
  ) async {
    final c = await open(tester);
    await settle(tester);
    expect(find.byType(FormLocationField), findsOneWidget);
    expect(find.byType(LocationCard), findsOneWidget);
    expect(find.byType(EditableText), findsNothing);
    expect(c.buildValues()['punchInLocation'], containsPair('lat', 12.918567));
    expect(c.isDirty, isFalse);
  });

  testWidgets('no permission yet: asks by itself, then fills', (tester) async {
    fake.location.grant = LocationGrant.denied;
    final c = await open(tester);
    await settle(tester);
    // Our own words come first, then the system prompt.
    expect(find.text('Use your location?'), findsOneWidget);
    expect(fake.location.calls, isEmpty);
    await tester.tap(find.text('Continue'));
    await settle(tester);
    expect(fake.location.calls, ['request', 'position']);
    expect(c.buildValues()['punchInLocation'], isNotNull);
  });

  testWidgets('refused: said under the field with the settings button', (
    tester,
  ) async {
    fake.location.grant = LocationGrant.deniedForever;
    final c = await open(tester);
    await settle(tester);
    final input = c.fields['punchInLocation']!;
    expect(input.locationProblem.value, LocationStatus.deniedForever);
    expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
    expect(find.byType(EditableText), findsNothing);
    // The form requires the place: the save is held back for it.
    expect(await tester.runAsync(c.validate), isFalse);
  });

  testWidgets('GPS off on a form that does not require it: still sends', (
    tester,
  ) async {
    fake.location.serviceOn = false;
    final c = await open(tester, isRequired: false);
    await settle(tester);
    expect(
      c.fields['punchInLocation']!.locationProblem.value,
      LocationStatus.serviceOff,
    );
    expect(await tester.runAsync(c.validate), isTrue);
  });

  testWidgets('Not now: nothing is asked of the system', (tester) async {
    fake.location.grant = LocationGrant.denied;
    final c = await open(tester, isRequired: false);
    await settle(tester);
    await tester.tap(find.text('Not now'));
    await settle(tester);
    expect(fake.location.calls, isEmpty);
    expect(c.fields['punchInLocation']!.value.value, isNull);
    expect(find.text('Use your location?'), findsNothing);
  });
}
