// Bug 10 (TimeSheet): grid rows judge their own conditions, a new row starts
// clean, the first save saves, and a locked record is not offered for Edit.
import 'dart:async';
import 'dart:io';

import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/form_submitter.dart';
import 'package:connectum/features/forms/form_controller.dart';
import 'package:connectum/features/forms/models/field_input.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../support/fake_socket.dart';
import '../support/form_harness.dart';
import '../support/native_form_logic.dart';
import '../support/options_fakes.dart';

Map<String, Object?> _sheet() => {
  'sections': [
    {'name': 'entries', 'caption': 'Entries', 'grid': true},
  ],
  'fields': [
    {'name': 'week', 'caption': 'Week', 'type': 'text'},
    {
      'name': 'type',
      'caption': 'Type',
      'type': 'list',
      'section': 'entries',
      'options': ['Ticket', 'Meeting'],
    },
    {
      'name': 'ticketNo',
      'caption': 'Ticket no',
      'type': 'text',
      'section': 'entries',
      'required': true,
      'condition': {'field': 'type', 'op': 'eq', 'value': 'Ticket'},
    },
    {
      'name': 'topic',
      'caption': 'Topic',
      'type': 'text',
      'section': 'entries',
      'condition': {'field': 'type', 'op': 'eq', 'value': 'Meeting'},
    },
    {
      'name': 'source',
      'caption': 'Source',
      'type': 'text',
      'section': 'entries',
      'hidden': true,
      'calc': {'expr': 'type'},
    },
  ],
};

class _Submissions extends HarnessSubmissions {
  _Submissions(super.def);

  final saves = <FormSave>[];

  @override
  String? sizeProblem(
    String name,
    Map<String, dynamic> values, {
    required String cid,
    String scope = '',
    String? chat,
  }) => null;

  @override
  Future<SubmitOutcome> send(FormSave save) async {
    saves.add(save);
    return const SubmitOutcome(SubmitStatus.saved);
  }
}

/// Answers the conditions from the row's type; each calculation waits for the
/// next gate, when one is set.
class _GatedLogic extends CalcLogic {
  final gates = <Completer<void>>[];

  @override
  Future<FormLogicResult<Map<String, dynamic>>> applyFormCalcs(
    List<Map<String, dynamic>> fields,
    List<Map<String, dynamic>> grids,
    Map<String, dynamic> values, {
    Map<String, dynamic>? put,
  }) async {
    if (gates.isNotEmpty) await gates.removeAt(0).future;
    return FormLogicResult.ok(values);
  }

  @override
  Future<FormLogicResult<Map<String, bool>>> evalConditions(
    Map<String, dynamic> values,
    List<Map<String, dynamic>> items,
  ) async => FormLogicResult.ok({
    for (final i in items)
      i['k'] as String: (i['r'] as Map?)?['type'] == (i['c'] as Map)['value'],
  });

  @override
  Future<FormLogicResult<Map<String, dynamic>>> withBlanks(
    List<String> ids,
    Map<String, dynamic> values,
  ) async => FormLogicResult.ok(values);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final root = Directory.current.path;
  late FormLogicService logic;
  String? unusable;

  setUpAll(() {
    // The form closes itself after a save: there is no navigator here.
    Get.testMode = true;
    unusable = useNativeFormLogic();
    logic = FormLogicService(FakeStore(), FakeSocket());
  });
  tearDownAll(() {
    logic.onClose();
    if (unusable == null) leaveNativeFormLogic(root);
  });

  Future<(FormController, _Submissions)> open() async {
    final def = formOf(_sheet());
    final repo = _Submissions(def);
    final c = await openForm(def, logic, submissions: repo);
    addTearDown(c.onClose);
    await settle();
    return (c, repo);
  }

  List<String> shown(FormController c, RowInput row) => [
    for (final col in c.grids['entries']!.columns)
      if (c.isVisible(col, row: row)) col.name,
  ];

  void set(FormController c, RowInput row, String field, String? value) =>
      c.setValue(row.fields[field]!, value, row: row);

