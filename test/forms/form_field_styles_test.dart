import 'dart:convert';
import 'dart:io';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:connectum/data/location/location_gateway.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/debug/screenshots/data/studio_places.dart';
import 'package:connectum/features/forms/form_controller.dart';
import 'package:connectum/features/forms/form_view.dart';
import 'package:connectum/features/forms/location_picker_controller.dart';
import 'package:connectum/features/forms/models/field_input.dart';
import 'package:connectum/features/forms/models/form_launch.dart';
import 'package:connectum/features/forms/widgets/form_field_row.dart';
import 'package:connectum/features/forms/widgets/form_field_shell.dart';
import 'package:connectum/features/forms/widgets/form_grid_editor.dart';
import 'package:connectum/features/forms/widgets/location_card.dart';
import 'package:connectum/features/forms/widgets/location_picker_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../support/fake_socket.dart';
import '../support/form_harness.dart';
import '../support/location_fakes.dart';

class _Subs extends Fake implements SubmissionRepository {}

class _Logic extends Fake implements FormLogicService {}

/// Every condition met and nothing calculated.
class _AllShown extends Fake implements FormLogicService {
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

FormController _controller() => FormController(
  launch: FormLaunch(name: 'f', scope: 'user', caption: 'F'),
  submissions: _Subs(),
  options: HarnessOptions(),
  loader: idleLoader(),
  store: FakeStore(),
  connectivity: FakeConnectivity(),
  logic: _Logic(),
  files: FakeFiles(),
);

FormFieldDef _def(Map<String, dynamic> raw) =>
    FormDefinition.fromMap('f', 'user', {
      'fields': [
        {'name': 'x', 'caption': 'A rather long caption of a field', ...raw},
      ],
    }).fields.single;

/// The two screens every state is drawn on: a usual phone, and a narrow one
/// with large text, right to left too.
const _screens = [
  (width: 390.0, scale: 1.0, direction: TextDirection.ltr),
  (width: 320.0, scale: 1.3, direction: TextDirection.ltr),
  (width: 320.0, scale: 1.3, direction: TextDirection.rtl),
];

Future<void> _show(
  WidgetTester tester,
  Widget child, {
  double width = 390,
  double scale = 1,
  TextDirection direction = TextDirection.ltr,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: Directionality(textDirection: direction, child: c!),
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sheetPaddingX,
          ),
          child: child,
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
}

typedef _State = ({
  String name,
  Map<String, dynamic> raw,
  Object? value,
  void Function(FieldInput input)? set,
});

_State _state(
  String name,
  Map<String, dynamic> raw, [
  Object? value,
  void Function(FieldInput input)? set,
]) => (name: name, raw: raw, value: value, set: set);

void _ready(FieldInput i, [List<String> options = const ['One', 'Two']]) {
  i.choices.value = [for (final o in options) FormChoice(o, o)];
  i.phase.value = OptionsPhase.ready;
}

const _long =
    'A very long answer that has to wrap onto more than one line of the box';

final _states = <_State>[
  for (final type in [
    'text',
    'email',
    'url',
    'mobile',
    'number',
    'wholenumber',
    'barcode',
  ]) ...[
    _state('$type empty', {'type': type, 'required': true}),
    _state('$type filled', {'type': type}, '12345'),
    _state('$type read only', {'type': type, 'readOnly': true}, _long),
    _state('$type error', {'type': type}, null, (i) {
      i.error.value = 'This field is required.';
    }),
  ],
  _state('multiline filled', {'type': 'text', 'multiline': true}, _long),
  _state('counter', {'type': 'text', 'length': 10}, '123456789'),
  for (final type in ['date', 'time']) ...[
    _state('$type empty', {'type': type}),
    _state('$type filled', {
      'type': type,
    }, type == 'date' ? '2026-12-03' : '09:30'),
    _state('$type read only', {'type': type, 'readOnly': true}),
    _state('$type error', {'type': type}, null, (i) {
      i.error.value = 'Pick a $type.';
    }),
  ],
  _state('toggle off', {'type': 'toggle'}, 'No'),
  _state('toggle on', {'type': 'toggle'}, 'Yes'),
  _state('toggle read only', {'type': 'toggle', 'readOnly': true}, 'Yes'),
  _state('list loading', {'type': 'list'}),
  _state('list waiting', {'type': 'list'}, null, (i) {
    i.waitingFor.assignAll(['Department']);
    i.phase.value = OptionsPhase.waitingForParent;
  }),
  _state('list no options', {'type': 'list'}, null, (i) => _ready(i, const [])),
  _state('list empty', {'type': 'list'}, null, _ready),
  _state('list filled', {'type': 'list'}, 'One', _ready),
  _state('list failed', {'type': 'list'}, null, (i) {
    i.choicesError.value = 'The server is busy. Try again.';
    i.phase.value = OptionsPhase.error;
  }),
  _state(
    'multi list filled',
    {'type': 'list', 'multi': true},
    ['One', 'Two', _long],
    _ready,
  ),
  _state('list read only', {'type': 'list', 'readOnly': true}, 'One'),
  _state('priority', {'type': 'list', 'caption': 'Priority'}, 'High', (i) {
    _ready(i, const ['Low', 'High']);
  }),
  _state('selection typed', {'type': 'selection'}),
  _state('autogenerate', {'type': 'autogenerate'}),
  _state('autogenerate made', {'type': 'autogenerate'}, 'INV-0001'),
  _state('fill', {'type': 'fill'}),
  _state('fill error', {'type': 'fill'}, null, (i) => i.error.value = 'No.'),
  _state('file empty', {'type': 'file'}),
  _state('file with files', {'type': 'file', 'multi': true}, null, (i) {
    i.files.addAll([
      FormFileItem(name: '$_long.pdf', size: 240000, id: 'a'),
      FormFileItem(name: 'photo.jpg', size: 2400000)
        ..state.value = FormFileState.failed
        ..error.value = 'The upload failed.',
    ]);
  }),
  _state('payment', {'type': 'payment', 'currency': 'INR'}),
  _state('slot', {'type': 'slot', 'of': 'who'}),
  _state('location empty', {'type': 'location', 'defaultNow': false}),
  _state(
    'location filled',
    {'type': 'location', 'defaultNow': false},
    {'lat': 12.5, 'lng': 77.5, 'address': _long},
  ),
  _state(
    'location read only',
    {'type': 'location', 'readOnly': true},
    {'lat': 12.5, 'lng': 77.5},
  ),
  _state('unknown', {'type': 'hologram'}),
  for (final r in _readOnly) _state('${r.name} locked', r.raw, r.value),
];

/// One field of every kind as it looks when the person cannot change it.
final _readOnly = <({String name, Map<String, dynamic> raw, Object? value})>[
  for (final (name, raw, value) in <(String, Map<String, dynamic>, Object?)>[
    ('code', {'type': 'text', 'caption': 'Cap code'}, 'EMP-0005'),
    ('long text', {'type': 'text', 'multiline': true}, _long),
    ('number', {'type': 'number'}, '12'),
    ('date', {'type': 'date'}, '2026-12-03'),
    ('time', {'type': 'time'}, '09:30'),
    ('list', {'type': 'list'}, 'One'),
    ('priority', {'type': 'list', 'caption': 'Cap priority'}, 'High'),
    ('selection', {'type': 'selection'}, _long),
    (
      'calculated',
      {
        'type': 'number',
        'calc': {'expr': 'a+b'},
      },
      '901',
    ),
    ('mobile', {'type': 'mobile'}, '9000000000'),
    ('email', {'type': 'email'}, 'a@example.com'),
    ('url', {'type': 'url'}, 'https://example.com'),
    ('toggle', {'type': 'toggle'}, 'Yes'),
    ('file', {'type': 'file'}, ['a']),
    ('payment', {'type': 'payment', 'currency': 'INR'}, {'amount': '5'}),
    ('location', {'type': 'location'}, {'lat': 12.5, 'lng': 77.5}),
    ('unknown', {'type': 'hologram'}, 'held'),
  ])
    (name: name, raw: {...raw, 'readOnly': true}, value: value),
  (name: 'filled', raw: {'type': 'fill'}, value: 'EMP-0005'),
];

void main() {
  for (final s in _states) {
    testWidgets('${s.name}: fits every screen', (tester) async {
      for (final screen in _screens) {
        final input = FieldInput(_def(s.raw), s.value);
        s.set?.call(input);
        await _show(
          tester,
          FormFieldRow(
            key: UniqueKey(),
            controller: _controller(),
            input: input,
          ),
          width: screen.width,
          scale: screen.scale,
          direction: screen.direction,
        );
        expect(tester.takeException(), isNull, reason: '$screen');
        expect(find.byType(FormIconTile), findsOneWidget, reason: '$screen');
        await tester.pumpWidget(const SizedBox());
        input.dispose();
      }
    });
  }

  Future<FieldInput> one(
    WidgetTester tester,
    Map<String, dynamic> raw, [
    Object? value,
    void Function(FieldInput i)? set,
  ]) async {
    final input = FieldInput(_def({'caption': 'Cap', ...raw}), value);
    addTearDown(input.dispose);
    set?.call(input);
    await _show(tester, FormFieldRow(controller: _controller(), input: input));
    return input;
  }

  Container box(WidgetTester tester) => tester.widget<Container>(
    find
        .descendant(
          of: find.byType(FormFieldShell),
          matching: find.byWidgetPredicate(
            (w) => w is Container && w.constraints?.minHeight == 52,
          ),
        )
        .first,
  );

  testWidgets('the box: 52 high, radius 14, marked in 1.5 on error', (
    tester,
  ) async {
    final input = await one(tester, {'type': 'date'});
    var d = box(tester).decoration! as BoxDecoration;
    expect(d.borderRadius, AppRadius.cardAll);
    expect((d.border! as Border).top.width, 1);
    expect(tester.getSize(find.byType(FormFieldShell)).height, 52);
    expect(tester.getSize(find.byType(FormIconTile)), const Size(32, 32));
    input.error.value = 'Pick a date.';
    await tester.pump(const Duration(milliseconds: 400));
    d = box(tester).decoration! as BoxDecoration;
    expect((d.border! as Border).top.width, 1.5);
    expect((d.border! as Border).top.color, AppColors.error);
    expect(find.byType(AppFieldError), findsOneWidget);
    expect(
      tester.getSize(find.byWidget(box(tester))).height,
      52,
      reason: 'a marked box does not grow',
    );
  });

  testWidgets('a typed field: same height, 1.5 in the primary on focus', (
    tester,
  ) async {
    final input = await one(tester, {'type': 'text'});
    final field = find.byType(AnimatedContainer);
    expect(tester.getSize(field).height, closeTo(52, 0.5));
    input.focus.requestFocus();
    await tester.pump(const Duration(milliseconds: 400));
    final d =
        tester.widget<AnimatedContainer>(field).decoration! as BoxDecoration;
    expect((d.border! as Border).top.width, 1.5);
    expect((d.border! as Border).top.color, AppColors.primaryBright);
    expect(tester.getSize(field).height, closeTo(52, 0.5));
  });

  testWidgets('read only: every kind has one flat, neutral look', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final shell = find.byType(FormFieldShell);
    for (final r in _readOnly) {
      await one(tester, r.raw, r.value);
      final reason = r.name;
      final d = box(tester).decoration! as BoxDecoration;
      expect(d.color, AppColors.fill, reason: reason);
      expect(d.border, isNull, reason: reason);
      expect(d.boxShadow, isNull, reason: reason);
      final tile = find.byType(FormIconTile);
      final square = tester.widget<Container>(
        find.descendant(of: tile, matching: find.byType(Container)).first,
      );
      expect(
        (square.decoration! as BoxDecoration).color,
        AppTones.indigo.tint,
        reason: reason,
      );
      for (final icon in tester.widgetList<Icon>(
        find.descendant(of: tile, matching: find.byType(Icon)),
      )) {
        expect(icon.color, AppTones.indigo.strong, reason: reason);
      }
      for (final dot in tester.widgetList<FormDot>(find.byType(FormDot))) {
        expect(dot.tone, AppTones.indigo, reason: reason);
      }
      expect(find.byType(FormTrailingIcon), findsNothing, reason: reason);
      expect(find.byIcon(Icons.lock_outline), findsNothing, reason: reason);
      expect(find.byType(AppDashedBorder), findsNothing, reason: reason);
      expect(
        find.descendant(of: shell, matching: find.byType(Focus)),
        findsNothing,
        reason: reason,
      );
      final nodes = find.bySemanticsLabel(RegExp('^Cap'));
      final read = [
        for (var i = 0; i < nodes.evaluate().length; i++)
          tester.getSemantics(nodes.at(i)),
      ].where((n) => n.flagsCollection.isReadOnly);
      expect(read, isNotEmpty, reason: reason);
      expect(read.first.hint, 'Read only', reason: reason);
      await tester.pumpWidget(const SizedBox());
    }
    semantics.dispose();
  });

