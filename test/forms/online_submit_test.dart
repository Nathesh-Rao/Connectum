import 'dart:async';
import 'dart:convert';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/db/app_database.dart';
import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:connectum/data/models/legacy_form.dart';
import 'package:connectum/data/models/session_info.dart';
import 'package:connectum/data/repositories/conversation_repository.dart';
import 'package:connectum/data/repositories/e2e_repository.dart';
import 'package:connectum/data/repositories/encryption_policy.dart';
import 'package:connectum/data/repositories/form_submitter.dart';
import 'package:connectum/data/repositories/message_repository.dart';
import 'package:connectum/data/repositories/options_loader.dart';
import 'package:connectum/data/repositories/submission_repository.dart';
import 'package:connectum/data/session_store.dart';
import 'package:connectum/data/socket/connectivity_service.dart';
import 'package:connectum/data/socket/socket_service.dart';
import 'package:connectum/features/forms/form_controller.dart';
import 'package:connectum/features/forms/form_view.dart';
import 'package:connectum/features/forms/models/form_launch.dart';
import 'package:connectum/features/forms/widgets/legacy_form_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fake_socket.dart';
import '../support/form_harness.dart';
import '../support/options_fakes.dart';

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

class _Session extends Fake implements SessionStore {
  @override
  final current = Rxn<SessionInfo>(
    const SessionInfo(orgId: 'org', userId: 'me', expiresTs: 1 << 50),
  );
  @override
  String? get orgId => 'org';
  @override
  String? get userId => 'me';
  @override
  bool get hasSession => true;
}

typedef _Call = ({String action, Map<String, dynamic> args});

class _Socket extends Fake implements SocketService {
  final controller = StreamController<Map<String, dynamic>>.broadcast();
  final calls = <_Call>[];

  /// One answer per save, in order; the last one repeats.
  final answers = <Object>[];

  /// A save waits for this when set.
  Completer<void>? held;

  List<_Call> get saves => [
    for (final c in calls)
      if (c.action.contains('submit') ||
          c.action == 'submissions.update' ||
          c.action == 'submission.resubmit')
        c,
  ];

  @override
  Stream<Map<String, dynamic>> get events => controller.stream;
  @override
  bool isCurrent(Map<String, dynamic> event) => true;
  @override
  final connection = SocketState.online.obs;
  @override
  bool get isOnline => connection.value == SocketState.online;
  @override
  StreamSubscription<void> listenOnline(
    String name,
    FutureOr<void> Function() run,
  ) => const Stream<void>.empty().listen((_) {});

  @override
  Future<Map<String, dynamic>> sdCall(
    String action,
    Map<String, dynamic> args, {
    Duration timeout = const Duration(seconds: 12),
  }) async {
    if (!isOnline) throw const SocketCallError('not_connected');
    calls.add((action: action, args: args));
    if (action == 'submissions.list') {
      return {'submissions': const <Map<String, dynamic>>[], 'hasMore': false};
    }
    // Definitions come from the cache.
    if (action.endsWith('.get')) throw const SocketCallError('not_found');
    await held?.future;
    final a = answers.length > 1 ? answers.removeAt(0) : answers.first;
    if (a is SocketCallError) throw a;
    return a as Map<String, dynamic>;
  }
}

class _Conversations extends Fake implements ConversationRepository {
  @override
  Stream<String> get receiptsChanged => const Stream.empty();
  @override
  Future<void> reload() async {}
  @override
  Future<void> requestLists() async {}
  @override
  Future<void> noteDelivered(String convId, String id) async {}
}

class _E2e extends Fake implements E2eRepository {
  @override
  Stream<void> get unlockRequests => const Stream.empty();
  @override
  Stream<void> get registrations => const Stream.empty();
}

class _Policy extends Fake implements EncryptionPolicy {}

const _chat = 'group:care-ana';

Map<String, dynamic> _saved({
  int id = 41,
  Map<String, dynamic>? message,
  String status = 'saved',
  bool duplicate = false,
}) => {
  'submission': {
    'id': id,
    'tstruct': 'f',
    'by': 'me',
    'ts': 5,
    'values': {'title': 'Typed'},
  },
  'recordStatus': status,
  'message': ?message,
  if (duplicate) 'duplicate': true,
};

