import 'package:get/get.dart';

import 'package:connectum/data/db/db.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/features/chats/chats_controller.dart';
import 'package:connectum/features/chats/chats_tour.dart';
import 'package:connectum/features/chats/enterprise_switcher_controller.dart';
import 'package:connectum/features/chats/new_chat_controller.dart';
import 'package:connectum/features/home_shell/home_tab.dart';
import 'studio_clock.dart';
import 'studio_fakes.dart';
import 'studio_feed.dart';
import 'studio_inbox.dart';

/// The conversation list of the samples. Pin and mute are only noted in
/// [calls] and applied in memory.
class StudioChatRepo extends StudioConversations {
  StudioChatRepo(List<Conversation> rows) {
    conversations.assignAll(rows);
  }

  final calls = <String>[];

  final _isLoaded = true.obs;

  @override
  RxBool get isLoaded => _isLoaded;

  final _isSynced = true.obs;

  @override
  RxBool get isSynced => _isSynced;

  final _hasSyncStalled = false.obs;

  @override
  RxBool get hasSyncStalled => _hasSyncStalled;

  final _loadError = RxnString();

  @override
  RxnString get loadError => _loadError;

  @override
  String? get listScope => 'northwind/maya';

  @override
  Future<void> setPinned(String convId, {required bool isPinned}) async {
    calls.add('pin $convId $isPinned');
    _change(convId, (c) => c.withFlags(isPinned: isPinned));
  }

  @override
  Future<void> setMuted(String convId, {required bool isMuted}) async {
    calls.add('mute $convId $isMuted');
    _change(convId, (c) => c.withFlags(isMuted: isMuted));
  }

  void _change(String convId, Conversation Function(Conversation c) to) =>
      conversations.assignAll([
        for (final c in conversations) c.convId == convId ? to(c) : c,
      ]);
}

class _Messages implements MessageRepository {
  @override
  Future<void> syncNow() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Presence implements PresenceRepository {
  @override
  final isKnown = false.obs;

  @override
  Future<void> refresh() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Feed extends StudioFeed {
  _Feed(super.socket, super.store, super.items);

  @override
  Future<void> refresh() async {}
}

class _Avatars implements PeopleAvatars {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Db implements AppDatabase {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Switcher implements EnterpriseSwitcherController {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _NewChat implements NewChatController {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// The real chat list controller on rows held in memory.
class StudioChatsRig {
  StudioChatsRig._(this.controller, this.repo, this.shell);

  factory StudioChatsRig.create({
    List<Conversation>? rows,
    ChatsTour Function(StudioShell shell)? tour,
  }) {
    final store = StudioStore();
    final connectivity = StudioConnectivity();
    final socket = StudioSocket(store, connectivity);
    final repo = StudioChatRepo(rows ?? sample());
    final shell = StudioShell()..tab.value = HomeTab.chats;
    final controller = ChatsController(
      conversations: repo,
      messages: _Messages(),
      presence: _Presence(),
      feed: _Feed(socket, store, const []),
      store: store,
      connectivity: connectivity,
      db: _Db(),
      shell: shell,
      switcher: _Switcher(),
      newChat: _NewChat(),
      avatars: _Avatars(),
      tour: tour?.call(shell),
    );
    return StudioChatsRig._(controller, repo, shell);
  }

  final ChatsController controller;
  final StudioChatRepo repo;
  final StudioShell shell;

  static List<Conversation> sample() => [
    Conversation(
      convId: 'dm:daniel',
      kind: 'dm',
      title: 'Daniel Okafor',
      lastText: 'The revised quote is attached, have a look.',
      lastTs: StudioClock.at(9, 32),
      unread: 2,
      isPinned: true,
    ),
    Conversation(
      convId: 'group:rec-purchase-1042',
      kind: 'group',
      title: 'Purchase #1042: monitors',
      lastText: 'Approved, ordering today.',
      lastFrom: 'hana',
      lastTs: StudioClock.at(9, 5),
      canRename: true,
    ),
    Conversation(
      convId: 'group:field-ops',
      kind: 'group',
      title: 'Field Operations',
      lastText: 'Van two is back at the depot.',
      lastFrom: 'elena',
      lastTs: StudioClock.at(8, 47),
      unread: 5,
      isMuted: true,
    ),
    Conversation(
      convId: 'dm:hana',
      kind: 'dm',
      title: 'Hana Sato',
      lastText: 'See you at the review.',
      lastTs: StudioClock.at(17, 20, daysAgo: 1),
      lastIsMine: true,
    ),
    Conversation(
      convId: 'dm:elena',
      kind: 'dm',
      title: 'Elena Marin',
      lastText: 'Thanks, that works.',
      lastTs: StudioClock.at(11, 2, daysAgo: 1),
    ),
  ];
}
