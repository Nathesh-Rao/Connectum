import 'dart:async';

import 'package:connectum/data/db/app_database.dart';
import 'package:connectum/data/e2e/e2e_models.dart';
import 'package:connectum/data/models/message.dart';
import 'package:connectum/data/models/session_info.dart';
import 'package:connectum/data/repositories/conversation_repository.dart';
import 'package:connectum/data/repositories/e2e_repository.dart';
import 'package:connectum/data/repositories/encryption_policy.dart';
import 'package:connectum/data/repositories/message_repository.dart';
import 'package:connectum/data/session_store.dart';
import 'package:connectum/data/socket/socket_service.dart';
import 'package:connectum/features/conversation/widgets/message_status_mark.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Session extends Fake implements SessionStore {
  @override
  final current = Rxn<SessionInfo>();
  @override
  String? get orgId => 'org';
  @override
  String? get userId => 'Ann';
  @override
  bool get hasSession => true;
}

/// Records every command; answers a `/history` line from [history].
class _Socket extends Fake implements SocketService {
  final controller = StreamController<Map<String, dynamic>>.broadcast();
  final sent = <String>[];
  final history = <String, Map<String, dynamic>>{};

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
  Future<bool> sendCommand(String line) async {
    if (!isOnline) return false;
    sent.add(line);
    final answer = history[line];
    if (answer != null) {
      scheduleMicrotask(() => controller.add({'type': 'history', ...answer}));
    }
    return true;
  }
}

class _E2e extends Fake implements E2eRepository {
  E2eReading reading = const E2eReading.pending();

  @override
  Stream<void> get unlockRequests => const Stream.empty();
  @override
  Stream<void> get registrations => const Stream.empty();
  @override
  Future<E2eReading> open({
    required String text,
    required String convId,
    String? expectConv,
    E2eDeviceKeys? keys,
    Future<String?> Function(String user, String deviceId)? signKeyFor,
    Future<E2eDevicePublic?> Function(String user, String deviceId)? deviceFor,
    Map<String, ({String ecdh, String sign})>? testPins,
  }) async => reading;
}

class _Conversations extends Fake implements ConversationRepository {
  int inboxReads = 0;
  @override
  Future<void> syncInbox() async => inboxReads++;
  @override
  Stream<String> get receiptsChanged => const Stream.empty();
  @override
  Future<void> reload() async {}
  @override
  Future<void> requestLists() async {}
  @override
  Future<void> noteDelivered(String convId, String id) async {}
}

class _Policy extends Fake implements EncryptionPolicy {
  @override
  Future<E2eSendDecision> decideSend(
    String convId,
    ThreadFacts facts, {
    bool isLookup = true,
  }) async => const E2eSendDecision.plain();
  @override
  void onReconnected() {}
}