  test(
    'each row judges its own conditions; a hidden column is sent only',
    () async {
      if (unusable != null) return markTestSkipped(unusable!);
      final (c, _) = await open();
      final grid = c.grids['entries']!;
      final first = grid.rows.single;
      final second = c.addRow(grid)!;
      set(c, first, 'type', 'Ticket');
      set(c, second, 'type', 'Meeting');
      set(c, first, 'ticketNo', 'T-1');
      set(c, second, 'topic', 'Plan');
      await settle();
      expect(shown(c, first), ['type', 'ticketNo']);
      expect(shown(c, second), ['type', 'topic']);
      expect(c.buildValues()['entries'], [
        {'type': 'Ticket', 'ticketNo': 'T-1', 'source': 'Ticket'},
        {'type': 'Meeting', 'topic': 'Plan', 'source': 'Meeting'},
      ]);
    },
  );

  test('a row deleted and added again starts clean', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final (c, _) = await open();
    final grid = c.grids['entries']!;
    final old = grid.rows.single;
    set(c, old, 'type', 'Ticket');
    set(c, old, 'ticketNo', 'T-1');
    await settle();
    c.removeRow(grid, old);
    final fresh = c.addRow(grid)!;
    await settle();
    expect(fresh.id, isNot(old.id));
    expect(fresh.fields['ticketNo']!.value.value, isNull);
    expect(fresh.fields['source']!.value.value, isNull);
    expect(shown(c, fresh), ['type']);
    set(c, fresh, 'type', 'Meeting');
    await settle();
    expect(shown(c, fresh), ['type', 'topic']);
    expect(c.buildValues()['entries'], [
      {'type': 'Meeting', 'source': 'Meeting'},
    ]);
  });

  test('the first Save saves', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final (c, repo) = await open();
    final row = c.grids['entries']!.rows.single;
    set(c, row, 'type', 'Meeting');
    await c.done();
    expect(repo.saves, hasLength(1));
    expect(c.banner.value, isNull);
  });

  test('a Save overtaken by a newer calculation waits for its conditions, so '
      'no second tap is needed', () async {
    final def = formOf(_sheet());
    final repo = _Submissions(def);
    final gated = _GatedLogic();
    final c = await openForm(def, gated, submissions: repo);
    addTearDown(c.onClose);
    await settle();
    final row = c.grids['entries']!.rows.single;
    // "Ticket" is answered: the required ticket number shows.
    set(c, row, 'type', 'Ticket');
    await settle();
    expect(shown(c, row), contains('ticketNo'));

    final first = Completer<void>(), second = Completer<void>();
    gated.gates.addAll([first, second]);
    final saving = c.done();
    // While the save's own calculation runs, the form changes the row.
    set(c, row, 'type', 'Meeting');
    await Future<void>.delayed(FormController.calcDelay * 2);
    first.complete();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(repo.saves, isEmpty);
    second.complete();
    await saving;
    expect(row.fields['ticketNo']!.error.value, isNull);
    expect(repo.saves, hasLength(1));
  });

  group('a submitted record opened again', () {
    FormCardData card(String? status, {bool canResubmit = false}) =>
        FormCardData(
          id: '7',
          caption: 'Time sheet',
          structure: 'f',
          scope: 'user',
          by: 'me',
          ts: 0,
          entries: const [],
          status: status,
          canResubmit: canResubmit,
          isServerEditable: true,
        );

    test('locked while pending, approved or declined', () {
      for (final status in ['pending', 'approved', 'rejected']) {
        expect(card(status).canEdit('me'), isFalse, reason: status);
        expect(card(status).canFix('me'), isFalse, reason: status);
      }
    });

    test('a returned one is fixed and sent again', () {
      expect(card('returned').canFix('me'), isTrue);
      expect(card('rejected', canResubmit: true).canFix('me'), isTrue);
    });

    test('a saved one only while the server says canEdit', () {
      expect(card(null).canEdit('me'), isTrue);
      expect(
        const FormCardData(
          id: '7',
          caption: 'c',
          structure: 'f',
          scope: 'user',
          by: 'me',
          ts: 0,
          entries: [],
        ).canEdit('me'),
        isFalse,
      );
    });
  });
}
