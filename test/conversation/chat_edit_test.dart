import 'dart:async';
import 'dart:convert';

import 'package:connectum/core/utils/attachment_tag.dart';
import 'package:connectum/data/db/app_database.dart';
import 'package:connectum/data/e2e/e2e_crypto.dart';
import 'package:connectum/data/e2e/e2e_key_store.dart';
import 'package:connectum/data/e2e/e2e_models.dart';
import 'package:connectum/data/models/message.dart';
import 'package:connectum/data/models/reaction.dart';
import 'package:connectum/core/selection/selection_rules.dart';
import 'package:connectum/data/models/session_info.dart';
import 'package:connectum/data/repositories/conversation_repository.dart';
import 'package:connectum/data/repositories/e2e_repository.dart';
import 'package:connectum/data/repositories/encryption_policy.dart';
import 'package:connectum/data/repositories/message_repository.dart';
import 'package:connectum/data/session_store.dart';
import 'package:connectum/data/socket/socket_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Session extends Fake implements SessionStore {
  @override
  final current = Rxn<SessionInfo>(
    const SessionInfo(orgId: 'org', userId: 'Ann', expiresTs: 1 << 50),
  );
  final _values = <String, String>{};

  @override
  String? get orgId => current.value?.orgId;
  @override
  String? get userId => current.value?.userId;
  @override
  bool get hasSession => current.value != null;
  @override
  Future<String?> readValue(String key) async => _values[key];
  @override
  Future<void> writeValue(String key, String value) async =>
      _values[key] = value;
}

class _Socket extends Fake implements SocketService {
  final controller = StreamController<Map<String, dynamic>>.broadcast();
  final sent = <String>[];
  final history = <String, Map<String, dynamic>>{};
  String mode = 'required';
  bool isModeDown = false;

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
    if (action == 'e2e.status' && !isModeDown) return {'mode': mode};
    throw const SocketCallError('timeout');
  }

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
  _E2e(this.real);

  final E2eRepository real;
  E2eDeviceKeys? deviceKeys;
  List<E2eDevicePublic> devices = [];
  Object? devicesError;
  int devicesCalls = 0;
  bool isSetting = true;
  List<E2ePinChange> pins = [];
  final invalidated = <String>[];
  final regs = StreamController<void>.broadcast();

  @override
  Stream<void> get unlockRequests => const Stream.empty();
  @override
  Stream<void> get registrations => regs.stream;
  @override
  bool get isSettingUp => isSetting;
  @override
  Future<E2eDeviceKeys?> keys() async => deviceKeys;
  @override
  Future<Map<String, dynamic>> currentStatusArgs() async => {};
  @override
  Map<String, List<E2eDevicePublic>>? cachedDevices(List<String> users) => null;
  @override
  Future<Map<String, List<E2eDevicePublic>>> devicesOf(
    List<String> users, {
    bool isForced = false,
    Duration maxAge = const Duration(minutes: 5),
  }) async {
    devicesCalls++;
    final error = devicesError;
    if (error != null) throw error;
    return {for (final u in users) u.toLowerCase(): devices};
  }

  @override
  Future<List<E2ePinChange>> checkPins(
    Map<String, List<E2eDevicePublic>> byUser, {
    required bool isRecord,
  }) async => pins;
  @override
  void invalidate(Iterable<String> users) => invalidated.addAll(users);
  @override
  Future<String> seal(E2eSendDecision decision, String convId, String text) =>
      real.seal(decision, convId, text);
  E2eReading reading = const E2eReading.pending();
  Map<String, List<E2eDevicePublic>> members = {};
  final invalidatedGroups = <String>[];

  @override
  Map<String, List<E2eDevicePublic>>? cachedGroupDevices(String group) =>
      members.isEmpty ? null : members;
  @override
  Future<Map<String, List<E2eDevicePublic>>> groupDevices(String group) async =>
      members;
  @override
  void invalidateGroup(String group) => invalidatedGroups.add(group);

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
  @override
  Stream<String> get receiptsChanged => const Stream.empty();
  @override
  Future<void> reload() async {}
  @override
  Future<void> requestLists() async {}
  @override
  Future<void> noteDelivered(String convId, String id) async {}
}

/// A timer a test fires by hand: the 3 second hold has no wall clock here.
class _HandTimer implements Timer {
  _HandTimer(this.duration, this.callback);

