import 'dart:convert';
import 'dart:io';

import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:connectum/data/form_logic/form_logic_values.dart';
import 'package:connectum/features/forms/form_controller.dart';
import 'package:connectum/features/forms/form_rules.dart';
import 'package:connectum/features/forms/models/field_input.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickjs_engine/quickjs_engine.dart';

import '../support/fake_socket.dart';
import '../support/form_harness.dart';
import '../support/native_form_logic.dart';

/// The conditions and calculations of the published form logic, run in the
/// engine the app uses, and the form screen checked against the server's own
/// sample cases (`test/fixtures/forms`, copied from the web repository).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final root = Directory.current.path;
  final shim = File(
    'assets/form_logic/form-logic-host-shim.js',
  ).readAsStringSync();
  final bundle = File(
    'assets/form_logic/form-logic.bundle.js',
  ).readAsStringSync();
  final conditions = fixture('conditions')['conditions'] as List;
  final cases = fixture('cases');
  final samples = {
    for (final n in [
      'sample_types',
      'sample_condition',
      'sample_grid',
      'sample_calc',
    ])
      n: fixture(n),
  };
  late FormLogicService logic;
  String? unusable;

  setUpAll(() {
    unusable = useNativeFormLogic();
    logic = FormLogicService(FakeStore(), FakeSocket());
  });

  tearDownAll(() {
    logic.onClose();
    if (unusable == null) leaveNativeFormLogic(root);
  });

  test('every condition of the conformance file is met as it says', () {
    if (unusable != null) return markTestSkipped(unusable!);
    final rt = QuickJsRuntime2();
    addTearDown(rt.close);
    rt.evaluate(shim);
    rt.evaluate(bundle);
    final wrong = <String>[];
    for (final c in conditions.cast<Map>()) {
      final r = rt.evaluate(
        'String(ConnectumFormLogic.evalCondition('
        '${jsonEncode(c['cond'])}, ${jsonEncode(c['values'])}))',
      );
      if (r.stringResult != '${c['expect']}') wrong.add('${c['why']}');
    }
    expect(conditions.length, greaterThan(200));
    expect(wrong, isEmpty);
  });

  /// Puts the case's values into the form the way the editor holds them.
  Future<void> fill(FormController c, Map values) async {
    values.forEach((name, v) {
      final grid = c.grids[name];
      if (grid != null) {
        final rows = v as List;
        while (grid.rows.length < rows.length) {
          c.addRow(grid);
        }
        for (var i = 0; i < rows.length; i++) {
          (rows[i] as Map).forEach((cell, x) {
            final input = grid.rows[i].fields[cell]!;
            input.apply(FormRules.fromSaved(input.def, x));
            c.setValue(input, input.value.value, row: grid.rows[i]);
          });
        }
        return;
      }
      final FieldInput input = c.fields[name]!;
      input.apply(
        input.def.type == 'toggle'
            ? FormLogicValues.value('toggle', '$v'.trim())
            : FormRules.fromSaved(input.def, v),
      );
      c.setValue(input, input.value.value);
    });
    await settle();
  }

  Map<String, String> errorsOf(FormController c) => {
    for (final e in c.fields.entries) e.key: ?e.value.error.value,
    for (final g in c.grids.entries)
      for (var i = 0; i < g.value.rows.length; i++)
        for (final cell in g.value.rows[i].fields.entries)
          '${g.key}.$i.${cell.key}': ?cell.value.error.value,
  };

  for (final form in ['sample_condition', 'sample_types', 'sample_grid']) {
    final server = ((cases[form] as Map)['server'] as List).cast<Map>();
    for (var i = 0; i < server.length; i++) {
      final one = server[i];
      test('$form case $i refuses what the server refuses', () async {
        if (unusable != null) return markTestSkipped(unusable!);
        final c = await openForm(formOf(samples[form]!), logic);
        addTearDown(c.onClose);
        await fill(c, one['values'] as Map);
        await c.validate();
        final expected = one['expect'] as Map;
        final errors = errorsOf(c);
        if (expected['ok'] == true) {
          // Required fields the case leaves out are its own business.
          errors.removeWhere((k, _) => !(one['values'] as Map).containsKey(k));
          expect(errors, isEmpty);
        } else {
          final fields = (expected['fields'] as Map).cast<String, String>();
          expect(errors.keys, containsAll(fields.keys));
        }
      });
    }
  }

  for (final form in ['sample_calc', 'sample_grid']) {
    final calcs = ((cases[form] as Map)['calc'] as List).cast<Map>();
    for (var i = 0; i < calcs.length; i++) {
      test('$form calculation $i', () async {
        if (unusable != null) return markTestSkipped(unusable!);
        final c = await openForm(formOf(samples[form]!), logic);
        addTearDown(c.onClose);
        await fill(c, calcs[i]['values'] as Map);
        ((calcs[i]['expect'] as Map?) ?? const {}).forEach((name, want) {
          expect('${c.fields[name]!.value.value}', '$want', reason: '$name');
        });
        final rows = (calcs[i]['rows'] as List?) ?? const [];
        for (var r = 0; r < rows.length; r++) {
          (rows[r] as Map).forEach((name, want) {
            final grid = c.grids.values.single;
            expect('${grid.rows[r].fields[name]!.value.value}', '$want');
          });
        }
      });
    }
  }
}