Map<String, dynamic> _item(
  int id,
  int ts,
  String from, {
  String text = 'hi',
  bool e2e = false,
}) => {
  'id': id,
  'ts': ts,
  'from': from,
  'text': text,
  'kind': 'chat',
  'deleted': false,
  'editedTs': null,
  'replyTo': null,
  if (e2e) 'e2e': true,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late AppDatabase db;
  late _Socket socket;
  late _E2e e2e;
  late _Conversations conversations;
  late MessageRepository repo;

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
    e2e = _E2e();
    conversations = _Conversations();
    repo = MessageRepository(
      db,
      _Session(),
      socket,
      conversations,
      _Policy(),
      e2e,
    )..onInit();
    repo.holdTimer = (_, run) => Timer(Duration.zero, run);
    await db.transaction(
      (sql) => ConversationRepository.ensure(sql, 'org', 'Ann', 'dm:bob'),
    );
    await repo.open('dm:bob');
  });

  tearDown(() async {
    await socket.controller.close();
    await databaseFactoryFfi.deleteDatabase(inMemoryDatabasePath);
  });

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 120));

  Future<void> emit(Map<String, dynamic> e) async {
    socket.controller.add(e);
    await settle();
  }

  Future<List<Message>> thread() => repo.readFor('org', 'Ann', 'dm:bob');

  Future<Map<String, Object?>> row() async => (await db.query(
    "SELECT unread, last_text, last_ts FROM conversations WHERE conv_id = 'dm:bob'",
  )).single;

  Map<String, dynamic> page(List<Map<String, dynamic>> list) => {
    'scope': 'dm',
    'with': 'bob',
    'now': 1,
    'list': list,
  };

  Future<void> changedByWeb() => emit({
    'type': 'sd_event',
    'event': 'conv_changed',
    'data': {'by': 'web'},
  });

  group('a message my other session sent', () {
    test(
      'is inserted once, in order, as mine, with the preview and no unread',
      () async {
        await emit({
          'type': 'private',
          'id': 10,
          'ts': 100,
          'from': 'bob',
          'text': 'first',
        });
        await db.update(
          "UPDATE conversations SET unread = 0 WHERE conv_id = 'dm:bob'",
        );
        socket.history['/history dm bob'] = page([
          _item(10, 100, 'bob', text: 'first'),
          _item(11, 200, 'Ann', text: 'from the web'),
        ]);
        await changedByWeb();
        final list = await thread();
        expect(list.map((m) => m.msgId), ['10', '11']);
        expect(list.last.isMine, isTrue);
        expect(list.last.text, 'from the web');
        expect((await row())['unread'], 0);
        expect((await row())['last_ts'], 200);
        expect(conversations.inboxReads, 1);
      },
    );

    test('a repeat of the same event or page adds nothing', () async {
      socket.history['/history dm bob'] = page([_item(11, 200, 'Ann')]);
      await changedByWeb();
      await changedByWeb();
      expect(await thread(), hasLength(1));
    });

    test('a change made by this phone is not read again', () async {
      await emit({
        'type': 'sd_event',
        'event': 'conv_changed',
        'data': {'by': 'mobile'},
      });
      expect(socket.sent.where((l) => l.startsWith('/history')), isEmpty);
    });

    test(
      'a chat that is not open is read when its newest id is ahead',
      () async {
        await db.update(
          "UPDATE conversations SET last_id = '11' WHERE conv_id = 'dm:bob'",
        );
        socket.history['/history dm bob'] = page([_item(11, 200, 'Ann')]);
        await changedByWeb();
        expect(socket.sent, contains('/history dm bob'));
        expect((await row())['last_ts'], 200);
      },
    );

    test('an encrypted copy is opened with this phone\'s keys', () async {
      e2e.reading = const E2eReading.ok('secret words');
      socket.history['/history dm bob'] = page([
        _item(11, 200, 'Ann', text: 'e2e1:envelope', e2e: true),
      ]);
      await changedByWeb();
      await repo.settleDecrypt();
      final m = (await thread()).single;
      expect(m.isMine, isTrue);
      expect(m.text, 'secret words');
      expect((await row())['unread'], 0);
    });

    Future<String> sendHello() async {
      await repo.sendText('dm:bob', 'hello');
      await settle();
      return socket.sent.firstWhere((l) => l.startsWith('/c ')).split(' ')[1];
    }

    test(
      'the local echo still takes its server id by client id, once',
      () async {
        final cid = await sendHello();
        expect((await thread()).single.isLocalTemp, isTrue);
        await emit({
          'type': 'dm_ack',
          'with': 'bob',
          'id': 12,
          'ts': 300,
          'cid': cid,
          'status': 'delivered',
        });
        socket.history['/history dm bob'] = page([
          _item(12, 300, 'Ann', text: 'hello'),
        ]);
        await changedByWeb();
        expect((await thread()).map((m) => m.msgId), ['12']);
      },
    );

    test(
      'the server copy arriving before the ack does not double it',
      () async {
        final cid = await sendHello();
        socket.history['/history dm bob'] = page([
          _item(12, 300, 'Ann', text: 'hello'),
        ]);
        await changedByWeb();
        await emit({
          'type': 'dm_ack',
          'with': 'bob',
          'id': 12,
          'ts': 300,
          'cid': cid,
        });
        final list = await thread();
        expect(list.map((m) => m.msgId), ['12']);
        expect(list.single.isMine, isTrue);
      },
    );
  });

  group('receipts', () {
    test(
      'a receipt by me, or the legacy read of my own name, ticks nothing',
      () async {
        await db.update(
          "UPDATE conversations SET unread = 0 WHERE conv_id = 'dm:bob'",
        );
        await emit({
          'type': 'private',
          'id': 1,
          'ts': 1,
          'from': 'bob',
          'text': 'x',
        });
        await db.update(
          "INSERT INTO messages(org_id, user_id, conv_id, msg_id, ts, sender, text, is_mine, status) "
          "VALUES('org','Ann','dm:bob','20',20,'Ann','mine',1,'sent')",
        );
        await emit({
          'type': 'sd_event',
          'event': 'receipt',
          'data': {
            'by': 'ann',
            'conversation': 'dm:bob',
            'kind': 'read',
            'upTo': 99,
          },
        });
        await emit({'type': 'dm_read', 'from': 'Ann'});
        final status = (await db.query(
          "SELECT status FROM messages WHERE msg_id = '20'",
        )).single['status'];
        expect(status, 'sent');
      },
    );

    test('a receipt by the other person still reads it', () async {
      await emit({
        'type': 'private',
        'id': 1,
        'ts': 1,
        'from': 'bob',
        'text': 'x',
      });
      await db.update(
        "INSERT INTO messages(org_id, user_id, conv_id, msg_id, ts, sender, text, is_mine, status) "
        "VALUES('org','Ann','dm:bob','20',20,'Ann','mine',1,'sent')",
      );
      await emit({
        'type': 'sd_event',
        'event': 'receipt',
        'data': {
          'by': 'bob',
          'conversation': 'dm:bob',
          'kind': 'read',
          'upTo': 20,
        },
      });
      final status = (await db.query(
        "SELECT status FROM messages WHERE msg_id = '20'",
      )).single['status'];
      expect(status, 'read');
    });
  });

  group('tick mark', () {
    test(
      'delivered and read show only in a direct chat; a note stops at sent',
      () {
        for (final s in MessageStatus.values) {
          final isTick =
              s == MessageStatus.delivered || s == MessageStatus.read;
          expect(MessageStatusMark.effectiveStatus(s, true), s);
          expect(
            MessageStatusMark.effectiveStatus(s, false),
            isTick ? MessageStatus.sent : s,
          );
        }
      },
    );
  });
}