  final Duration duration;
  final void Function() callback;
  bool isCancelled = false;
  bool isFired = false;

  @override
  void cancel() => isCancelled = true;
  @override
  bool get isActive => !isCancelled && !isFired;
  @override
  int get tick => 0;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late AppDatabase db;
  late _Session session;
  late _Socket socket;
  late _E2e e2e;
  late EncryptionPolicy policy;
  late MessageRepository repo;
  late List<_HandTimer> holds;
  late E2eDeviceKeys phone;
  late E2eDevicePublic other;
  late E2eDevicePublic third;

  final crypto = E2eCrypto();

  setUpAll(() async {
    phone = await crypto.generateDeviceKeys();
    other = (await crypto.generateDeviceKeys()).asPublic;
    third = (await crypto.generateDeviceKeys()).asPublic;
  });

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
    session = _Session();
    socket = _Socket()..mode = 'off';
    e2e = _E2e(E2eRepository(E2eKeyStore(), socket, session, db));
    policy = EncryptionPolicy(socket, session, e2e);
    repo = MessageRepository(db, session, socket, _Conversations(), policy, e2e)
      ..onInit();
    holds = [];
    repo.holdTimer = (d, cb) {
      final t = _HandTimer(d, cb);
      holds.add(t);
      return t;
    };
  });

  tearDown(() async {
    await socket.controller.close();
    await databaseFactoryFfi.deleteDatabase(inMemoryDatabasePath);
  });

  Future<void> settle([int ms = 140]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  Future<void> emit(Map<String, dynamic> e) async {
    socket.controller.add(e);
    await settle();
  }

  Future<int> count(String table, [String where = '1=1']) async {
    final rows = await db.query(
      'SELECT COUNT(*) AS n FROM $table WHERE $where',
    );
    return rows.first['n'] as int;
  }

  void useEncryption({String mode = 'required'}) {
    socket.mode = mode;
    e2e.devices = [phone.asPublic, other];
    e2e.members = {
      'ann': [phone.asPublic],
      'bob': [other],
    };
    e2e.deviceKeys = phone;
    policy.onReconnected();
  }

  /// A message of mine the server has, [ago] old, in [conv].
  Future<void> seed(
    String conv,
    int id,
    String text, {
    Duration ago = const Duration(minutes: 1),
    bool isMine = true,
    String status = 'sent',
    String kind = 'chat',
    bool isDeleted = false,
    bool isEnc = false,
  }) async {
    await db.transaction((sql) async {
      await ConversationRepository.ensure(sql, 'org', 'Ann', conv);
      await sql.insert(
        'INSERT INTO messages(org_id, user_id, msg_id, conv_id, sender, is_mine, kind, text, ts, status, is_deleted, '
        'is_encrypted_unsupported, decrypt_state, plaintext) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)',
        [
          'org',
          'Ann',
          '$id',
          conv,
          isMine ? 'Ann' : 'Bob',
          isMine ? 1 : 0,
          kind,
          isEnc ? 'e2e1:{}' : text,
          repo.clock() - ago.inMilliseconds,
          status,
          isDeleted ? 1 : 0,
          isEnc ? 1 : 0,
          isEnc ? 'ok' : null,
          isEnc ? text : null,
        ],
      );
    });
  }

  Future<Message> msg(String conv, int id) async => (await repo.readFor(
    'org',
    'Ann',
    conv,
  )).firstWhere((m) => m.msgId == '$id');

  Map<String, dynamic> envelopeOf(String line) {
    final text = line.split(' ').skip(4).join(' ');
    expect(
      E2eCrypto.isEnvelope(text),
      isTrue,
      reason: 'not an envelope: $line',
    );
    return jsonDecode(text.substring(E2eCrypto.prefix.length))
        as Map<String, dynamic>;
  }

  Future<bool> canEdit(String conv, int id) async =>
      repo.canEditChat(await msg(conv, id));

  group('Edit shown: own sendable text message at any age', () {
    for (final conv in ['dm:bob', 'group:team']) {
      for (final (i, age) in [
        const Duration(minutes: 5),
        const Duration(minutes: 20),
        const Duration(days: 3),
      ].indexed) {
        test('plain $conv, ${age.inMinutes} minutes old', () async {
          await seed(conv, 30 + i, 'hello', ago: age);
          expect(await canEdit(conv, 30 + i), isTrue);
          expect(await repo.editText('${30 + i}', 'changed'), isTrue);
          await settle();
          expect(
            socket.sent.last,
            conv == 'dm:bob'
                ? '/edit dm bob ${30 + i} changed'
                : '/edit group team ${30 + i} changed',
          );
        });
      }
      test('plain $conv', () async {
        await seed(conv, 1, 'hello', ago: const Duration(minutes: 14));
        expect(await canEdit(conv, 1), isTrue);
        final target = SelectionTarget(
          id: '1',
          canEdit: await canEdit(conv, 1),
        );
        expect(SelectionRules.available([target]), [SelectionAction.edit]);
      });
      test('encrypted $conv', () async {
        await seed(conv, 2, 'secret', isEnc: true);
        expect(await canEdit(conv, 2), isTrue);
      });
    }
  });

  group('Edit hidden', () {
    test('other people, pending, failed, deleted, files, forms', () async {
      await seed('dm:bob', 1, 'theirs', isMine: false);
      expect(await canEdit('dm:bob', 1), isFalse);
      await seed(
        'dm:bob',
        2,
        'theirs, old',
        isMine: false,
        ago: const Duration(days: 3),
      );
      expect(await canEdit('dm:bob', 2), isFalse);
      await seed('dm:bob', 3, 'pending', status: 'pending');
      expect(await canEdit('dm:bob', 3), isFalse);
      await seed('dm:bob', 4, 'failed', status: 'failed');
      expect(await canEdit('dm:bob', 4), isFalse);
      await seed('dm:bob', 5, 'gone', isDeleted: true);
      expect(await canEdit('dm:bob', 5), isFalse);
      await seed(
        'dm:bob',
        6,
        '[ATTACHMENT:{"kind":"image","name":"a.png","url":"/uploads/a.png","type":"image/png","size":"1 KB"}]',
      );
      expect(await canEdit('dm:bob', 6), isFalse);
      await seed('dm:bob', 7, 'form', kind: 'form');
      expect(await canEdit('dm:bob', 7), isFalse);
    });
  });

  group('one reaction per person', () {
    late List<_HandTimer> waits;

    setUp(() {
      waits = [];
      repo.reactionTimer = (d, cb) {
        final t = _HandTimer(d, cb);
        waits.add(t);
        return t;
      };
    });

    Future<void> seedReactions(
      String conv,
      int id,
      List<List<String>> r,
    ) async {
      await seed(conv, id, 'hi', isMine: false);
      await db.update(
        'UPDATE messages SET reactions_json = ? WHERE msg_id = ?',
        [
          jsonEncode([
            for (final p in r) {'user': p[0], 'emoji': p[1]},
          ]),
          '$id',
        ],
      );
    }

    Future<Set<String>> mineOn(String conv, int id) async =>
        Reaction.mineOf((await msg(conv, id)).reactionsJson, 'ann');

    Future<int> countOf(String conv, int id, String emoji) async {
      final r = Reaction.parse((await msg(conv, id)).reactionsJson, 'ann');
      return r.where((x) => x.emoji == emoji).firstOrNull?.count ?? 0;
    }

    for (final conv in ['dm:bob', 'group:team']) {
      test(
        '$conv: first reaction shows at once and the event settles it',
        () async {
          await seedReactions(conv, 40, []);
          final m = await msg(conv, 40);
          expect(await repo.react(m, '👍'), ReactResult.sent);
          expect(
            socket.sent.last,
            conv == 'dm:bob'
                ? '/react dm bob 40 👍'
                : '/react group team 40 👍',
          );
          expect(await mineOn(conv, 40), {'👍'});
          await emit({
            'type': conv == 'dm:bob' ? 'dm_reaction' : 'group_reaction',
            'messageId': 40,
            'reactions': [
              {'user': 'Ann', 'emoji': '👍'},
            ],
          });
          expect(await mineOn(conv, 40), {'👍'});
          expect(await countOf(conv, 40, '👍'), 1);
          expect(waits.single.isCancelled, isTrue);
        },
      );
    }

    test('a different emoji replaces mine and others are untouched', () async {
      await seedReactions('dm:bob', 41, [
        ['bob', '👍'],
        ['Ann', '👍'],
      ]);
      await repo.react(await msg('dm:bob', 41), '❤️');
      expect(await mineOn('dm:bob', 41), {'❤️'});
      expect(await countOf('dm:bob', 41, '👍'), 1);
      expect(await countOf('dm:bob', 41, '❤️'), 1);
    });

    test('the same emoji again removes it', () async {
      await seedReactions('dm:bob', 42, [
        ['Ann', '🔥'],
        ['bob', '🔥'],
      ]);
      await repo.react(await msg('dm:bob', 42), '🔥');
      expect(await mineOn('dm:bob', 42), isEmpty);
      expect(await countOf('dm:bob', 42, '🔥'), 1);
    });

    test('older several of mine: the new emoji replaces all of them', () async {
      await seedReactions('dm:bob', 43, [
        ['Ann', '👍'],
        ['Ann', '😂'],
      ]);
      await repo.react(await msg('dm:bob', 43), '🙏');
      expect(await mineOn('dm:bob', 43), {'🙏'});
    });

    test('others replacing theirs through events: counts follow', () async {
      await seedReactions('group:team', 44, [
        ['bob', '👍'],
        ['cy', '👍'],
      ]);
      expect(await countOf('group:team', 44, '👍'), 2);
      await emit({
        'type': 'group_reaction',
        'messageId': 44,
        'reactions': [
          {'user': 'bob', 'emoji': '😂'},
          {'user': 'cy', 'emoji': '👍'},
        ],
      });
      expect(await countOf('group:team', 44, '👍'), 1);
      expect(await countOf('group:team', 44, '😂'), 1);
      await emit({
        'type': 'group_reaction',
        'messageId': 44,
        'reactions': <Map<String, dynamic>>[],
      });
      expect(
        Reaction.parse((await msg('group:team', 44)).reactionsJson, 'ann'),
        isEmpty,
      );
    });

    test('an older event does not undo my tap while it waits', () async {
      await seedReactions('dm:bob', 45, [
        ['bob', '👍'],
      ]);
      await repo.react(await msg('dm:bob', 45), '❤️');
      await emit({
        'type': 'dm_reaction',
        'messageId': 45,
        'reactions': [
          {'user': 'bob', 'emoji': '😂'},
        ],
      });
      expect(await mineOn('dm:bob', 45), {'❤️'});
      expect(await countOf('dm:bob', 45, '😂'), 1);
      await emit({
        'type': 'dm_reaction',
        'messageId': 45,
        'reactions': [
          {'user': 'Ann', 'emoji': '❤️'},
          {'user': 'bob', 'emoji': '😂'},
        ],
      });
      expect(await mineOn('dm:bob', 45), {'❤️'});
      expect(waits.single.isCancelled, isTrue);
    });

    test('refused: the old list comes back with the server words', () async {
      await seedReactions('dm:bob', 46, [
        ['Ann', '👍'],
      ]);
      final notices = <String>[];
      repo.notices.listen(notices.add);
      await repo.react(await msg('dm:bob', 46), '❤️');
      expect(await mineOn('dm:bob', 46), {'❤️'});
      await emit({
        'type': 'error',
        'cmd': 'react',
        'code': 'rate_limited',
        'text': 'Too many commands -- slow down',
      });
      expect(await mineOn('dm:bob', 46), {'👍'});
      expect(notices, ['Too many commands -- slow down']);
    });

    test('no answer in time: the old list comes back', () async {
      await seedReactions('dm:bob', 47, []);
      final notices = <String>[];
      repo.notices.listen(notices.add);
      await repo.react(await msg('dm:bob', 47), '👍');
      waits.single.callback();
      await settle();
      expect(await mineOn('dm:bob', 47), isEmpty);
      expect(notices, [MessageRepository.couldNotReact]);
    });

    test('offline: nothing changes', () async {
      await seedReactions('dm:bob', 48, []);
      socket.connection.value = SocketState.offline;
      expect(
        await repo.react(await msg('dm:bob', 48), '👍'),
        ReactResult.needsConnection,
      );
      expect(await mineOn('dm:bob', 48), isEmpty);
    });

    test('an encrypted message takes a reaction like any other', () async {
      useEncryption();
      await seed('dm:bob', 49, 'secret', isEnc: true, isMine: false);
      await repo.react(await msg('dm:bob', 49), '👍');
      expect(socket.sent.last, '/react dm bob 49 👍');
      expect(await mineOn('dm:bob', 49), {'👍'});
    });

    test('the highlight marks only my current emoji', () async {
      await seedReactions('dm:bob', 50, [
        ['bob', '👍'],
        ['Ann', '❤️'],
      ]);
      final chips = Reaction.parse(
        (await msg('dm:bob', 50)).reactionsJson,
        'ann',
      );
      expect(
        {
          for (final r in chips)
            if (r.isMine) r.emoji,
        },
        {'❤️'},
      );
    });
  });

  group('edit of a message with several files', () {
    String t(String n) =>
        '[ATTACHMENT:{"kind":"file","name":"$n","size":"1 KB","url":"/uploads/$n","type":"x"}]';

    test('several files can be edited; one file cannot', () async {
      await seed('dm:bob', 20, 'hi ${t('a')}${t('b')}');
      await seed('dm:bob', 21, 'hi ${t('a')}');
      expect(await canEdit('dm:bob', 20), isTrue);
      expect(await canEdit('dm:bob', 21), isFalse);
    });

    test('the words change and the same tags go out again, in order', () async {
      await seed('dm:bob', 22, 'old ${t('a')}${t('b')}');
      final m = await msg('dm:bob', 22);
      final rebuilt = AttachmentMessage.parse(m.text).withWords('new words');
      expect(await repo.editText('22', rebuilt), isTrue);
      await settle();
      expect(socket.sent.last, '/edit dm bob 22 new words ${t('a')}${t('b')}');
    });

    test(
      'a line over 2000 characters is allowed when it carries tags',
      () async {
        final tags = [for (var i = 0; i < 10; i++) t('f$i' * 30)].join();
        await seed('dm:bob', 23, 'hi $tags');
        final m = await msg('dm:bob', 23);
        final rebuilt = AttachmentMessage.parse(m.text).withWords('changed');
        expect(rebuilt.length, greaterThan(2000));
        expect(await repo.editText('23', rebuilt), isTrue);
      },
    );
  });

  group('plain edit', () {
    test(
      'queued: new text at once with a clock, no cid, echo settles it',
      () async {
        await seed('dm:bob', 10, 'first');
        expect(await repo.editText('10', 'second'), isTrue);
        await settle();
        expect(socket.sent.last, '/edit dm bob 10 second');
        var m = await msg('dm:bob', 10);
        expect(m.text, 'second');
        expect(m.isEditPending, isTrue);
        await emit({
          'type': 'dm_edited',
          'messageId': 10,
          'text': 'second',
          'editedTs': 5000,
          'userA': 'ann',
          'userB': 'bob',
        });
        m = await msg('dm:bob', 10);
        expect(m.text, 'second');
        expect(m.isEditPending, isFalse);
        expect(m.editedTs, 5000);
        expect(await count('outbox'), 0);
      },
    );

    test(
      'expired from the server: dropped, old text back, never retried',
      () async {
        await seed('group:team', 12, 'before');
        final notices = <String>[];
        repo.notices.listen(notices.add);
        await repo.editText('12', 'after');
        await settle();
        expect(socket.sent.last, '/edit group team 12 after');
        await emit({
          'type': 'edit_denied',
          'messageId': 12,
          'reason': 'expired',
        });
        final m = await msg('group:team', 12);
        expect(m.text, 'before');
        expect(m.isEditPending, isFalse);
        expect(await count('outbox'), 0);
        expect(notices, [MessageRepository.editLimitReached]);
        final before = socket.sent.length;
        await repo.flush();
        await settle();
        expect(socket.sent, hasLength(before));
      },
    );

    test('deleted removes the message', () async {
      await seed('dm:bob', 13, 'x');
      await repo.editText('13', 'y');
      await settle();
      await emit({'type': 'edit_denied', 'messageId': 13, 'reason': 'deleted'});
      expect((await msg('dm:bob', 13)).isDeleted, isTrue);
      expect(await count('outbox'), 0);
    });

    test('the server\'s own words are shown when it sends them', () async {
      await seed('dm:bob', 15, 'a');
      final notices = <String>[];
      repo.notices.listen(notices.add);
      await repo.editText('15', 'b');
      await settle();
      await emit({
        'type': 'edit_denied',
        'messageId': 15,
        'reason': 'forbidden',
        'text': 'Not your message',
      });
      expect((await msg('dm:bob', 15)).text, 'a');
      expect(notices, ['Not your message']);
    });

    test('forbidden restores the text and says so', () async {
      await seed('dm:bob', 14, 'a');
      final notices = <String>[];
      repo.notices.listen(notices.add);
      await repo.editText('14', 'b');
      await settle();
      await emit({
        'type': 'edit_denied',
        'messageId': 14,
        'reason': 'forbidden',
      });
      expect((await msg('dm:bob', 14)).text, 'a');
      expect(notices, [MessageRepository.couldNotEditMessage]);
    });
  });

  group('encrypted edit', () {
    for (final conv in ['dm:bob', 'group:team']) {
      test(
        '$conv: envelope for every device, mine included, never plain',
        () async {
          useEncryption();
          await seed(conv, 20, 'old text', isEnc: true);
          expect(await repo.editText('20', 'new text'), isTrue);
          await settle();
          final line = socket.sent.single;
          expect(
            line,
            startsWith(
              conv == 'dm:bob'
                  ? '/edit dm bob 20 e2e1:'
                  : '/edit group team 20 e2e1:',
            ),
          );
          expect(line, isNot(contains('new text')));
          expect(line, isNot(startsWith('/c ')));
          final boxes = (envelopeOf(line)['keys'] as Map).keys.toSet();
          expect(boxes, {phone.id, other.id});
          final m = await msg(conv, 20);
          expect(m.text, 'new text');
          expect(m.isEditPending, isTrue);
        },
      );
    }

    test(
      'stale devices: lists refreshed, sealed again once, then drops',
      () async {
        useEncryption();
        await seed('dm:bob', 21, 'old', isEnc: true);
        await repo.editText('21', 'new');
        await settle();
        final first = socket.sent.single;
        final mid = E2eCrypto.midOf(first.split(' ').last);
        e2e.devices = [phone.asPublic, other, third];
        await emit({
          'type': 'error',
          'code': 'e2e_stale_devices',
          'mid': mid,
          'conv': 'dm:bob',
          'users': ['bob'],
        });
        await settle();
        expect(socket.sent, hasLength(2));
        expect(socket.sent.last, isNot(first));
        expect((envelopeOf(socket.sent.last)['keys'] as Map).keys.toSet(), {
          phone.id,
          other.id,
          third.id,
        });
        expect(e2e.invalidated, contains('bob'));
        // A second refusal is final: the old text returns, nothing goes plain.
        await emit({
          'type': 'error',
          'code': 'e2e_stale_devices',
          'mid': E2eCrypto.midOf(socket.sent.last.split(' ').last),
          'conv': 'dm:bob',
          'users': ['bob'],
        });
        await settle();
        expect(socket.sent, hasLength(2));
        expect((await msg('dm:bob', 21)).text, 'old');
        expect(await count('outbox'), 0);
        expect(socket.sent.where((l) => l.contains('new')), isEmpty);
      },
    );

    test('bad_envelope: devices read again, one more try', () async {
      useEncryption();
      await seed('group:team', 22, 'old', isEnc: true);
      await repo.editText('22', 'new');
      await settle();
      await emit({'type': 'error', 'code': 'bad_envelope'});
      await settle();
      expect(socket.sent, hasLength(2));
      expect(e2e.invalidatedGroups, ['team']);
    });

    test('a changed security key blocks it: old text, nothing sent', () async {
      useEncryption();
      e2e.pins = [E2ePinChange(user: 'bob', device: other)];
      await seed('dm:bob', 23, 'old', isEnc: true);
      final notices = <String>[];
      repo.notices.listen(notices.add);
      await repo.editText('23', 'new');
      await settle();
      expect(socket.sent, isEmpty);
      expect((await msg('dm:bob', 23)).text, 'old');
      expect(await count('outbox'), 0);
      expect(notices, hasLength(1));
    });

    test('expired and deleted answers', () async {
      useEncryption();
      await seed('dm:bob', 24, 'old', isEnc: true);
      final notices = <String>[];
      repo.notices.listen(notices.add);
      await repo.editText('24', 'new');
      await settle();
      await emit({'type': 'edit_denied', 'messageId': 24, 'reason': 'expired'});
      var m = await msg('dm:bob', 24);
      expect(m.text, 'old');
      expect(m.isEncrypted, isTrue);
      expect(notices, [MessageRepository.editLimitReached]);
      await repo.editText('24', 'again');
      await settle();
      await emit({'type': 'edit_denied', 'messageId': 24, 'reason': 'deleted'});
      m = await msg('dm:bob', 24);
      expect(m.isDeleted, isTrue);
    });

    test('a # line is never sent into an encrypted chat', () async {
      useEncryption();
      await seed('dm:bob', 25, 'old', isEnc: true);
      expect(await repo.editText('25', '#help'), isFalse);
      expect(socket.sent, isEmpty);
    });

    test('encryption not ready: dropped, never plain', () async {
      useEncryption(mode: 'optional');
      e2e.deviceKeys = phone;
      socket.mode = 'off';
      policy.onReconnected();
      await seed('dm:bob', 26, 'old', isEnc: true);
      await repo.editText('26', 'new');
      await settle();
      expect(socket.sent.where((l) => l.contains('new')), isEmpty);
      expect((await msg('dm:bob', 26)).text, 'old');
    });

    test('our own echo settles by mid and does not flicker', () async {
      useEncryption();
      await seed('dm:bob', 27, 'old', isEnc: true);
      await repo.editText('27', 'new');
      await settle();
      final envelope = socket.sent.single.split(' ').last;
      await emit({
        'type': 'dm_edited',
        'messageId': 27,
        'text': envelope,
        'editedTs': 9000,
        'userA': 'ann',
        'userB': 'bob',
      });
      var m = await msg('dm:bob', 27);
      expect(m.text, 'new');
      expect(m.decryptState, 'ok');
      expect(m.isEditPending, isFalse);
      expect(m.editedTs, 9000);
      // The same event again changes nothing (still readable, still new).
      await emit({
        'type': 'dm_edited',
        'messageId': 27,
        'text': 'e2e1:{"trimmed":true}',
        'editedTs': 9000,
        'userA': 'ann',
        'userB': 'bob',
      });
      m = await msg('dm:bob', 27);
      expect(m.text, 'new');
      expect(m.decryptState, 'ok');
    });
  });

  group('receive', () {
    for (final isGroup in [false, true]) {
      test(
        '${isGroup ? 'group' : 'dm'}: an encrypted edit opens with the marker',
        () async {
          final conv = isGroup ? 'group:team' : 'dm:bob';
          await seed(conv, 30, 'before', isMine: false, isEnc: true);
          e2e.reading = const E2eReading.ok('after');
          await emit({
            'type': isGroup ? 'group_edited' : 'dm_edited',
            'messageId': 30,
            'text': 'e2e1:{"v":1}',
            'editedTs': 7000,
            if (isGroup)
              'group': 'team'
            else ...{
              'userA': 'bob',
              'userB': 'ann',
            },
          });
          await settle();
          final m = await msg(conv, 30);
          expect(m.text, 'after');
          expect(m.editedTs, 7000);
        },
      );
    }

    test('one this phone cannot open shows as locked', () async {
      await seed('dm:bob', 31, 'before', isMine: false, isEnc: true);
      e2e.reading = const E2eReading.cannot('no_box');
      await emit({
        'type': 'dm_edited',
        'messageId': 31,
        'text': 'e2e1:{"v":1}',
        'editedTs': 7000,
        'userA': 'bob',
        'userB': 'ann',
      });
      await settle();
      final m = await msg('dm:bob', 31);
      expect(m.decryptState, 'cant_decrypt');
      expect(m.isEncryptedUnsupported, isTrue);
      expect(m.editedTs, 7000);
    });

    test('a plain edit from someone else shows with the marker', () async {
      await seed('dm:bob', 32, 'before', isMine: false);
      await emit({
        'type': 'dm_edited',
        'messageId': 32,
        'text': 'after',
        'editedTs': 6000,
        'userA': 'bob',
        'userB': 'ann',
      });
      final m = await msg('dm:bob', 32);
      expect(m.text, 'after');
      expect(m.editedTs, 6000);
    });
  });
}