  testWidgets('read only: a tap only says so; the value is a regular weight', (
    tester,
  ) async {
    final input = FieldInput(_def({'type': 'text', 'readOnly': true}), 'held');
    addTearDown(input.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => AppNoticeHost(child: child!),
        home: Scaffold(
          body: FormFieldRow(controller: _controller(), input: input),
        ),
      ),
    );
    final style = tester.widget<Text>(find.text('held')).style!;
    expect(style.color, AppColors.readOnlyInk);
    expect(style.fontWeight, AppText.input.fontWeight);
    await tester.tap(find.text('held'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Read only'), findsOneWidget);
    expect(input.value.value, 'held');
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('made by the system: dashed in its own colours until filled', (
    tester,
  ) async {
    await one(tester, {'type': 'autogenerate'});
    expect(find.byType(AppDashedBorder), findsOneWidget);
    expect(
      tester.widget<Icon>(find.byIcon(Icons.auto_awesome_outlined)).color,
      AppTones.violet.strong,
    );
    expect(
      tester
          .widget<Text>(find.text('Generated when you submit'))
          .style!
          .fontStyle,
      FontStyle.italic,
    );
    await tester.pumpWidget(const SizedBox());
    final input = await one(tester, {'type': 'fill'});
    expect(find.byType(AppDashedBorder), findsOneWidget);
    input.value.value = 'EMP-0005';
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(AppDashedBorder), findsNothing);
    final d = box(tester).decoration! as BoxDecoration;
    expect(d.color, AppColors.fill);
    expect(d.border, isNull);
  });

  testWidgets('dropdown trailing: chevron, progress, refresh', (tester) async {
    final input = await one(tester, {'type': 'list'});
    expect(find.byType(AppSpinner), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_arrow_down), findsNothing);
    _ready(input);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Select...'), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_arrow_down), findsOneWidget);
    input.choicesError.value = 'No.';
    input.phase.value = OptionsPhase.error;
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byTooltip('Retry'), findsOneWidget);
  });

