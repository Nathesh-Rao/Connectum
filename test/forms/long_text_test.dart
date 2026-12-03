import 'dart:convert';

import 'package:connectum/core/utils/long_text.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/db/app_database.dart';
import 'package:connectum/data/models/approval.dart';
import 'package:connectum/data/models/form_definition.dart';
import 'package:connectum/data/smart_view/models/sv_row.dart';
import 'package:connectum/data/smart_view/models/sv_source.dart';
import 'package:connectum/data/smart_view/sv_columns.dart';
import 'package:connectum/data/models/session_info.dart';
import 'package:connectum/data/records/record_size.dart';
import 'package:connectum/data/repositories/form_options_repository.dart';
import 'package:connectum/data/repositories/message_repository.dart';
import 'package:connectum/data/repositories/submission_repository.dart';
import 'package:connectum/data/session_store.dart';
import 'package:connectum/data/socket/socket_service.dart';
import 'package:connectum/features/forms/form_formats.dart';
import 'package:connectum/features/forms/form_rules.dart';
import 'package:connectum/features/inbox/models/inbox_card_rows.dart';
import 'package:connectum/features/inbox/models/inbox_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

FormFieldDef _field(Map<String, dynamic> raw) =>
    FormDefinition.fromMap('f', 'user', {
      'caption': 'F',
      'fields': [
        {'name': 'x', 'caption': 'X', ...raw},
      ],
    }).fields.single;

class _Session extends Fake implements SessionStore {
  @override
  final current = Rxn<SessionInfo>(
    const SessionInfo(orgId: 'org', userId: 'Ann', expiresTs: 1 << 50),
  );
  @override
  String? get orgId => 'org';
  @override
  String? get userId => 'Ann';
  @override
  bool get hasSession => true;
}

class _Socket extends Fake implements SocketService {
  final calls = <String>[];
  final cids = <Object?>[];
  Object? answer;

  @override
  final connection = SocketState.online.obs;
  @override
  bool get isOnline => true;

  @override
  Future<Map<String, dynamic>> sdCall(
    String action,
    Map<String, dynamic> args, {
    Duration timeout = const Duration(seconds: 12),
  }) async {
    calls.add(action);
    cids.add(args['cid']);
    final a = answer;
    if (a is SocketCallError) throw a;
    return {
      'submission': {'id': 7, 'tstruct': 'memo', 'values': args['values']},
      'recordStatus': '',
    };
  }
}

class _Options extends Fake implements FormOptionsRepository {
  @override
  Future<void> dropAfterSave() async {}
}

class _Messages extends Fake implements MessageRepository {
  @override
  Future<void> reloadAfterLocalChange() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  group('the field length', () {
    test('is read from `length` and nothing else', () {
      expect(_field({'type': 'text', 'length': 200}).length, 200);
      expect(_field({'type': 'text', 'length': 200.0}).length, 200);
      expect(_field({'type': 'text', 'length': ' 200 '}).length, 200);
      expect(_field({'type': 'text'}).length, isNull);
      expect(_field({'type': 'text', 'length': null}).length, isNull);
      expect(_field({'type': 'text', 'length': 0}).length, isNull);
      expect(_field({'type': 'text', 'length': -5}).length, isNull);
      expect(_field({'type': 'text', 'length': 2.5}).length, isNull);
      expect(_field({'type': 'text', 'length': 'abc'}).length, isNull);
      expect(_field({'type': 'text', 'width': 200}).length, isNull);
    });

    test('a text takes its length, else 50,000, never more', () {
      expect(FormFormats.maxLength(_field({'type': 'text'})), 50000);
      expect(
        FormFormats.maxLength(_field({'type': 'text', 'length': 120})),
        120,
      );
      expect(
        FormFormats.maxLength(_field({'type': 'text', 'length': 90000})),
        50000,
      );
    });

    test('a barcode keeps 5,000; a number has no character limit', () {
      expect(FormFormats.maxLength(_field({'type': 'barcode'})), 5000);
      expect(
        FormFormats.maxLength(_field({'type': 'number', 'length': 8})),
        isNull,
      );
    });
  });

