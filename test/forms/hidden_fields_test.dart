// Bugs 3 and 11 (Ticket): a hidden field is never shown, on a new form, on an
// edit with saved values, or on the record, while the contract's values are
// still sent. Conditions run in the real form-logic bundle.
import 'dart:io';

import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/forms/form_controller.dart';
import 'package:connectum/features/forms/models/form_launch.dart';
import 'package:connectum/features/forms/widgets/form_field_row.dart';
import 'package:connectum/features/tickets/models/ticket_rows.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../support/fake_socket.dart';
import '../support/form_harness.dart';
import '../support/native_form_logic.dart';
import '../support/options_fakes.dart';

const _fileId = 'a00000000000000000000001';

final _ticket = <String, Object?>{
  'sections': [
    {
      'name': 'closing',
      'caption': 'Closing',
      'condition': {'field': 'category', 'op': 'eq', 'value': 'Software'},
    },
  ],
  'fields': [
    {'name': 'subject', 'caption': 'Subject', 'type': 'text'},
    {
      'name': 'category',
      'caption': 'Category',
      'type': 'list',
      'options': ['Hardware', 'Software'],
    },
    {
      'name': 'myCategory',
      'caption': 'My Category',
      'type': 'text',
      'hidden': true,
      'calc': {'expr': 'category'},
    },
    {
      'name': 'desk',
      'caption': 'Desk',
      'type': 'text',
      'hidden': true,
      'default': 'Front',
    },
    {
      'name': 'stage',
      'caption': 'Stage',
      'type': 'list',
      'options': ['Open', 'Closed'],
      'status': true,
      'statusLocked': true,
    },
    {
      'name': 'serial',
      'caption': 'Serial number',
      'type': 'text',
      'condition': {'field': 'category', 'op': 'eq', 'value': 'Hardware'},
    },
    {'name': 'proof', 'caption': 'Proof', 'type': 'file'},
    {
      'name': 'proofNote',
      'caption': 'Proof note',
      'type': 'text',
      'condition': {'field': 'proof', 'op': 'notempty'},
    },
    {
      'name': 'version',
      'caption': 'Version',
      'type': 'text',
      'section': 'closing',
    },
  ],
};

const _saved = <String, dynamic>{
  'subject': 'Printer',
  'category': 'Hardware',
  'myCategory': 'Hardware',
  'desk': 'Back',
  'stage': 'Open',
  'serial': 'SN-1',
  'proof': [_fileId],
  'proofNote': 'See photo',
};

FormLaunch _edit() => FormLaunch(
  name: 'f',
  scope: 'user',
  caption: 'Ticket',
  mode: FormMode.edit,
  submissionId: '24',
  savedValues: _saved,
);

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

  Future<FormController> open([FormLaunch? launch]) async {
    final c = await openForm(formOf(_ticket), logic, launch: launch);
    addTearDown(c.onClose);
    await settle();
    return c;
  }

  List<String> shown(FormController c) => [
    for (final name in c.visibleSections())
      for (final f in c.definition!.fieldsOf(name))
        if (c.isVisible(f)) f.name,
  ];

  test('new ticket: hidden never shown; a hidden calc is sent, a hidden '
      'ordinary field is not', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final c = await open();
    expect(shown(c), ['subject', 'category', 'proof']);
    c.setValue(c.fields['category']!, 'Software');
    await settle();
    expect(shown(c), ['subject', 'category', 'proof', 'version']);
    final sent = c.buildValues();
    expect(sent['myCategory'], 'Software');
    expect(sent.containsKey('desk'), isFalse);
    expect(sent.containsKey('stage'), isFalse);
  });

  test('edit with saved values: hidden state follows the loaded values and '
      'every change', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final c = await open(_edit());
    expect(shown(c), ['subject', 'category', 'serial', 'proof', 'proofNote']);
    c.setValue(c.fields['category']!, 'Software');
    await settle();
    expect(shown(c), ['subject', 'category', 'proof', 'proofNote', 'version']);
    // A value changed by the form itself (a file removed) counts too.
    c.removeFile(c.fields['proof']!, c.fields['proof']!.files.single);
    await settle();
    expect(shown(c), ['subject', 'category', 'proof', 'version']);
    expect(c.buildValues().containsKey('proofNote'), isFalse);
  });

  testWidgets('the edit screen draws no hidden field', (tester) async {
    if (unusable != null) return markTestSkipped(unusable!);
    late FormController c;
    await tester.runAsync(() async {
      c = await openForm(formOf(_ticket), logic, launch: _edit());
      await settle();
    });
    addTearDown(c.onClose);
    tester.view.physicalSize = const Size(420, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                for (final f in c.definition!.fields)
                  FormFieldRow(controller: c, input: c.fields[f.name]!),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Serial number'), findsOneWidget);
    expect(find.textContaining('My Category'), findsNothing);
    expect(find.textContaining('Desk'), findsNothing);
    expect(find.textContaining('Stage'), findsNothing);
    expect(find.textContaining('Version'), findsNothing);
  });

  test('a calculation that fails still asks the conditions', () async {
    final c = await openForm(formOf(_ticket), _FailingCalc(), launch: _edit());
    addTearDown(c.onClose);
    expect(shown(c), isNot(contains('serial')));
  });

  test('the record lists no hidden field, grid columns included, though the '
      'record itself carries no structure', () {
    final def = formOf({
      'sections': [
        {'name': 'parts', 'caption': 'Parts', 'grid': true},
      ],
      'fields': [
        {'name': 'subject', 'type': 'text'},
        {'name': 'myCategory', 'type': 'text', 'hidden': true},
        {'name': 'part', 'type': 'text', 'section': 'parts'},
        {'name': 'cost', 'type': 'text', 'section': 'parts', 'hidden': true},
      ],
    });
    const ticket = Ticket(
      id: 24,
      by: 'ana',
      ts: 0,
      tstruct: 'f',
      values: {
        'subject': 'Printer',
        'myCategory': 'Secret',
        'parts': [
          {'part': 'Roller', 'cost': '900'},
        ],
      },
    );
    final rows = ticketValueRows(ticket, alsoHidden: def.recordHidden);
    final text = rows.map((r) => '${r.label} ${r.value}').join('|');
    expect(text, contains('Roller'));
    expect(text, isNot(contains('Secret')));
    expect(text, isNot(contains('900')));
  });
}

/// The calculations fail; the conditions still answer: none holds.
class _FailingCalc extends CalcLogic {
  @override
  Future<FormLogicResult<Map<String, dynamic>>> applyFormCalcs(
    List<Map<String, dynamic>> fields,
    List<Map<String, dynamic>> grids,
    Map<String, dynamic> values, {
    Map<String, dynamic>? put,
  }) async => const FormLogicResult.failed('boom');

  @override
  Future<FormLogicResult<Map<String, bool>>> evalConditions(
    Map<String, dynamic> values,
    List<Map<String, dynamic>> items,
  ) async =>
      FormLogicResult.ok({for (final i in items) i['k'] as String: false});
}