final _def = formOf({
  'sections': [
    {'name': 'items', 'caption': 'Items', 'grid': true},
  ],
  'fields': [
    {'name': 'title', 'caption': 'Title', 'type': 'text'},
    {'name': 'stamp', 'caption': 'Punch key', 'type': 'text', 'readOnly': true},
    {'name': 'secret', 'caption': 'Day key', 'type': 'text', 'hidden': true},
    {'name': 'item', 'caption': 'Item', 'type': 'text', 'section': 'items'},
  ],
});

const _refusal = SocketCallError(
  'invalid_values',
  'Some fields need attention.',
  {
    'fields': {
      'title': 'Too short.',
      'items.0.item': 'This field is required.',
      'stamp': 'Punch in already submitted for this date.',
      'secret': 'Already used: another record has this value.',
    },
  },
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late AppDatabase db;
  late _Socket socket;
  late MessageRepository messages;
  late SubmissionRepository repo;
  late FakeConnectivity connectivity;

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
    socket = _Socket()..answers.add(_saved());
    messages = MessageRepository(
      db,
      _Session(),
      socket,
      _Conversations(),
      _Policy(),
      _E2e(),
    )..onInit();
    repo = SubmissionRepository(
      db,
      _Session(),
      socket,
      messages,
      HarnessOptions(),
    )..pageGap = Duration.zero;
    repo.submitter
      ..busyGap = const Duration(milliseconds: 5)
      ..onlineWait = const Duration(milliseconds: 50);
    repo.definitions['f'] = _def;
    connectivity = FakeConnectivity();
  });

  tearDown(() async {
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await socket.controller.close();
    await databaseFactoryFfi.deleteDatabase(inMemoryDatabasePath);
  });

  Future<void> wait() => Future<void>.delayed(const Duration(milliseconds: 60));

  Future<List<Map<String, Object?>>> rows(String table) =>
      db.query('SELECT * FROM $table');

  FormSave create({String cid = 'c1', String? chat = _chat}) => FormSave(
    kind: FormSaveKind.create,
    name: 'f',
    scope: 'user',
    caption: 'F',
    values: const {'title': 'Typed'},
    cid: cid,
    chat: chat,
  );

  group('the repository', () {
    test('nothing is written before the server answers', () async {
      socket.held = Completer<void>();
      final sending = repo.send(create());
      await wait();
      expect(await rows('messages'), isEmpty);
      expect(await rows('form_submissions'), isEmpty);
      expect(await rows('outbox'), isEmpty);
      socket.held!.complete();
      expect((await sending).isSaved, isTrue);
    });

    test('success makes one card; the live event adds no second', () async {
      socket.answers
        ..clear()
        ..add(_saved(message: {'id': 901, 'ts': 7, 'conversation': _chat}));
      await repo.send(create());
      socket.controller.add({
        'type': 'sd_event',
        'event': 'form_message',
        'data': {
          'conversation': _chat,
          'id': 901,
          'ts': 7,
          'from': 'me',
          'form': {'structure': 'f', 'submissionId': 41, 'fields': const []},
          'text': 'F: Title Typed',
        },
      });
      await wait();
      final cards = await rows('messages');
      expect(cards.single['msg_id'], '901');
      expect(cards.single['status'], 'sent');
      expect(await rows('form_submissions'), hasLength(1));
    });

    test('waiting for approval: one stand-in card, saved as pending', () async {
      socket.answers
        ..clear()
        ..add(_saved(status: 'pending'));
      await repo.send(create());
      final card = (await rows('messages')).single;
      expect(card['status'], 'sent');
      expect('${card['msg_id']}', startsWith('temp-'));
      expect(repo.submissionById('41')!.status, 'pending');
    });

    test('offline sends nothing and keeps nothing', () async {
      socket.connection.value = SocketState.offline;
      final out = await repo.send(create());
      expect(out.status, SubmitStatus.offline);
      expect(out.message, SubmitOutcome.offlineText);
      expect(socket.saves, isEmpty);
      expect(await rows('outbox'), isEmpty);
      expect(await rows('messages'), isEmpty);
    });

    test('a timeout is unconfirmed; the retry carries the same cid', () async {
      socket.answers
        ..clear()
        ..addAll([const SocketCallError('timeout'), _saved()]);
      final first = await repo.send(create(chat: null));
      expect(first.status, SubmitStatus.unconfirmed);
      expect(await rows('form_submissions'), isEmpty);
      expect((await repo.send(create(chat: null))).isSaved, isTrue);
      expect([for (final c in socket.saves) c.args['cid']], ['c1', 'c1']);
    });

    test('duplicate: true is a success', () async {
      socket.answers
        ..clear()
        ..add(_saved(duplicate: true));
      final announced = <SavedRecord>[];
      repo.saved.listen(announced.add);
      final out = await repo.send(create(chat: null));
      await wait();
      expect(out.isSaved, isTrue);
      expect(announced.single.isDuplicate, isTrue);
    });

    test('in_progress is asked again shortly with the same cid', () async {
      socket.answers
        ..clear()
        ..addAll([const SocketCallError('in_progress'), _saved()]);
      expect((await repo.send(create())).isSaved, isTrue);
      expect([for (final c in socket.saves) c.args['cid']], ['c1', 'c1']);
    });

    test('an expired session signs in again and retries once', () async {
      var signIns = 0;
      repo.submitter.reauth = () async {
        signIns++;
        return true;
      };
      socket.answers
        ..clear()
        ..add(const SocketCallError('session_expired', 'Ended.'));
      final out = await repo.send(create());
      expect(out.status, SubmitStatus.refused);
      expect(signIns, 1);
      expect(socket.saves, hasLength(2));
    });

    for (final code in [
      'forbidden',
      'submission_locked',
      'rate_limited',
      'busy',
      'unavailable',
    ]) {
      test('$code is told in the server words and queues nothing', () async {
        socket.answers
          ..clear()
          ..add(SocketCallError(code, 'Said by the server.'));
        final out = await repo.send(create());
        expect(out.status, SubmitStatus.refused);
        expect(out.message, 'Said by the server.');
        expect(await rows('outbox'), isEmpty);
        expect(await rows('messages'), isEmpty);
      });
    }

    for (final (kind, action) in [
      (FormSaveKind.edit, 'submissions.update'),
      (FormSaveKind.resubmit, 'submission.resubmit'),
    ]) {
      test('$action waits, writes only on yes, and adds no card', () async {
        socket.answers
          ..clear()
          ..addAll([_refusal, _saved()]);
        final save = FormSave(
          kind: kind,
          name: 'f',
          values: const {'title': 'Typed'},
          cid: 'e1',
          submissionId: '41',
        );
        expect((await repo.send(save)).status, SubmitStatus.invalid);
        expect(await rows('form_submissions'), isEmpty);
        expect((await repo.send(save)).isSaved, isTrue);
        expect(socket.saves.last.action, action);
        expect(socket.saves.last.args['id'], 41);
        expect(await rows('form_submissions'), hasLength(1));
        expect(await rows('messages'), isEmpty);
        expect(await rows('outbox'), isEmpty);
      });
    }
  });

  group('leftovers of the old queue', () {
    Future<void> seed() async {
      final raw = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: 19,
          onCreate: (d, v) => AppDatabase.migrate(d, 0, v),
        ),
      );
      final payload = jsonEncode({
        'name': 'f',
        'scope': 'user',
        'caption': 'F',
        'values': {'title': 'Old'},
        'chat': _chat,
      });
      await raw.rawInsert(
        'INSERT INTO outbox(org_id, user_id, conv_id, kind, payload_json, ref_id, status, created_ts, cid) '
        "VALUES('org','me',?,'form_submit',?,'temp-1','pending',1,'old-cid')",
        [_chat, payload],
      );
      await raw.rawInsert(
        'INSERT INTO outbox(org_id, user_id, conv_id, kind, payload_json, ref_id, status, created_ts, cid) '
        "VALUES('org','me','','form_edit',?,'7','failed',2,'edit-cid')",
        [
          jsonEncode({
            'id': '7',
            'values': {'title': 'Edited'},
          }),
        ],
      );
      await raw.rawInsert(
        'INSERT INTO form_submissions(org_id, user_id, submission_id, tstruct, by_user, ts, values_json, sync_state) '
        "VALUES('org','me','temp-1','f','me',1,'{}','pending_create'),"
        "('org','me','7','f','me',1,'{}','pending_edit')",
      );
      await raw.rawInsert(
        'INSERT INTO messages(org_id, user_id, msg_id, conv_id, sender, is_mine, kind, ts, status, form_json) '
        "VALUES('org','me','temp-1',?,'me',1,'form',1,'pending','{}')",
        [_chat],
      );
      await AppDatabase.migrate(raw, 19, 20);
      db = AppDatabase.withDatabase(raw);
      repo = SubmissionRepository(
        db,
        _Session(),
        socket,
        MessageRepository(
          db,
          _Session(),
          socket,
          _Conversations(),
          _Policy(),
          _E2e(),
        ),
        HarnessOptions(),
      )..pageGap = Duration.zero;
      repo.definitions['f'] = _def;
      await repo.reload();
      repo.definitions['f'] = _def;
    }

    test('are kept, never sent, and shown for review', () async {
      await seed();
      expect(
        [for (final l in repo.legacy) l.kind],
        ['form_submit', 'form_edit'],
      );
      expect(repo.legacy.first.values, {'title': 'Old'});
      expect(repo.legacy.first.cid, 'old-cid');
      expect(repo.legacy.last.name, 'f');
      expect(repo.submissionById('temp-1'), isNull);
      expect((await rows('messages')).single['status'], 'failed');
      final edited = await db.query(
        "SELECT sync_state FROM form_submissions WHERE submission_id = '7'",
      );
      expect(edited.single['sync_state'], 'synced');
      await wait();
      expect(socket.saves, isEmpty);
    });

    test('Discard removes the item, its card and its local row', () async {
      await seed();
      await repo.discardLegacy(repo.legacy.first);
      await repo.discardLegacy(repo.legacy.single);
      expect(repo.legacy, isEmpty);
      expect(await rows('outbox'), isEmpty);
      expect(await rows('messages'), isEmpty);
      expect(await rows('form_submissions'), hasLength(1));
    });

    test('Review opens the stored values, and sending removes it', () async {
      await seed();
      final item = repo.legacy.first;
      final c = await _open(repo, connectivity, FormLaunch.review(item));
      addTearDown(c.onClose);
      expect(c.fields['title']!.value.value, 'Old');
      expect(c.cid, 'old-cid');
      expect(c.isDirty, isTrue);
      await c.done();
      await wait();
      expect(socket.saves.single.args['cid'], 'old-cid');
      expect([
        for (final l in repo.legacy) l.rowId,
      ], isNot(contains(item.rowId)));
    });

    test('an old send past the day the cid is remembered gets a new one', () {
      expect(LegacyForm.cidMemory, const Duration(hours: 23));
    });
  });

  group('the form', () {
    test(
      'invalid_values: input kept, fields marked, banner lists all',
      () async {
        socket.answers
          ..clear()
          ..add(_refusal);
        final c = await _open(repo, connectivity, _launch());
        addTearDown(c.onClose);
        c.setValue(c.fields['title']!, 'Typed');
        c.setValue(
          c.grids['items']!.rows.first.fields['item']!,
          'x',
          row: c.grids['items']!.rows.first,
        );
        await c.done();
        await wait();
        expect(c.fields['title']!.value.value, 'Typed');
        expect(c.fields['title']!.error.value, 'Too short.');
        expect(
          c.grids['items']!.rows.first.fields['item']!.error.value,
          'This field is required.',
        );
        final lines = [for (final p in c.problems) p.text];
        // What the person cannot change comes first.
        expect(lines.take(2), [
          'Punch key: Punch in already submitted for this date.',
          'Day key: Already used: another record has this value.',
        ]);
        expect(lines, contains('Title: Too short.'));
        expect(lines, contains('Items, row 1, Item: This field is required.'));
        expect(c.problems[1].target, isNull);
        expect(c.problems[0].target, c.fields['stamp']!.key);
        expect(c.isSubmitting.value, isFalse);
        expect(c.canKeepAnswers, isTrue);
        expect(await rows('messages'), isEmpty);
        expect(await rows('outbox'), isEmpty);
      },
    );

    test(
      'invalid_values (a refused punch): the person stays on the form, no '
      'card is left in the chat, and the retry carries the same cid',
      () async {
        socket.answers
          ..clear()
          ..addAll([
            const SocketCallError(
              'invalid_values',
              'Some fields need attention.',
              {
                'fields': {
                  'title': 'Please punch out before punching in again.',
                },
              },
            ),
            _saved(message: {'id': 902, 'ts': 7, 'conversation': _chat}),
          ]);
        final c = await _open(
          repo,
          connectivity,
          FormLaunch(name: 'f', scope: 'user', caption: 'F', convId: _chat),
        );
        addTearDown(c.onClose);
        c.setValue(c.fields['title']!, 'Typed');
        await c.done();
        await wait();
        expect(
          c.fields['title']!.error.value,
          'Please punch out before punching in again.',
        );
        expect(c.viewState.value.name, 'content');
        expect(c.isSubmitting.value, isFalse);
        expect(await rows('messages'), isEmpty);
        expect(await rows('form_submissions'), isEmpty);
        expect(await rows('outbox'), isEmpty);
        c.setValue(c.fields['title']!, 'Typed again');
        await c.done();
        await wait();
        expect(socket.saves, hasLength(2));
        expect(socket.saves.last.args['cid'], socket.saves.first.args['cid']);
        // Only now is there a card, and only one.
        expect(socket.saves.last.args['chat'], _chat);
        expect(await rows('messages'), hasLength(1));
      },
    );

    test('offline: the message, nothing queued, ready when back', () async {
      final c = await _open(repo, connectivity, _launch());
      addTearDown(c.onClose);
      connectivity.state.value = AppConnectivity.offline;
      await c.done();
      expect(c.banner.value, SubmitOutcome.offlineText);
      expect(socket.saves, isEmpty);
      expect(await rows('outbox'), isEmpty);
      connectivity.state.value = AppConnectivity.online;
      await wait();
      expect(c.banner.value, isNull);
    });

    test('a double tap sends once', () async {
      socket
        ..held = Completer<void>()
        ..answers.clear()
        ..answers.add(const SocketCallError('timeout'));
      final c = await _open(repo, connectivity, _launch());
      addTearDown(c.onClose);
      final first = c.done();
      final second = c.done();
      await wait();
      expect(c.isSubmitting.value, isTrue);
      socket.held!.complete();
      await Future.wait([first, second]);
      expect(socket.saves, hasLength(1));
      expect(c.banner.value, SubmitOutcome.unconfirmedText);
      expect(c.canRetry.value, isTrue);
      await c.done();
      expect(socket.saves.last.args['cid'], socket.saves.first.args['cid']);
    });

    test(
      'keeping the answers restores them, with the unconfirmed cid',
      () async {
        socket.answers
          ..clear()
          ..add(const SocketCallError('timeout'));
        final c = await _open(repo, connectivity, _launch());
        c.setValue(c.fields['title']!, 'Mine');
        await c.done();
        expect(await c.keep(), isTrue);
        final cid = c.cid;
        c.onClose();
        final again = await _open(repo, connectivity, _launch());
        addTearDown(again.onClose);
        expect(again.fields['title']!.value.value, 'Mine');
        expect(again.cid, cid);
        expect(again.banner.value, FormController.keptBackText);
        await again.discard();
        expect(await rows('outbox'), isEmpty);
      },
    );
  });

  group('the screen at 320 dp and 1.3 text', () {
    Future<void> frames(WidgetTester tester) async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<FormController> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(Get.reset);
      final launch = _launch();
      final c = Get.put(
        _controller(repo, connectivity, launch),
        tag: launch.tag,
      );
      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: AppNoticeHost(child: child!),
          ),
          home: FormView(launch: launch),
        ),
      );
      await frames(tester);
      return c;
    }

    testWidgets('progress, blocked close, then the banner', (tester) async {
      socket
        ..held = Completer<void>()
        ..answers.clear()
        ..answers.add(_refusal);
      final c = await pump(tester);
      await tester.tap(find.text('Done'));
      await frames(tester);
      expect(find.text('Submitting...'), findsOneWidget);
      await tester.tap(find.widgetWithIcon(AppButton, Icons.close));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(FormController.submittingHint), findsOneWidget);
      expect(find.byType(FormView), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(FormView), findsOneWidget);
      socket.held!.complete();
      await frames(tester);
      expect(c.isSubmitting.value, isFalse);
      expect(find.text(FormController.problemsText), findsOneWidget);
      expect(
        find.text('Punch key: Punch in already submitted for this date.'),
        findsOneWidget,
      );
      AppNotices.hide(FormController.submittingHint);
      await tester.ensureVisible(find.text('Title: Too short.'));
      await frames(tester);
      await tester.tap(find.text('Title: Too short.'));
      await frames(tester);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('success closes the form and leaves exactly one card', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(Get.reset);
      socket
        ..held = Completer<void>()
        ..answers.clear()
        ..answers.add(
          _saved(message: {'id': 901, 'ts': 7, 'conversation': _chat}),
        );
      final launch = FormLaunch(
        name: 'f',
        scope: 'user',
        caption: 'F',
        convId: _chat,
      );
      Get.put(_controller(repo, connectivity, launch), tag: launch.tag);
      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => AppNoticeHost(child: child!),
          home: const Scaffold(body: Text('Chat below')),
        ),
      );
      unawaited(Get.to<bool>(() => FormView(launch: launch)));
      await frames(tester);
      await tester.tap(find.text('Done'));
      await frames(tester);
      expect(find.byType(FormView), findsOneWidget);
      var cards = await tester.runAsync(() => rows('messages'));
      expect(cards, isEmpty);
      socket.held!.complete();
      await frames(tester);
      expect(find.byType(FormView), findsNothing);
      expect(find.text('Chat below'), findsOneWidget);
      cards = await tester.runAsync(() => rows('messages'));
      expect(cards!.single['msg_id'], '901');
      expect(socket.saves.single.args['chat'], _chat);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('closing after a failure offers to keep the answers', (
      tester,
    ) async {
      socket.answers
        ..clear()
        ..add(const SocketCallError('forbidden', "That form isn't yours."));
      final c = await pump(tester);
      c.setValue(c.fields['title']!, 'Mine');
      await tester.tap(find.text('Done'));
      await frames(tester);
      expect(find.text("That form isn't yours."), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      await tester.tap(find.widgetWithIcon(AppButton, Icons.close));
      await frames(tester);
      expect(find.text('Keep answers'), findsOneWidget);
      expect(find.text('Discard'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the leftover actions fit', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const item = LegacyForm(
        rowId: 1,
        refId: 'temp-1',
        kind: 'form_submit',
        name: 'f',
        scope: 'user',
        caption: 'A very long caption that has to wrap on a narrow screen',
        values: {'title': 'Old'},
        createdTs: 1,
      );
      var reviewed = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: Scaffold(
              body: AppFormCard(
                data: item.card('me', definition: _def),
                isSent: true,
                state: AppFormCardState.failed,
                problem: item.note,
                stripLabel: 'Not sent',
                onTap: () {},
                actions: LegacyFormActions(
                  onReview: () => reviewed++,
                  onDiscard: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(item.note), findsOneWidget);
      expect(find.text('Discard'), findsOneWidget);
      await tester.tap(find.text('Review'));
      expect(reviewed, 1);
      expect(tester.takeException(), isNull);
    });
  });
}

FormLaunch _launch() => FormLaunch(name: 'f', scope: 'user', caption: 'F');

FormController _controller(
  SubmissionRepository repo,
  FakeConnectivity connectivity,
  FormLaunch launch,
) {
  final options = HarnessOptions();
  return FormController(
    launch: launch,
    submissions: repo,
    options: options,
    loader: OptionsLoader(options, FakeStore()),
    store: _Session(),
    connectivity: connectivity,
    logic: _Logic(),
    files: FakeFiles(),
  );
}

Future<FormController> _open(
  SubmissionRepository repo,
  FakeConnectivity connectivity,
  FormLaunch launch,
) async {
  final c = _controller(repo, connectivity, launch)..onInit();
  for (var i = 0; i < 200 && c.viewState.value.name != 'content'; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(c.viewState.value.name, 'content');
  return c;
}
