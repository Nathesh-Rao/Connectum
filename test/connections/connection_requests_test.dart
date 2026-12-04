import 'dart:convert';
import 'dart:io';

import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/db/app_database.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import 'package:connectum/features/chats/models/chat_filter.dart';
import 'package:connectum/features/chats/models/chat_preview.dart';
import 'package:connectum/features/inbox/inbox.dart';
import 'package:connectum/features/notifications/notifications.dart';
import 'package:connectum/features/workspace/models/api_message.dart';
import 'package:connectum/features/workspace/models/requests_notice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fake_socket.dart';

final _fixtures =
    jsonDecode(File('test/fixtures/connections/events.json').readAsStringSync())
        as Map<String, dynamic>;

Map<String, dynamic> _raw(String name) =>
    _fixtures[name] as Map<String, dynamic>;

Approval _request(String name) => Approval.tryParse(_raw(name), viewer: 'ana')!;

List<Approval> _all() => [
  for (final n in [
    'incoming',
    'outgoing',
    'accepted',
    'declined',
    'ignored',
    'membership',
    'groupInvite',
    'handover',
    'form',
  ])
    _request(n),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('connections', () {
    late FakeSocket socket;
    late ConnectionsRepository repo;

    setUp(() {
      socket = FakeSocket()..goOnline();
      socket.answers['assoc.list'] = _raw('assocList');
      final gate = ReadGate();
      repo = ConnectionsRepository(
        socket,
        FakeStore(user: 'ana'),
        gate,
        PeopleRepository(socket, gate),
        debounce: Duration.zero,
      );
    });

    test('assoc.list rows parse; bad rows are skipped', () {
      final list = Connection.parseList(_raw('assocList'));
      expect([for (final c in list) c.username], ['priya', 'pat']);
      expect(list.first.detail, 'Manager');
      expect(list.last.isThreadOnly, isTrue);
      expect(Connection.parseList({'associates': 'x'}), isEmpty);
    });

    test('associations_changed and membership_added read the list', () async {
      var memberships = 0;
      repo.memberships.listen((_) => memberships++);
      repo.onEvent({'type': 'sd_event', 'event': 'associations_changed'});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(repo.isConnected('Priya'), isTrue);
      repo.onEvent({'type': 'sd_event', 'event': 'membership_added'});
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(memberships, 1);
      expect(socket.count('assoc.list'), 2);
      repo.onEvent({'type': 'sd_event', 'event': 'other'});
    });

    test('disconnect removes at once and puts back on a refusal', () async {
      await repo.refresh();
      socket.answers['assoc.remove'] = const SocketCallError(
        'not_allowed',
        'Host links are changed by a host or administrator.',
      );
      final words = await repo.disconnect('priya');
      expect(words, 'Host links are changed by a host or administrator.');
      expect(repo.isConnected('priya'), isTrue);
      socket.answers['assoc.remove'] = <String, dynamic>{'removed': true};
      expect(await repo.disconnect('priya'), isNull);
      expect(repo.isConnected('priya'), isFalse);
      expect(socket.calls.last.args, {'user': 'priya'});
    });

    test('invite shows as sent, rolls back, and keeps a duplicate', () async {
      expect(await repo.invite('Meg'), isNull);
      expect(socket.calls.last.args, {'to': 'meg'});
      expect(repo.invited, contains('meg'));
      socket.answers['assoc.invite'] = const SocketCallError(
        'forbidden',
        'No.',
      );
      expect(await repo.invite('rhea'), 'No.');
      expect(repo.invited, isNot(contains('rhea')));
      socket.answers['assoc.invite'] = const SocketCallError('duplicate');
      expect(await repo.invite('rhea'), isNull);
      expect(repo.invited, contains('rhea'));
    });
  });

  group('request cards', () {
    List<int> ids(List<Approval> l) => [for (final a in l) a.id];

    test('My Work Space: waiting except forms, then my outcomes', () {
      final cards = ApprovalChatCards.forWorkspace(_all(), me: 'ana');
      expect(ids(cards), [12, 13, 14, 7, 9, 10]);
    });

    test('a direct chat: that person only', () {
      expect(ids(ApprovalChatCards.forPeer(_all(), me: 'ana', peer: 'rhea')), [
        15,
        7,
        10,
      ]);
      // A request I sent waits on them: no card until it is answered.
      expect(ids(ApprovalChatCards.forPeer(_all(), me: 'ana', peer: 'meg')), [
        9,
      ]);
    });

    test('titles and rows in every state', () {
      final incoming = _request('incoming');
      expect(ApprovalThreadText.title(incoming, 'ana'), 'Connection request');
      expect(ApprovalThreadText.rows(incoming, 'ana'), [
        ('From', 'Rhea Rao'),
        ('Request', 'Rhea Rao wants to connect with you.'),
      ]);
      expect(
        ApprovalThreadText.title(_request('accepted'), 'ana'),
        'Your connection request was approved',
      );
      expect(
        ApprovalThreadText.title(_request('declined'), 'ana'),
        "You declined Ana Iyer's connection request",
      );
      expect(
        ApprovalThreadText.request(_request('membership')),
        'Sam Roy asks to be connected as a member of Acme.',
      );
      expect(
        ApprovalThreadText.request(_request('groupInvite')),
        'Sam Roy invites you to join the group ops. You are added only if you accept.',
      );
      expect(
        ApprovalThreadText.request(_request('handover')),
        'Sam Roy would like to introduce you to Doc Rao.',
      );
    });

    test('the banner counts what waits for me', () {
      expect(RequestsNotice.of(const []), isNull);
      final entry = RequestsNotice.of([_request('membership')])!;
      expect(entry.title, '1 User Waiting for Entry Approval');
      expect(entry.action, 'Review & Allow Entry');
      final mixed = RequestsNotice.of(_all())!;
      expect(mixed.title, '5 requests waiting for your decision');
      expect(mixed.action, 'Review');
    });
  });

  group('chat list preview', () {
    Conversation c(
      String text, {
      String kind = 'dm',
      String from = '',
      bool isMine = false,
      String lastKind = 'chat',
    }) => Conversation(
      convId: '$kind:x',
      kind: kind,
      title: 'X',
      lastText: text,
      lastFrom: from,
      lastIsMine: isMine,
      lastKind: lastKind,
    );

    String file(String kind, String name) =>
        'look [ATTACHMENT:{"kind":"$kind","name":"$name","size":"1 KB","url":"/uploads/a","type":"x"}]';

    test('per type', () {
      expect(ChatPreview.of(c('hello')).text, 'hello');
      expect(ChatPreview.of(c('hello', isMine: true)).text, 'You: hello');
      expect(
        ChatPreview.of(c('hello', kind: 'group', from: 'rhea')).text,
        'rhea: hello',
      );
      expect(ChatPreview.of(c(file('image', 'a.png'))).text, 'Photo');
      expect(ChatPreview.of(c(file('video', 'a.mp4'))).text, 'Video');
      expect(ChatPreview.of(c(file('file', 'plan.pdf'))).text, 'plan.pdf');
      expect(
        ChatPreview.of(c('${file('file', 'a')}${file('file', 'b')}')).text,
        '2 attachments',
      );
      expect(
        ChatPreview.of(c(file('audio', 'Voice note (0:05).m4a'))).mark,
        PreviewMark.voice,
      );
      final forwarded = ChatPreview.of(
        c('↪ [Forwarded by Meg • from Sam]: hi', kind: 'group', from: 'meg'),
      );
      expect(forwarded.text, 'Meg: hi');
      expect(forwarded.mark, PreviewMark.forwarded);
      expect(ChatPreview.of(c('')).text, 'No messages yet');
      expect(
        ChatPreview.of(
          c('Tap to chat in workspace', lastKind: Conversation.kConnection),
        ).text,
        'Tap to chat in workspace',
      );
    });

    test('order: pinned, newest, then as given', () {
      Conversation at(String id, int ts, {bool isPinned = false}) =>
          Conversation(
            convId: 'dm:$id',
            kind: 'dm',
            title: id,
            lastTs: ts,
            isPinned: isPinned,
          );
      final rows = [
        for (var i = 0; i < 40; i++) at('c$i', 0),
        at('old', 1),
        at('new', 2),
        at('pin', 0, isPinned: true),
      ];
      expect(
        [for (final r in ChatFilter.sorted(rows)) r.title],
        ['pin', 'new', 'old', for (var i = 0; i < 40; i++) 'c$i'],
      );
    });
  });

  group('API messages and links', () {
    test('API cards keep the newest 30, oldest first, with their tag', () {
      final items = [
        for (var i = 0; i < 35; i++) FeedItem(id: '$i', category: 'api', ts: i),
        const FeedItem(id: 'other', category: 'messages', ts: 99),
      ];
      final cards = ApiMessage.cards(items);
      expect(cards.length, 30);
      expect(cards.first.id, '5');
      expect(
        ApiMessage.tag(
          const FeedItem(id: '1', outcome: 'success', httpStatus: 200),
        ),
        'Succeeded · HTTP 200',
      );
      expect(
        ApiMessage.tag(const FeedItem(id: '1', isResolved: true)),
        'Resolved',
      );
      expect(
        ApiMessage.answer(FeedItem(id: '1', data: 'x' * 4100)),
        endsWith(ConnectionTexts.moreCharacters(100)),
      );
    });

    test('a link preview parses; empty strings are no preview', () {
      final p = LinkPreview.tryParse(_raw('linkPreview'))!;
      expect(p.host, 'example.com');
      expect(LinkPreview.fromColumn(p.toColumn())!.title, 'Example');
      expect(
        LinkPreview.tryParse({'previewUrl': '', 'previewTitle': ''}),
        isNull,
      );
      expect(LinkPreview.fromColumn('{broken'), isNull);
      expect(const LinkPreview(url: 'javascript:alert(1)').canOpen, isFalse);
    });

    test(
      'the link preview column has been in messages since version 1',
      () async {
        sqfliteFfiInit();
        final raw = await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(singleInstance: false),
        );
        await AppDatabase.migrate(raw, 0, 1);
        final columns = [
          for (final r in await raw.rawQuery('PRAGMA table_info(messages)'))
            r['name'],
        ];
        expect(columns, contains('preview_json'));
        await raw.close();
      },
    );
  });
}
