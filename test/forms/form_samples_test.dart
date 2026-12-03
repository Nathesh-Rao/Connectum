import 'dart:convert';
import 'dart:io';

import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/debug/screenshots/data/studio_all_fields.dart';
import 'package:connectum/features/debug_form_json/form_definition_export.dart';
import 'package:connectum/features/forms/form_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../support/form_harness.dart';

Map<String, dynamic> _read(String name) =>
    (jsonDecode(File('docs/form-samples/$name.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

FormDefinition _definition(String name) {
  final data = _read(name)['data'] as Map;
  return FormDefinition.fromMap(
    (data['tstruct'] as Map)['name'] as String,
    'admin',
    data['tstruct'] as Map,
    rev: '${data['rev'] ?? ''}',
  );
}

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

void main() {
  test('the all-types sample has every type and parses completely', () {
    final raw = (_read('all_field_types')['data'] as Map)['tstruct'] as Map;
    final def = _definition('all_field_types');
    expect(def.isFull, isTrue);
    expect(def.fields, hasLength((raw['fields'] as List).length));
    expect({for (final f in def.fields) f.type}, FormRules.supportedTypes);
    expect(def.sections.where((s) => s.isGrid), hasLength(1));
    expect(def.sections.where((s) => s.condition != null), hasLength(1));
    expect(def.fieldOf('customerCode')!.isAutoFill, isTrue);
    expect(def.fieldOf('advance')!.isCalcEditable, isTrue);
  });

  for (final name in [
    'all_field_types',
    'punch_in',
    'punch_in_RECONSTRUCTED',
  ]) {
    test('$name builds the form model', () async {
      final def = _definition(name);
      final c = await openForm(def, _Logic());
      final inGrids = [
        for (final f in def.fields)
          if (def.isGridSection(f.section)) f,
      ];
      expect(c.fields, hasLength(def.fields.length - inGrids.length));
      expect(c.grids, hasLength(def.sections.where((s) => s.isGrid).length));
      expect(c.hasBlockingField.value, isFalse);
      c.onClose();
    });
  }

  test('the submit sample is what the app would send', () {
    final def = _definition('all_field_types');
    final args = _read('all_field_types.values')['args'] as Map;
    final values = (args['values'] as Map).cast<String, dynamic>();
    expect(args['name'], def.name);
    void check(String field, Object? sent) {
      final f = def.fieldOf(field);
      expect(f, isNotNull, reason: field);
      expect(FormRules.isSent(f!), isTrue, reason: field);
      expect(f.isHidden && !FormRules.isMadeFor(f), isFalse, reason: field);
      expect(
        FormRules.toSent(f, FormRules.fromSaved(f, sent)),
        sent,
        reason: field,
      );
    }

    for (final e in values.entries) {
      if (def.isGridSection(e.key)) {
        for (final row in e.value as List) {
          (row as Map).forEach((k, v) => check('$k', v));
        }
      } else {
        check(e.key, e.value);
      }
    }
  });

  test('Punch In says where it came from', () {
    expect((_read('punch_in')['_source'] as Map)['path'], contains('punch_in'));
    expect(
      (_read('punch_in_RECONSTRUCTED')['_source'] as Map)['kind'],
      startsWith('RECONSTRUCTED'),
    );
  });

  test('the studio draws the sample in the docs', () {
    expect(jsonDecode(studioAllFieldsReply), _read('all_field_types'));
  });

  test('the export hands over a definition and nothing private', () {
    final def = FormDefinition.fromMap('f', 'user', {
      'name': 'f',
      'caption': 'F',
      'owner': 'real.person',
      'apiToken': 'abc',
      'notifyUsers': ['real.person'],
      'approval': {
        'steps': [
          {'user': 'real.person', 'headers': 'x'},
        ],
      },
      'values': {'a': 'typed answer'},
      'fields': [
        {
          'name': 'who',
          'type': 'list',
          'source': 'users',
          'options': ['real.person'],
          'optionLabels': {'real.person': 'Real Person'},
          'optionData': {
            'real.person': {'city': 'Pune'},
          },
          'default': 'real.person',
        },
        {
          'name': 'kind',
          'type': 'list',
          'options': ['Sick', 'Casual'],
        },
        {
          'name': 'api',
          'type': 'selection',
          'api': 'https://example.com/list?key=abc',
          'caption': 'Ask someone@example.com',
        },
      ],
    }, rev: 'r1');
    final out = FormDefinitionExport.json(def);
    for (final private in [
      'real.person',
      'Real Person',
      'Pune',
      'abc',
      'typed answer',
      'someone@example.com',
      'headers',
    ]) {
      expect(out, isNot(contains(private)), reason: private);
    }
    expect(out, contains('Option 1 label'));
    expect(out, contains('Sick'));
    expect(out, contains('"tstruct.user.get"'));
    final back = FormDefinition.fromMap(
      'f',
      'user',
      (jsonDecode(out) as Map)['data']['tstruct'] as Map,
    );
    expect(back.fields, hasLength(3));
  });
}
