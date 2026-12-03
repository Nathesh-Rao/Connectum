import 'package:connectum/data/models/legacy_form.dart';
import 'dart:io';

import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:connectum/features/forms/form_controller.dart';
import 'package:connectum/features/forms/form_rules.dart';
import 'package:connectum/features/forms/models/field_input.dart';
import 'package:connectum/features/forms/models/form_launch.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_socket.dart';
import '../support/form_harness.dart';
import '../support/native_form_logic.dart';

/// One row per accepted type: the config, the value as the editor holds it
/// and the value on the wire.
const _types = <(String, Map<String, Object>, Object, Object)>[
  ('text', {}, '  hello ', 'hello'),
  ('date', {}, '2026-11-02', '2026-11-02'),
  ('time', {}, '09:30', '09:30'),
  ('wholenumber', {}, '7.0', 7),
  ('number', {'decimals': 2}, '12.50', 12.5),
  ('email', {}, 'Asha@Example.com', 'Asha@Example.com'),
  ('url', {}, 'https://a.example/b', 'https://a.example/b'),
  ('mobile', {}, '+91 98765-43210', '+91 98765-43210'),
  ('location', {}, '18.5, 73.8', {'lat': 18.5, 'lng': 73.8}),
  (
    'list',
    {
      'options': ['A', 'B'],
    },
    'A',
    'A',
  ),
  (
    'list',
    {
      'options': ['A', 'B'],
      'multi': true,
    },
    ['A', 'B'],
    ['A', 'B'],
  ),
  ('selection', {}, 'Red', 'Red'),
  ('fill', {}, 'G-02', 'G-02'),
  ('barcode', {}, '8901', '8901'),
  ('slot', {'of': 'who'}, '2026-11-02 09:30', '2026-11-02 09:30'),
  (
    'payment',
    {
      'methods': ['Cash', 'UPI'],
    },
    {'amount': '250', 'method': 'upi', 'status': 'paid'},
    {'amount': 250, 'method': 'UPI', 'status': 'paid'},
  ),
  ('file', {}, ['f1'], 'f1'),
  ('file', {'multi': true}, ['f1', 'f2'], ['f1', 'f2']),
  ('toggle', {}, 'Yes', 'Yes'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final root = Directory.current.path;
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

  test('the accepted types are exactly the server list', () {
    expect(FormRules.supportedTypes, {
      for (final t in _types) t.$1,
      'autogenerate',
    });
  });

  group('wire format', () {
    for (final (type, config, held, sent) in _types) {
      test('$type $config', () {
        final f = formOf({
          'fields': [
            {'name': 'x', 'type': type, ...config},
          ],
        }).fields.single;
        expect(FormRules.check(f, held), isNull);
        expect(FormRules.toSent(f, held), sent);
      });
    }

    test('an autogenerate is never sent', () {
      final f = formOf({
        'fields': [
          {'name': 'x', 'type': 'autogenerate'},
        ],
      }).fields.single;
      expect(FormRules.toSent(f, 'INV-1'), isNull);
    });

    test('empty values are never sent', () {
      for (final (type, config, _, _) in _types) {
        if (type == 'toggle') continue;
        final f = formOf({
          'fields': [
            {'name': 'x', 'type': type, ...config},
          ],
        }).fields.single;
        for (final empty in [null, '', '   ', <String>[]]) {
          expect(FormRules.toSent(f, empty), isNull, reason: '$type $empty');
        }
      }
    });

    for (final (config, value, message)
        in <(Map<String, Object>, String, String?)>[
          ({'type': 'number', 'length': 4}, '12.5', null),
          ({'type': 'number', 'length': 4}, '123.45', 'At most 4 digits.'),
          ({'type': 'number', 'length': 4}, '0012.500', null),
          (
            {'type': 'number', 'decimals': 1},
            '1.25',
            'At most 1 decimal place.',
          ),
          ({'type': 'number', 'decimals': 0}, '1.5', 'Enter a whole number.'),
          ({'type': 'wholenumber', 'length': 1}, '12', 'At most 1 digit.'),
          ({'type': 'wholenumber'}, '7.5', 'Enter a whole number.'),
          ({'type': 'selection'}, 'a', null),
        ]) {
      test('$config checks "$value"', () {
        final f = formOf({
          'fields': [
            {'name': 'x', ...config},
          ],
        }).fields.single;
        expect(FormRules.check(f, value), message);
      });
    }

    test('a selection choice is at most 500 characters', () {
      final f = formOf({
        'fields': [
          {'name': 'x', 'type': 'selection'},
        ],
      }).fields.single;
      expect(FormRules.check(f, 'a' * 501), 'Too long.');
    });
  });

  group('drawn and sent', () {
    // (field settings, drawn, sent) with the switch `on` set to No.
    const cond = {'field': 'on', 'op': 'eq', 'value': 'Yes'};
    final rows = <(String, Map<String, Object>, bool, bool)>[
      ('plain', {}, true, true),
      ('hidden, typed by a person', {'hidden': true}, false, false),
      ('hidden fill', {'hidden': true, 'autoFill': true}, false, true),
      (
        'hidden with fetch',
        {'hidden': true, 'fetch': <String, Object>{}},
        false,
        true,
      ),
      (
        'hidden fill, condition false',
        {'hidden': true, 'autoFill': true, 'condition': cond},
        false,
        false,
      ),
      ('statusLocked', {'statusLocked': true}, false, false),
      ('condition false', {'condition': cond}, false, false),
      ('section condition false', {'section': 's'}, false, false),
      ('read only', {'readOnly': true}, true, true),
    ];
    for (final (label, settings, isDrawn, isSent) in rows) {
      test(label, () async {
        if (unusable != null) return markTestSkipped(unusable!);
        final def = formOf({
          'sections': [
            {'name': 's', 'condition': cond},
          ],
          'fields': [
            {'name': 'on', 'type': 'toggle'},
            {'name': 'x', 'type': 'text', 'default': 'v', ...settings},
          ],
        });
        final c = await openForm(def, logic);
        addTearDown(c.onClose);
        final x = c.fields['x']!;
        x.apply('v');
        expect(c.isVisible(x.def), isDrawn);
        expect(c.buildValues().containsKey('x'), isSent);
      });
    }

    test('hiddenFields hides like the field\'s own hidden', () {
      final def = formOf({
        'hiddenFields': ['a'],
        'fields': [
          {'name': 'a', 'type': 'text'},
        ],
      });
      expect(def.fields.single.isNeverDrawn, isTrue);
    });

    test('hidden grid columns made for the person are worked out and sent; '
        'a hidden ordinary one is left out', () async {
      if (unusable != null) return markTestSkipped(unusable!);
      final def = formOf({
        'sections': [
          {'name': 'items', 'grid': true},
        ],
        'fields': [
          {'name': 'qty', 'type': 'wholenumber', 'section': 'items'},
          {
            'name': 'twice',
            'type': 'wholenumber',
            'section': 'items',
            'hidden': true,
            'calc': {'expr': 'qty*2'},
          },
          {'name': 'note', 'type': 'text', 'section': 'items', 'hidden': true},
        ],
      });
      final c = await openForm(def, logic);
      addTearDown(c.onClose);
      final grid = c.grids['items']!;
      c.addRow(grid);
      final qty = grid.rows[1].fields['qty']!..apply('3');
      c.setValue(qty, '3', row: grid.rows[1]);
      await settle();
      expect(grid.columns.map((f) => f.name), ['qty', 'twice']);
      expect(c.buildValues()['items'], [
        <String, dynamic>{},
        {'qty': 3, 'twice': 6},
      ]);
    });

    test('a type nobody knows is kept as it was saved', () async {
      if (unusable != null) return markTestSkipped(unusable!);
      final def = formOf({
        'fields': [
          {'name': 'x', 'type': 'hologram'},
        ],
      });
      final saved = {
        'x': {'a': 1},
      };
      final c = await openForm(
        def,
        logic,
        launch: FormLaunch(
          name: 'f',
          scope: 'user',
          caption: 'F',
          mode: FormMode.edit,
          submissionId: '5',
          savedValues: saved,
        ),
      );
      addTearDown(c.onClose);
      expect(c.buildValues(), saved);
    });
  });

  group('requiredWhen', () {
    final def = formOf({
      'fields': [
        {'name': 'on', 'type': 'toggle'},
        {
          'name': 'why',
          'type': 'text',
          'requiredWhen': {'field': 'on', 'op': 'eq', 'value': 'Yes'},
        },
        {
          'name': 'spaces',
          'type': 'text',
          'requiredWhen': {'field': 'why', 'op': 'notempty'},
        },
      ],
    });

    test('the star and the check follow the condition', () async {
      if (unusable != null) return markTestSkipped(unusable!);
      final c = await openForm(def, logic);
      addTearDown(c.onClose);
      final why = c.fields['why']!.def;
      expect(c.isRequiredNow(why), isFalse);
      expect(await c.validate(), isTrue);
      c.setValue(c.fields['on']!, 'Yes');
      await settle();
      expect(c.isRequiredNow(why), isTrue);
      expect(await c.validate(), isFalse);
      expect(c.fields['why']!.error.value, 'This field is required.');
      // Text of spaces is nothing.
      c.setValue(c.fields['why']!, '   ');
      await settle();
      expect(c.isRequiredNow(c.fields['spaces']!.def), isFalse);
    });
  });

  group('calculations', () {
    final def = formOf({
      'sections': [
        {'name': 'g', 'grid': true},
      ],
      'fields': [
        {'name': 'a', 'type': 'wholenumber'},
        {
          'name': 'b',
          'type': 'wholenumber',
          'calc': {'expr': 'a*2', 'editable': true},
        },
        {
          'name': 'locked',
          'type': 'wholenumber',
          'calc': {'expr': 'a*3'},
        },
        {
          'name': 'cell',
          'type': 'wholenumber',
          'section': 'g',
          'calc': {'expr': 'a*4', 'editable': true},
        },
      ],
    });

    test(
      'an editable one keeps what was typed; clearing brings it back',
      () async {
        if (unusable != null) return markTestSkipped(unusable!);
        final c = await openForm(def, logic);
        addTearDown(c.onClose);
        final a = c.fields['a']!;
        final b = c.fields['b']!;
        Future<void> type(FieldInput f, String v) async {
          f.apply(v);
          c.setValue(f, v);
          await settle();
        }

        await type(a, '5');
        expect(b.value.value, '10');
        expect(b.text.text, '10');
        expect(c.isLocked(b.def), isFalse);
        expect(c.isLocked(c.fields['locked']!.def), isTrue);
        final row = c.grids['g']!.rows.single;
        expect(c.isLocked(row.fields['cell']!.def, row: row), isTrue);
        await type(b, '99');
        await type(a, '6');
        expect(b.value.value, '99');
        expect(c.fields['locked']!.value.value, '18');
        await type(b, '');
        expect(b.value.value, '12');
      },
    );
  });

  group('inherit', () {
    final def = formOf({
      'fields': [
        {'name': 'cat', 'type': 'text'},
        {'name': 'override', 'type': 'toggle'},
        {
          'name': 'sla',
          'type': 'text',
          'required': true,
          'inherit': {'from': 'cat', 'field': 'sla', 'lock': 'override'},
        },
      ],
    });

    test(
      'locked takes the record value; unlocked keeps what was typed',
      () async {
        if (unusable != null) return markTestSkipped(unusable!);
        final options = HarnessOptions()
          ..onInherit = (v) => {
            'values': {if (v['cat'] != null) 'sla': '${v['cat']} days'},
            'locked': ['sla'],
          };
        final c = await openForm(def, logic, options: options);
        addTearDown(c.onClose);
        final sla = c.fields['sla']!;
        // Locked and empty: the server puts it in, so the phone does not ask.
        expect(await c.validate(), isTrue);
        c.setValue(c.fields['cat']!, '2');
        await settle();
        expect(sla.value.value, '2 days');
        expect(c.isLocked(sla.def), isTrue);
        c.setValue(c.fields['override']!, 'Yes');
        await settle();
        expect(c.isLocked(sla.def), isFalse);
        c.setValue(sla, 'mine');
        c.setValue(c.fields['cat']!, '3');
        await settle();
        expect(sla.value.value, 'mine');
        expect(c.buildValues()['sla'], 'mine');
      },
    );
  });

  group('server errors', () {
    final def = formOf({
      'sections': [
        {'name': 'items', 'caption': 'Items', 'grid': true},
        {
          'name': 'more',
          'caption': 'More',
          'condition': {'field': 'title', 'op': 'eq', 'value': 'x'},
        },
      ],
      'fields': [
        {'name': 'title', 'caption': 'Title', 'type': 'text'},
        {'name': 'secret', 'caption': 'Code', 'type': 'text', 'hidden': true},
        {
          'name': 'extra',
          'caption': 'Extra',
          'type': 'text',
          'section': 'more',
        },
        {'name': 'item', 'caption': 'Item', 'type': 'text', 'section': 'items'},
      ],
    });

    test(
      'fields, grid cells, and what is not on screen, all at once',
      () async {
        if (unusable != null) return markTestSkipped(unusable!);
        final c = await openForm(def, logic);
        addTearDown(c.onClose);
        c.addRow(c.grids['items']!);
        c.setValue(c.fields['title']!, 'typed');
        await settle();
        c.showServerErrors({
          'fields': {
            'title': 'Bad title',
            'items': 'Add at most 200 rows.',
            'items.1.item': 'Bad item',
            'items.7.item': 'No such row',
            'secret': 'Bad code',
            'extra': 'Bad extra',
          },
        });
        expect(c.fields['title']!.error.value, 'Bad title');
        expect(c.grids['items']!.error.value, 'Add at most 200 rows.');
        final rows = c.grids['items']!.rows;
        expect(rows[1].fields['item']!.error.value, 'Bad item');
        expect(rows[0].fields['item']!.error.value, isNull);
        final lines = [for (final p in c.problems) p.text];
        expect(lines, contains('Code: Bad code'));
        expect(lines, contains('Extra: Bad extra'));
        expect(lines, contains('Items, row 8, Item: No such row'));
        expect(lines, contains('Title: Bad title'));
        expect(c.fields['title']!.value.value, 'typed');
      },
    );
  });

  group('a refused edit', () {
    test(
      'comes back as typed, marked, unsaved, and Discard drops it',
      () async {
        if (unusable != null) return markTestSkipped(unusable!);
        final def = formOf({
          'fields': [
            {'name': 'x', 'type': 'text'},
          ],
        });
        final subs = HarnessSubmissions(def);
        const item = LegacyForm(
          rowId: 3,
          refId: '5',
          kind: 'form_edit',
          name: 'f',
          scope: 'user',
          caption: 'F',
          values: {'x': 'typed'},
          errors: {
            'fields': {'x': 'Already used.'},
          },
          createdTs: 1,
        );
        final FormController c = await openForm(
          def,
          logic,
          submissions: subs,
          launch: FormLaunch.review(item),
        );
        addTearDown(c.onClose);
        expect(c.fields['x']!.value.value, 'typed');
        expect(c.fields['x']!.error.value, 'Already used.');
        expect(c.isDirty, isTrue);
        await c.discard();
        expect(subs.discarded.single.rowId, 3);
      },
    );
  });
}
