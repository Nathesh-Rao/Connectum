import 'dart:async';

import 'package:connectum/data/db/app_database.dart';
import 'package:connectum/data/marks/mark_commands.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/marks_repository.dart';
import 'package:connectum/data/socket/read_gate.dart';
import 'package:connectum/data/socket/socket_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fake_socket.dart';

class _Socket extends FakeSocket {
  @override
  bool isCurrent(Map<String, dynamic> event) => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late AppDatabase db;
  late _Socket socket;
  late MarksRepository repo;
  late List<String> notices;
  var clock = DateTime(2026, 12, 4);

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
    socket = _Socket()..goOnline();
    notices = [];
    repo = MarksRepository(
      db,
      FakeStore(user: 'ann'),
      socket,
      ReadGate(now: () => clock, delay: (d) async => clock = clock.add(d)),
      timer: (d, cb) => Timer(Duration.zero, cb),
      opener: (envelope, conv) async =>
          envelope.endsWith('ok') ? 'opened' : null,
    )..onInit();
    repo.notices.listen(notices.add);
  });

  tearDown(() => databaseFactoryFfi.deleteDatabase(inMemoryDatabasePath));

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 60));

  Map<String, dynamic> pins(List<Map<String, dynamic>> l) => {
    'pins': l,
    'max': 10,
  };
  Map<String, dynamic> item(int id, String text, {String from = 'bo'}) => {
    'id': id,
    'by': 'bo',
    'ts': 5,
    'message': {'id': id, 'from': from, 'text': text, 'ts': 1, 'kind': 'chat'},
  };

  test(
    'a pin in a direct chat and one in a group go to their own chat',
    () async {
      await repo.togglePin('7', conv: 'dm:bo');
      await repo.togglePin('8', conv: 'group:ops');
      await settle();
      expect(
        socket.calls.where((c) => c.action == MarkCmd.pin).map((c) => c.args),
        [
          {'conv': 'dm:bo', 'id': 7},
          {'conv': 'group:ops', 'id': 8},
        ],
      );
      expect(repo.pinsOf('dm:bo').map((m) => m.msgId), ['7']);
      expect(repo.pinsOf('group:ops').map((m) => m.msgId), ['8']);
      expect(repo.pinsOf('self'), isEmpty);
    },
  );

  test(
    'the general room and team chats take no pin; the room takes a save',
    () async {
      await repo.togglePin('7', conv: 'global');
      await repo.togglePin('7', conv: 'host:x');
      await repo.toggleSave('7', conv: 'global');
      await settle();
      expect(socket.calls.map((c) => c.action), [MarkCmd.save]);
      expect(socket.calls.single.args, {'conv': 'global', 'id': 7});
    },
  );

  test('pins_changed from the other person reads that chat\'s pins', () async {
    socket.answers[MarkCmd.pins] = pins([item(3, 'hello')]);
    await repo.onEvent({
      'type': 'sd_event',
      'event': 'pins_changed',
      'data': {'conv': 'dm:bo', 'id': 3, 'pinned': true, 'by': 'bo'},
    });
    await settle();
    final p = repo.pinsOf('dm:bo').single;
    expect(
      (p.msgId, p.sender, p.preview, p.pinnedBy),
      ('3', 'bo', 'hello', 'bo'),
    );
  });

  test(
    'a pin of a message the phone does not hold keeps what the server said',
    () async {
      socket.answers[MarkCmd.pins] = pins([
        item(1, 'e2e1:abc ok'),
        item(2, 'e2e1:abc'),
      ]);
      await repo.refreshPins('dm:bo');
      final byId = {for (final m in repo.pinsOf('dm:bo')) m.msgId: m};
      expect(byId['1']!.preview, 'opened');
      expect(byId['2']!.preview, isEmpty);
      expect(byId['2']!.isSealed, isTrue);
    },
  );

  test('the limit puts the pin back and says the server\'s words', () async {
    socket.answers[MarkCmd.pin] = const SocketCallError(
      'limit',
      'Unpin one first.',
    );
    await repo.togglePin('9', conv: 'dm:bo');
    await settle();
    expect(repo.isPinned('9'), isFalse);
    expect(notices, ['Unpin one first.']);
  });

  test('a delete event for everyone drops the marks, in any chat', () async {
    await repo.togglePin('7', conv: 'group:ops');
    await repo.toggleSave('7', conv: 'group:ops');
    await settle();
    await repo.onEvent({'type': 'group_deleted', 'messageId': 7});
    expect(repo.marks, isEmpty);
    expect(repo.pinsOf('group:ops'), isEmpty);
  });

  test(
    'saved_changed from another device marks a message of any chat',
    () async {
      await repo.onEvent({
        'type': 'sd_event',
        'event': 'saved_changed',
        'data': {'id': 12, 'saved': true},
      });
      expect(repo.isSaved('12'), isTrue);
      await repo.onEvent({
        'type': 'sd_event',
        'event': 'saved_changed',
        'data': {'id': 12, 'saved': false},
      });
      expect(repo.isSaved('12'), isFalse);
    },
  );

  test(
    'the saved list pages in from the server and survives offline',
    () async {
      socket.answers[MarkCmd.saved] = {
        'items': [
          {
            'id': 5,
            'conv': 'dm:bo',
            'from': 'bo',
            'text': 'one',
            'ts': 9,
            'kind': 'chat',
            'savedTs': 20,
          },
          {
            'id': 4,
            'conv': 'group:ops',
            'from': 'cy',
            'text': 'two',
            'ts': 8,
            'kind': 'chat',
            'savedTs': 10,
          },
        ],
        'total': 2,
      };
      final page = await repo.refreshSavedPage(0);
      expect((page!.total, page.count), (2, 2));
      socket.goOffline();
      final list = await repo.savedList();
      expect(list.map((e) => e.msgId), ['5', '4']);
      expect(list.first.convId, 'dm:bo');
      expect(list.first.mark.preview, 'one');
      expect(await repo.refreshSavedPage(0), isNull);
    },
  );

  test(
    'offline: shown at once, sent after reconnect, rolled back on refusal',
    () async {
      socket.goOffline();
      await repo.toggleSave('3', conv: 'dm:bo');
      expect(repo.isSaved('3'), isTrue);
      expect(socket.calls, isEmpty);
      socket.goOnline();
      socket.answers[MarkCmd.save] = const SocketCallError('invalid', 'x');
      await repo.flush();
      await settle();
      expect(repo.isSaved('3'), isFalse);
      expect(notices, [MarksRepository.couldNot]);
    },
  );
}