  group('counting the way the server does (code points)', () {
    const family = '👨‍👩‍👧‍👦'; // seven code points, one letter to the eye
    const e1 = 'é'; // one code point
    const e2 = '\u0065\u0301'; // e and a combining accent: two

    test('code points, not units, graphemes or bytes', () {
      expect(FormFormats.charCount('😀'), 1);
      expect(FormFormats.charCount(family), 7);
      expect(FormFormats.charCount(e1), 1);
      expect(FormFormats.charCount(e2), 2);
      expect(FormFormats.charCount('日本語'), 3);
    });

    test('accented and emoji text is checked by characters, not bytes', () {
      final f = _field({'type': 'text', 'length': 10});
      expect(FormRules.check(f, e1 * 10), isNull); // 20 bytes
      expect(FormRules.check(f, '😀' * 10), isNull); // 40 bytes, 20 units
      expect(FormRules.check(f, '😀' * 11), 'Too long (max 10 characters).');
      expect(FormRules.check(f, 'a' * 10), isNull);
      expect(FormRules.check(f, 'a' * 11), isNotNull);
    });

    test('5,001 characters are fine now; 50,001 are not', () {
      final f = _field({'type': 'text'});
      expect(FormRules.check(f, 'a' * 5001), isNull);
      expect(FormRules.check(f, 'a' * 50000), isNull);
      expect(
        FormRules.check(f, 'a' * 50001),
        'Too long (max 50000 characters).',
      );
      expect(FormRules.check(f, '😀' * 50000), isNull);
      expect(FormRules.check(f, '😀' * 50001), isNotNull);
    });

    test('a barcode is still counted in bytes, up to 5,000', () {
      final f = _field({'type': 'barcode'});
      expect(FormRules.check(f, 'a' * 5000), isNull);
      expect(FormRules.check(f, 'a' * 5001), isNotNull);
      expect(FormRules.check(f, e1 * 2501), isNotNull); // 5,002 bytes
    });

    test('the limiter cuts a typed or pasted text at code points', () {
      TextEditingValue run(String text, int max) =>
          CodePointLimiter(max).formatEditUpdate(
            TextEditingValue.empty,
            TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: text.length),
            ),
          );
      expect(run('😀😀😀😀', 3).text, '😀😀😀');
      expect(run('${family}x', 7).text, family);
      expect(run('${family}x', 8).text, '${family}x');
      expect(run(family * 2, 8).text.runes.length, 8);
      expect(run(e2 * 5, 6).text.runes.length, 6);
      expect(run('abc', 3).text, 'abc');
      final cut = run('a' * 60000, 50000);
      expect(cut.text.length, 50000);
      expect(cut.selection.end, 50000);
      // No half a pair is ever left.
      expect(run('😀😀', 1).text.codeUnits.length, 2);
    });