  testWidgets('a ranked list: a dot on the box and on each option', (
    tester,
  ) async {
    await one(tester, {'type': 'list', 'caption': 'Priority'}, 'High', (i) {
      _ready(i, const ['Low', 'High']);
    });
    expect(find.byType(FormDot), findsOneWidget);
    await tester.tap(find.text('High'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(FormDot), findsNWidgets(3));
    final dots = tester.widgetList<FormDot>(find.byType(FormDot));
    expect(
      [for (final d in dots) d.tone],
      [AppTones.red, AppTones.green, AppTones.red],
    );
    await tester.tapAt(const Offset(5, 800));
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('label, required, read only and error reach a screen reader', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await one(tester, {'type': 'date', 'required': true}, null, (i) {
      i.error.value = 'This field is required.';
    });
    expect(find.bySemanticsLabel('Cap, required'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Cap\nPick a date')), findsOneWidget);
    expect(find.bySemanticsLabel('This field is required.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await one(tester, {'type': 'date', 'readOnly': true});
    final node = tester.getSemantics(find.bySemanticsLabel(RegExp('^Cap\n')));
    expect(node.hint, 'Read only');
    expect(node.flagsCollection.isReadOnly, isTrue);
    await tester.pumpWidget(const SizedBox());
    await one(tester, {'type': 'text', 'required': true});
    expect(find.bySemanticsLabel(RegExp('Cap, required')), findsWidgets);
    semantics.dispose();
  });

  /// Every icon button: a name, 44 to touch, 40 to see.
  Future<void> buttons(WidgetTester tester, List<String> labels) async {
    final semantics = tester.ensureSemantics();
    for (final label in labels) {
      final button = find.byWidgetPredicate(
        (w) => w is AppCircleIconButton && w.label == label,
      );
      expect(button, findsOneWidget, reason: label);
      expect(tester.getSize(button), const Size(44, 44), reason: label);
      expect(find.byTooltip(label), findsOneWidget, reason: label);
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
      expect(
        tester.getSize(
          find.descendant(of: button, matching: find.byType(Container)).first,
        ),
        const Size(40, 40),
        reason: label,
      );
    }
    semantics.dispose();
  }

  testWidgets('barcode and file actions are icon buttons', (tester) async {
    await one(tester, {'type': 'barcode'});
    await buttons(tester, ['Scan a code']);
    await tester.pumpWidget(const SizedBox());
    await one(tester, {'type': 'file', 'multi': true}, null, (i) {
      i.files.add(
        FormFileItem(name: 'a.pdf', size: 1)
          ..state.value = FormFileState.failed,
      );
    });
    await buttons(tester, ['Attach another file', 'Retry', 'Remove file']);
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('location actions are icon buttons', (tester) async {
    await _show(
      tester,
      LocationCard(
        value: null,
        maps: const StudioMaps(),
        hasMap: true,
        onUseMine: () {},
        onPickOnMap: () {},
      ),
    );
    await buttons(tester, [LocationCard.useMine, LocationCard.pickOnMap]);
    for (final width in [390.0, 320.0]) {
      await _show(
        tester,
        LocationCard(
          value: StudioPlaces.place.toValue(),
          maps: const StudioMaps(),
          hasMap: true,
          onChange: () {},
          onClear: () {},
          onOpenInMaps: (_) {},
        ),
        width: width,
        scale: width == 320 ? 1.3 : 1,
      );
      await buttons(tester, [
        LocationCard.change,
        LocationCard.openInMaps,
        LocationCard.clear,
      ]);
      expect(find.byType(AppButton), findsNothing);
      final address = tester.getRect(find.text(StudioPlaces.address));
      final edit = tester.getRect(find.byTooltip(LocationCard.change));
      expect(
        edit.top >= address.bottom,
        width == 320,
        reason: 'beside the address when there is room, else under it',
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('grid rows: icon only remove, a full-width Add row card', (
    tester,
  ) async {
    final def = FormDefinition.fromMap('f', 'user', {
      'sections': [
        {'name': 'g', 'caption': 'G', 'grid': true},
      ],
      'fields': [
        {'name': 'a', 'type': 'text', 'section': 'g'},
      ],
    });
    final grid = GridInput(def.sections.single, def.columnsOf('g'));
    grid.rows.add(RowInput({'a': FieldInput(def.fields.single, null)}));
    addTearDown(grid.dispose);
    await _show(
      tester,
      FormGridEditor(controller: _controller(), grid: grid),
      width: 320,
      scale: 1.3,
    );
    expect(find.text('Row 1'), findsOneWidget);
    await buttons(tester, ['Remove row 1']);
    final add = find.ancestor(
      of: find.text('Add row'),
      matching: find.byType(AppDashedBorder),
    );
    expect(tester.getSize(add).width, 320 - AppSpacing.sheetPaddingX * 2);
    expect(tester.getSize(add).height, greaterThanOrEqualTo(52));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the picker: title, clear, map type, the pin lifts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakePlaces()..location.grant = LocationGrant.denied;
    final c = LocationPickerController(places: fake.places)..onInit();
    addTearDown(c.onClose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Material(child: LocationPickerSheet(controller: c)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Location'), findsOneWidget);
    expect(find.byTooltip(LocationPickerSheet.clearSearch), findsNothing);
    await tester.enterText(find.byType(TextField), 'ab');
    await tester.pump(const Duration(milliseconds: 500));
    await buttons(tester, [
      LocationPickerSheet.clearSearch,
      LocationPickerSheet.satelliteView,
      LocationPickerSheet.locateMe,
    ]);
    await tester.tap(find.byTooltip(LocationPickerSheet.clearSearch));
    await tester.pump(const Duration(milliseconds: 500));
    expect(c.searchText.text, isEmpty);
    await tester.tap(find.byTooltip(LocationPickerSheet.satelliteView));
    await tester.pump(const Duration(milliseconds: 500));
    expect(c.isSatellite.value, isTrue);
    expect(find.byTooltip(LocationPickerSheet.mapView), findsOneWidget);
    double lift() =>
        (tester.widget<AnimatedPadding>(find.byType(AnimatedPadding)).padding
                as EdgeInsets)
            .bottom;
    expect(lift(), AppSpacing.mapPin);
    c.onMapMove(13, 80);
    await tester.pump(const Duration(milliseconds: 400));
    expect(lift(), AppSpacing.mapPin + AppSpacing.mapPinLift * 2);
    c.onMapIdle();
    await tester.pump(const Duration(seconds: 1));
    expect(lift(), AppSpacing.mapPin);
    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the whole sample form fits a narrow screen with large text', (
    tester,
  ) async {
    final data =
        jsonDecode(
              File('docs/form-samples/all_field_types.json').readAsStringSync(),
            )
            as Map;
    final def = FormDefinition.fromMap(
      'all_field_types',
      'admin',
      data['data']['tstruct'] as Map,
    );
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final direction in TextDirection.values) {
      final launch = FormLaunch(name: 'f', scope: 'admin', caption: 'All');
      Get.put(
        FormController(
          launch: launch,
          submissions: HarnessSubmissions(def),
          options: HarnessOptions(),
          loader: idleLoader(),
          store: FakeStore(),
          connectivity: FakeConnectivity(),
          logic: _AllShown(),
          files: FakeFiles(),
          places: FakePlaces().places,
        ),
        tag: launch.tag,
      );
      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: Directionality(textDirection: direction, child: child!),
          ),
          home: FormView(launch: launch),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(FormFieldRow), findsWidgets);
      expect(find.byType(FormGridEditor), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$direction');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
      Get.reset();
    }
  });
}