    test('50,000 characters are cut and counted without noticeable delay', () {
      final watch = Stopwatch()..start();
      final text = '😀' * 60000;
      final cut = CodePointLimiter(
        50000,
      ).formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: text));
      expect(FormFormats.charCount(cut.text), 50000);
      for (var i = 0; i < 20; i++) {
        FormFormats.charCount(cut.text);
      }
      expect(watch.elapsedMilliseconds, lessThan(500));
    });
  });

  group('the 256 KB request', () {
    test('is measured in UTF-8 bytes of the whole frame', () {
      final small = RecordSize.requestBytes('tstruct.submit', {
        'name': 'memo',
        'values': {'a': 'é'},
        'cid': 'm-1',
      });
      final plain = RecordSize.requestBytes('tstruct.submit', {
        'name': 'memo',
        'values': {'a': 'e'},
        'cid': 'm-1',
      });
      expect(small, plain + 1);
      expect(
        RecordSize.isOver('x', {
          'values': {'a': 'a' * RecordSize.limit},
        }),
        isTrue,
      );
      expect(
        RecordSize.isOver('x', {
          'values': {'a': 'a' * 100000},
        }),
        isFalse,
      );
      // Multibyte text is over sooner than its length says.
      expect(
        RecordSize.isOver('x', {
          'values': {'a': '日' * 90000},
        }),
        isTrue,
      );
    });

    test('names the largest fields, biggest first', () {
      final values = {
        'small': 'a',
        'notes': 'n' * 200000,
        'details': 'd' * 70000,
        'other': 'o' * 10,
      };
      final top = RecordSize.largest(values, count: 2);
      expect([for (final t in top) t.key], ['notes', 'details']);
      final text = RecordSize.message(
        RecordSize.requestBytes('x', {'values': values}),
        values,
        (k) => {'notes': 'Notes', 'details': 'Details'}[k] ?? k,
      );
      expect(text, contains('too large'));
      expect(text, contains('256 KB'));
      expect(text, contains('Notes (196 KB)'));
      expect(text, contains('Details ('));
    });
  });

  group('a record over 256 KB in the outbox', () {
    late AppDatabase db;
    late _Socket socket;
    late SubmissionRepository repo;

    setUp(() async {
      final raw = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: AppDatabase.schemaVersion,
          onCreate: (d, _) =>
              AppDatabase.migrate(d, 0, AppDatabase.schemaVersion),
        ),
      );
      db = AppDatabase.withDatabase(raw);
      socket = _Socket();
      repo = SubmissionRepository(
        db,
        _Session(),
        socket,
        _Messages(),
        _Options(),
      );
    });

    tearDown(() async {
      await databaseFactoryFfi.deleteDatabase(inMemoryDatabasePath);
    });

    Future<Map<String, Object?>> entry() async =>
        (await db.query('SELECT * FROM outbox')).single;

    test('is never sent, stays failed and editable, and says why', () async {
      await repo.submitForm(
        'memo',
        {'title': 'Big one', 'notes': 'n' * 300000},
        cid: 'cid-big',
        scope: 'user',
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(socket.calls, isEmpty);
      final e = await entry();
      expect(e['status'], 'failed');
      expect(e['last_error'], contains('too large'));
      expect(e['last_error'], contains('notes'));
      // The record is still there, with the fields that make it big marked.
      final pending = await repo.pendingFor(e['ref_id']! as String);
      expect(pending, isNotNull);
      expect((pending!.values['notes'] as String).length, 300000);
      final fields = ((pending.errors as Map)['fields'] as Map)
          .cast<String, Object?>();
      expect(fields.keys, contains('notes'));

      // Trying again without a change fails the same way, with no send.
      await repo.retry(e['ref_id']! as String);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(socket.calls, isEmpty);
      expect((await entry())['status'], 'failed');
    });

    test('after it is shortened it is sent with the same cid', () async {
      await repo.submitForm(
        'memo',
        {'notes': 'n' * 300000},
        cid: 'cid-fix',
        scope: 'user',
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final ref = (await entry())['ref_id']! as String;
      await repo.resendFailed(ref, {'notes': 'short'});
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(socket.calls, hasLength(1));
      expect(socket.cids, ['cid-fix']);
    });

    test('a record that fits is sent as before', () async {
      await repo.submitForm(
        'memo',
        {'notes': 'n' * 50000},
        cid: 'cid-ok',
        scope: 'user',
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(socket.calls, hasLength(1));
    });

    test('a refusal by the server also stays failed, not retried', () async {
      socket.answer = const SocketCallError('too_large', 'Request too large.');
      await repo.submitForm(
        'memo',
        {'notes': 'n' * 1000},
        cid: 'cid-srv',
        scope: 'user',
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final e = await entry();
      expect(e['status'], 'failed');
      expect(e['last_error'], 'Request too large.');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(socket.calls, hasLength(1));
    });

    test('the form-side check names the fields before anything is queued', () {
      final reason = repo.sizeProblem(
        'memo',
        {'notes': 'n' * 300000},
        cid: 'c',
        scope: 'user',
      );
      expect(reason, contains('too large'));
      expect(
        repo.sizeProblem(
          'memo',
          {'notes': 'n' * 1000},
          cid: 'c',
          scope: 'user',
        ),
        isNull,
      );
      expect(
        repo.editSizeProblem('memo', '7', {'notes': 'n' * 300000}, cid: 'c'),
        isNotNull,
      );
    });
  });

  group('long text on screens', () {
    test('clip never splits a surrogate pair and never grows a short text', () {
      expect(LongText.clip('short'), 'short');
      final long = '${'a' * 399}😀${'b' * 100}';
      final clipped = LongText.clip(long);
      expect(clipped.endsWith('…'), isTrue);
      expect(clipped.length, lessThanOrEqualTo(LongText.card + 1));
      // The emoji straddles the cut: it is dropped whole.
      expect(clipped.contains('\uD83D'), isFalse);
    });

    test('inbox cards cut a 50,000 character answer; the detail does not', () {
      final row = InboxRow(
        id: 1,
        formId: 'f',
        form: 'Form',
        subject: 's',
        holder: 'a',
        raiser: 'a',
        ts: 1,
        fields: const {'notes': 'Notes'},
        values: {'notes': 'x' * 50000},
      );
      final card = inboxCardRows(row).single;
      expect(card.value.length, lessThanOrEqualTo(LongText.card + 1));
      final detail = inboxCardRows(row, maxChars: 1 << 30).single;
      expect(detail.value.length, 50000);
    });

    test(
      'approval cards and Smart View cards cut it; the record sheet keeps it',
      () {
        final a = Approval.tryParse({
          'id': 1,
          'type': 'submission',
          'data': {
            'summary': [
              {'caption': 'Notes', 'value': 'y' * 50000},
            ],
          },
        })!;
        expect(
          a.lines.single.value.length,
          lessThanOrEqualTo(LongText.card + 1),
        );

        final source = SvSource.tryParse({
          'name': 'memo',
          'caption': 'Memo',
          'keyField': 'title',
          'owner': 'a',
          'fields': [
            {'name': 'title', 'caption': 'Title', 'type': 'text'},
            {'name': 'notes', 'caption': 'Notes', 'type': 'text'},
          ],
        })!;
        final row = SvRow(
          id: 3,
          tstruct: 'memo',
          by: 'a',
          ts: 1,
          values: {'title': 'T' * 5000, 'notes': 'z' * 50000},
        );
        final data = SmartViewColumns.of(source).cardOf(row);
        expect(data.title.length, lessThanOrEqualTo(201));
        final notes = data.fields
            .firstWhere((f) => f.column.key == 'notes')
            .cell;
        expect(notes.text.length, lessThanOrEqualTo(LongText.card + 1));
        expect(notes.fullText.length, 50000);
        final cell = SmartViewColumns.of(source).cellOf(
          SmartViewColumns.of(
            source,
          ).columns.firstWhere((c) => c.key == 'notes'),
          row,
        );
        expect(cell.text.length, lessThanOrEqualTo(LongText.card + 1));
      },
    );

    testWidgets('a detail row folds a long text and unfolds on tap', (t) async {
      final text = 'word ' * 10000;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AppLongText(text, style: const TextStyle(fontSize: 14)),
            ),
          ),
        ),
      );
      Text shown() => t.widget<Text>(find.byType(Text).first);
      expect(shown().data!.length, lessThanOrEqualTo(LongText.preview + 1));
      expect(find.text('Show more'), findsOneWidget);
      await t.tap(find.text('Show more'));
      await t.pump();
      expect(shown().data!.length, 50000);
      expect(find.text('Show less'), findsOneWidget);
      await t.ensureVisible(find.text('Show less'));
      await t.tap(find.text('Show less'));
      await t.pump();
      expect(shown().data!.length, lessThanOrEqualTo(LongText.preview + 1));
    });

    testWidgets('a short text shows plain, with no toggle', (t) async {
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AppLongText('hello', style: TextStyle(fontSize: 14)),
          ),
        ),
      );
      expect(find.text('hello'), findsOneWidget);
      expect(find.text('Show more'), findsNothing);
    });
  });

  test('json of a 50,000 character record round-trips', () {
    final v = {'a': '😀' * 25000};
    expect(jsonDecode(jsonEncode(v)), v);
  });
}
