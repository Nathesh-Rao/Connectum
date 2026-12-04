import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/debug/seed_ui.dart';
import '../../core/routes/app_routes.dart';
import '../../core/routes/conversation_route.dart';
import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/tour/tour.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/db/db.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import '../../data/profile/presence.dart';
import '../../data/session_store.dart';
import '../home_shell/home_shell_controller.dart';
import '../home_shell/home_tab.dart';
import 'chats_tour.dart';
import 'enterprise_switcher_controller.dart';
import 'models/chat_filter.dart';
import 'models/message_hit.dart';
import 'models/new_chat_button_state.dart';
import 'new_chat_controller.dart';
import 'record_rename_controller.dart';

class ChatsController extends GetxController {
  ChatsController({
    required this.conversations,
    required this.messages,
    required this.presence,
    required this.feed,
    required this.store,
    required this.connectivity,
    required this.db,
    required this.shell,
    required this.switcher,
    required this.newChat,
    required this.avatars,
    this.tour,
    this.profiles,
    this.approvals,
    this.inbox,
    this.connections,
    this.onMembershipAdded,
  });

  /// My connections: each one with no chat yet gets a row (the web's
  /// `buildConversations`); null where not set up.
  final ConnectionsRepository? connections;

  /// A new membership of my own arrived: what I am offered changed.
  final Future<void> Function()? onMembershipAdded;

  final _liveSubs = <StreamSubscription<Object?>>[];

  static const _searchDelay = Duration(milliseconds: 250);

  final ConversationRepository conversations;
  final MessageRepository messages;
  final PresenceRepository presence;

  /// People's chosen presence; null where it is not set up.
  final PeopleProfiles? profiles;

  /// The requests waiting for me (a chat with their sender shows them) and
  /// the people cards (the job title under a row); null where not set up.
  final ApprovalRepository? approvals;
  final InboxRepository? inbox;
  final FeedRepository feed;
  final SessionStore store;
  final ConnectivityService connectivity;
  final AppDatabase db;
  final HomeShellController shell;
  final EnterpriseSwitcherController switcher;
  final NewChatController newChat;
  final PeopleAvatars avatars;

  /// The first-run tour; null where tours are not set up.
  final ChatsTour? tour;

  final searchField = TextEditingController();
  final searchFocus = FocusNode();

  final viewState = AppViewState.loading.obs;
  final visibleIds = <String>[].obs;
  final unreadChats = 0.obs;
  final filter = ChatFilterKind.all.obs;
  final hasThreads = false.obs;

  /// Bumps when people's cards were learned, so a row's job title redraws.
  final designationTick = 0.obs;
  final threadUnread = 0.obs;
  final query = ''.obs;
  final searchConversations = <Conversation>[].obs;
  final searchMessages = <MessageHit>[].obs;
  final hasSearched = false.obs;
  final minute = DateTime.now().obs;
  final isRefreshing = false.obs;
  final newChatButton = NewChatButtonState();

  /// The swipe rows of the list and of the search results.
  final swipe = AppSwipeController();

  final _rows = <String, Rx<Conversation>>{};
  final _all = <String, Conversation>{};
  Timer? _minuteTimer;
  Timer? _searchTimer;
  late final TourTrigger _tourTrigger = TourTrigger(
    canTry: _canTryTour,
    start: _startTour,
  );
  int _searchSeq = 0;

  bool get isOffline => connectivity.state.value == AppConnectivity.offline;
  bool get isSearching => query.value.trim().isNotEmpty;

  @override
  void onInit() {
    super.onInit();
    ever(filter, (_) {
      swipe.closeAll();
      showNewChat();
      _apply();
    });
    ever(viewState, (_) => showNewChat());
    ever(conversations.conversations, (_) => _apply());
    final people = inbox;
    if (people != null) {
      ever(people.cardRevision, (_) => designationTick.value++);
    }
    final waiting = approvals;
    if (waiting != null) {
      ever(waiting.all, (_) => _apply());
      fireAndLog('chats_controller', () => waiting.start(isKept: true));
    }
    final links = connections;
    if (links != null) {
      ever(links.list, (_) => _apply());
    }
    _listenForNotices();
    ever(conversations.isLoaded, (_) => _apply());
    ever(conversations.loadError, (_) => _apply());
    ever(conversations.isSynced, (_) => _apply());
    ever(conversations.hasSyncStalled, (_) => _apply());
    ever(connectivity.state, (_) => _apply());
    ever(viewState, (_) => _scheduleTour());
    ever(shell.tab, (tab) {
      swipe.closeAll();
      if (tab == HomeTab.chats) {
        _scheduleTour();
      } else {
        _tourTrigger.cancel();
        tour?.cancel();
      }
    });
    ever(store.current, (_) {
      swipe.closeAll();
      clearSearch();
      _rows.clear();
      _all.clear();
      visibleIds.clear();
      _apply();
    });
    ever(SeedUi.chatsState, (_) => _apply());
    SeedUi.releaseChatsDelay();
    _minuteTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => minute.value = DateTime.now(),
    );
    _apply();
  }

  Rx<Conversation> rowOf(String id) => _rows[id]!;

  /// Rows read for another organisation or person are never built into the
  /// list, whatever the repository still holds. A chat with a person whose
  /// form waits for my answer shows the web's line and badge, and such a
  /// person gets a row even with no chat yet (`waitingFormSenders`).
  List<Conversation> get _source {
    if (SeedUi.isActive) return SeedUi.conversations();
    if (conversations.listScope != '${store.orgId}/${store.userId}') {
      return const [];
    }
    return _withConnections(_withWaiting(conversations.conversations.toList()));
  }

  /// Everyone I am connected with and have no chat with yet, by name, after
  /// the chats. A person who talks in a shared thread only is left to it.
  List<Conversation> _withConnections(List<Conversation> rows) {
    final mine = connections?.list;
    if (mine == null || mine.isEmpty) return rows;
    final me = (store.userId ?? '').toLowerCase();
    final have = {
      for (final c in rows)
        if (c.kind == 'dm') _peerOf(c),
    };
    final extra = [
      for (final p in mine)
        if (!p.isThreadOnly && p.username != me && have.add(p.username)) p,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return [
      ...rows,
      for (final p in extra)
        Conversation(
          convId: 'dm:${p.username}',
          kind: 'dm',
          title: p.name,
          lastText: p.detail.isEmpty ? ConnectionTexts.tapToChat : p.detail,
          lastKind: Conversation.kConnection,
          avatar: p.avatar,
        ),
    ];
  }

  /// What the web says as it happens: a request that waits for me, a new
  /// membership, a group or thread I was added to.
  void _listenForNotices() {
    final waiting = approvals;
    if (waiting != null) {
      _liveSubs.add(
        waiting.changes.listen((change) {
          final r = change.request;
          if (!change.isCreated || !r.isPending) return;
          if (r.from.toLowerCase() == waiting.me) return;
          final who = r.subjectName.isNotEmpty ? r.subjectName : r.fromLabel;
          AppNotices.show(
            r.type == 'onboarding'
                ? ConnectionTexts.signUpWaiting(who)
                : ConnectionTexts.requestWaiting(r.fromLabel),
            icon: Icons.how_to_reg,
          );
        }, onError: streamOnError('chats_controller')),
      );
    }
    final links = connections;
    if (links != null) {
      _liveSubs.add(
        links.memberships.listen((_) {
          AppNotices.show(ConnectionTexts.connectionAdded);
          final refreshOffered = onMembershipAdded;
          if (refreshOffered != null) {
            fireAndLog('chats_controller', refreshOffered);
          }
        }, onError: streamOnError('chats_controller')),
      );
    }
    _liveSubs.add(
      conversations.liveNotices.listen(
        AppNotices.show,
        onError: streamOnError('chats_controller'),
      ),
    );
  }

  List<Conversation> _withWaiting(List<Conversation> rows) {
    final waiting = approvals;
    if (waiting == null) return rows;
    final senders = ApprovalChatCards.waitingSenders(waiting.all);
    if (senders.isEmpty) return rows;
    final have = <String>{};
    final out = [
      for (final c in rows)
        if (c.kind == 'dm' && senders[_peerOf(c)] != null)
          () {
            have.add(_peerOf(c));
            final w = senders[_peerOf(c)]!;
            return c.withWaitingApproval(text: w.preview, count: w.count);
          }()
        else
          c,
    ];
    for (final w in senders.values) {
      if (have.contains(w.username)) continue;
      out.add(
        Conversation(
          convId: 'dm:${w.username}',
          kind: 'dm',
          title: w.name,
          lastText: w.preview,
          lastKind: Conversation.kApprovalPreview,
          lastTs: waiting.all
              .where((a) => a.fromUser.toLowerCase() == w.username)
              .fold(0, (n, a) => a.createdTs > n ? a.createdTs : n),
          unread: w.count,
        ),
      );
    }
    return out;
  }

  static String _peerOf(Conversation c) =>
      ConversationRepository.targetOf(c.convId).toLowerCase();

  /// The job title of the person of a direct chat, once their card is known
  /// ("Direct message · Manager"). Reads an Rx value: call it in Obx.
  String designationOf(Conversation c) {
    final people = inbox;
    if (people == null || c.kind != 'dm') return '';
    designationTick.value;
    return people.cardOf(_peerOf(c))?.designation ?? '';
  }

  void _learnDesignations(List<Conversation> rows) {
    final people = inbox;
    if (people == null) return;
    final names = [
      for (final c in rows)
        if (c.kind == 'dm') _peerOf(c),
    ];
    if (names.isEmpty) return;
    fireAndLog('chats_controller', () => people.loadCards(names));
  }

  /// Called by the chips. The selection is the person's: only a tap changes
  /// it, never a reload, a reconnect or an empty list.
  void select(ChatFilterKind next) {
    filter.value = next;
    if (isSearching) _runSearch();
  }

  void _apply() {
    final source = ChatFilter.sorted(_source.where(ChatFilter.isListed));
    _all
      ..clear()
      ..addEntries(source.map((c) => MapEntry(c.convId, c)));
    _learnDesignations(source);
    // A muted conversation keeps its own count but is left out of the tab
    // dot.
    unreadChats.value = source.where((c) => c.unread > 0 && !c.isMuted).length;
    final every = _source;
    hasThreads.value = ChatFilter.hasThreads(every);
    threadUnread.value = ChatFilter.threadUnread(every);
    final shown = ChatFilter.apply(source, filter.value);
    final ids = <String>[];
    for (final c in shown) {
      ids.add(c.convId);
      final rx = _rows[c.convId];
      if (rx == null) {
        _rows[c.convId] = Rx<Conversation>(c);
      } else if (rx.value != c) {
        rx.value = c;
      }
    }
    _rows.removeWhere((id, _) => !_all.containsKey(id));
    if (!_sameIds(ids)) {
      swipe.closeAll();
      visibleIds.assignAll(ids);
    }
    final state = _stateFor(source.isEmpty);
    viewState.value = state == AppViewState.content && shown.isEmpty
        ? AppViewState.empty
        : state;
  }

  bool _sameIds(List<String> next) {
    if (next.length != visibleIds.length) return false;
    for (var i = 0; i < next.length; i++) {
      if (next[i] != visibleIds[i]) return false;
    }
    return true;
  }

  AppViewState _stateFor(bool isEmpty) {
    if (SeedUi.isActive) {
      switch (SeedUi.chatsState.value) {
        case 'loading':
          return AppViewState.loading;
        case 'empty':
          visibleIds.clear();
          return AppViewState.empty;
        case 'error':
          return AppViewState.error;
      }
      return AppViewState.content;
    }
    if (conversations.loadError.value != null) return AppViewState.error;
    if (!conversations.isLoaded.value) return AppViewState.loading;
    if (isEmpty) {
      // Empty only once we know: the server lists arrived, we are offline, or
      // the sync has taken too long (the skeleton never stays forever).
      return conversations.isSynced.value ||
              conversations.hasSyncStalled.value ||
              isOffline
          ? AppViewState.empty
          : AppViewState.loading;
    }
    return AppViewState.content;
  }

  // ---- first-run tour ----------------------------------------------------------

  /// The one place the chat list tour is triggered: once the list has settled
  /// (rows or the empty state); [TourTrigger] adds the beat and the retries.
  void _scheduleTour() {
    if (tour == null || isClosed) return;
    _tourTrigger.schedule();
  }

  bool _canTryTour() {
    if (tour == null || isClosed) return false;
    final state = viewState.value;
    final isSettled =
        state == AppViewState.content || state == AppViewState.empty;
    return isSettled &&
        shell.tab.value == HomeTab.chats &&
        !isSearching &&
        filter.value == ChatFilterKind.all;
  }

  Future<TourStart> _startTour() async {
    final tour = this.tour;
    if (tour == null || isClosed) return TourStart.failed;
    final isEmpty = viewState.value == AppViewState.empty;
    showNewChat();
    await WidgetsBinding.instance.endOfFrame;
    if (isClosed) return TourStart.failed;
    return tour.start(isEmpty: isEmpty, onRowShown: _nudgeFirstRow);
  }

  void _nudgeFirstRow() {
    final id = visibleIds.firstOrNull;
    if (!isClosed && id != null) swipe.nudge(id);
  }

  // ---- header ----------------------------------------------------------------

  String get enterpriseName {
    final org = store.orgId ?? (SeedUi.isActive ? SeedUi.currentOrgId : null);
    final memberships = store.identity.value?.enterprises ?? const [];
    for (final m in memberships) {
      if (m.enterprise == org) return m.name;
    }
    return org ?? 'Enterprise';
  }

  String get myName => store.myDisplayName;

  void openNotifications() {
    swipe.closeAll();
    Get.toNamed(AppRoutes.notifications);
  }

  void openProfile() {
    swipe.closeAll();
    Get.toNamed(AppRoutes.profile);
  }

  /// The signed-in person's display name, the same as the Profile screen's.
  String get profileName =>
      SeedUi.isActive ? SeedUi.profile().name : store.myDisplayName;

  /// The own picture's address, or null. Reads an Rx value: call it in Obx.
  String? get profilePicture => avatars.urlOf(
    SeedUi.isActive ? SeedUi.profile().username : store.myHandle,
  );

  void openWorkspace() {
    swipe.closeAll();
    Get.toNamed(AppRoutes.workspace);
  }

  static const needsConnection =
      'This needs a connection. Try again when you are online.';

  /// Pin, unpin, mute or unmute. Returns a plain-words problem, or null when
  /// it worked. These are kept on the server, so they need a connection.
  Future<String?> togglePin(Conversation c) => _change(
    () => conversations.setPinned(c.convId, isPinned: !c.isPinned),
    () => SeedUi.setFlags(c.convId, isPinned: !c.isPinned),
  );

  Future<String?> toggleMute(Conversation c) => _change(
    () => conversations.setMuted(c.convId, isMuted: !c.isMuted),
    () => SeedUi.setFlags(c.convId, isMuted: !c.isMuted),
  );

  Future<String?> _change(
    Future<void> Function() action,
    VoidCallback seed,
  ) async {
    if (SeedUi.isActive) {
      seed();
      return null;
    }
    if (isOffline) return needsConnection;
    try {
      await action();
      return null;
    } on SocketCallError catch (e) {
      if (e.isConnectionGap) return needsConnection;
      return e.message.isEmpty ? 'That did not work. Try again.' : e.message;
    }
  }

  /// The rename of one record conversation, for the rename sheet.
  RecordRenameController renameFor(Conversation c) => RecordRenameController(
    onRename: (name) => conversations.renameRecord(c, name),
    isOffline: () => isOffline,
  );

  void open(String convId) {
    swipe.closeAll();
    ConversationRoute.open(convId);
  }

  AppPresenceDot presenceFor(Conversation c) {
    final peer = c.peer;
    if (peer == null) return AppPresenceDot.none;
    final isKnown = presence.isKnown.value;
    if (SeedUi.isActive) {
      return SeedUi.online.contains(peer)
          ? AppPresenceDot.online
          : AppPresenceDot.none;
    }
    if (!isKnown) return AppPresenceDot.none;
    return switch (presence.dotFor(peer)) {
      PresenceDot.online => AppPresenceDot.online,
      PresenceDot.offline || PresenceDot.none => AppPresenceDot.none,
    };
  }

  /// What the person in a direct chat shows (their dot and ring colour); null
  /// unless they are online. Reads Rx values: call it inside an Obx.
  Presence? moodFor(Conversation c) {
    final peer = c.peer;
    if (peer == null || SeedUi.isActive) return null;
    if (presenceFor(c) != AppPresenceDot.online) return null;
    return profiles?.presenceOf(peer) ?? Presence.available;
  }

  // ---- new chat button -----------------------------------------------------------

  void showNewChat() => newChatButton.show();

  /// A drag that scrolls the list closes an open row; every scroll moves the
  /// new chat button.
  bool onListScroll(ScrollNotification n) {
    if (n is ScrollStartNotification &&
        n.dragDetails != null &&
        n.metrics.axis == Axis.vertical) {
      swipe.closeAll();
    }
    return newChatButton.onScroll(n);
  }

  // ---- refresh -----------------------------------------------------------------

  Future<void> refreshList() async {
    swipe.closeAll();
    if (isOffline) return;
    isRefreshing.value = true;
    try {
      await Future.wait([
        messages.syncNow(),
        presence.refresh(),
        feed.refresh(),
      ]);
    } finally {
      isRefreshing.value = false;
      showNewChat();
    }
  }

  Future<void> retry() async {
    if (SeedUi.isActive) {
      SeedUi.chatsState.value = 'content';
      return;
    }
    await conversations.reload();
  }

  // ---- search ------------------------------------------------------------------

  void onQueryChanged(String value) {
    swipe.closeAll();
    query.value = value;
    hasSearched.value = false;
    _searchTimer?.cancel();
    if (value.trim().isEmpty) {
      _searchSeq++;
      searchConversations.clear();
      searchMessages.clear();
      return;
    }
    _searchTimer = Timer(_searchDelay, _runSearch);
  }

  /// Back on the chat list: an open swipe row closes, then search mode ends.
  /// False when this tab is hidden or has nothing open.
  bool takeBack() {
    if (shell.tab.value != HomeTab.chats) return false;
    if (swipe.openId != null) {
      swipe.closeAll();
      return true;
    }
    if (!isSearching && !searchFocus.hasFocus) return false;
    searchFocus.unfocus();
    clearSearch();
    return true;
  }

  void clearSearch() {
    searchField.clear();
    onQueryChanged('');
    showNewChat();
  }

  /// Local only, so it works offline: conversation titles and last texts, and
  /// the cached text of messages (not encrypted, not deleted, not archived).
  Future<void> _runSearch() async {
    final q = query.value.trim();
    if (q.isEmpty) return;
    final seq = ++_searchSeq;
    if (SeedUi.isActive) {
      final lower = q.toLowerCase();
      searchConversations.assignAll(
        _all.values.where(
          (c) =>
              ChatFilter.matches(filter.value, c) &&
              ChatFilter.matchesQuery(lower, c),
        ),
      );
      searchMessages.clear();
      hasSearched.value = true;
      return;
    }
    final org = store.orgId;
    final user = store.userId;
    if (org == null || user == null) return;
    final like =
        '%${q.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
    final convRows = await db.query(
      'SELECT conv_id, title, last_text FROM conversations WHERE org_id = ? AND user_id = ? AND is_archived = 0 '
      "AND (title LIKE ? ESCAPE '\\' OR last_text LIKE ? ESCAPE '\\')",
      [org, user, like, like],
    );
    final messageRows = await db.query(
      'SELECT m.conv_id, m.text, m.ts, c.title FROM messages m '
      'JOIN conversations c ON c.org_id = m.org_id AND c.user_id = m.user_id AND c.conv_id = m.conv_id '
      "WHERE m.org_id = ? AND m.user_id = ? AND m.kind = 'chat' AND m.is_deleted = 0 "
      "AND m.is_encrypted_unsupported = 0 AND c.is_archived = 0 AND m.text LIKE ? ESCAPE '\\' "
      'ORDER BY m.ts DESC LIMIT 400',
      [org, user, like],
    );
    if (seq != _searchSeq) return;
    // The text of a file message holds its tags and keys: only its words and
    // file names are searched.
    final lower = q.toLowerCase();
    bool hasWords(Object? text) => AttachmentMessage.searchText(
      idText(text),
    ).toLowerCase().contains(lower);
    final shownRows = [
      for (final r in messageRows)
        if (hasWords(r['text'])) r,
    ].take(40);
    searchConversations.assignAll([
      for (final r in convRows)
        if (idText(r['title']).toLowerCase().contains(lower) ||
            hasWords(r['last_text']))
          if (_all[idText(r['conv_id'])] case final c?)
            if (ChatFilter.matches(filter.value, c)) c,
    ]);
    searchMessages.assignAll([
      for (final r in shownRows)
        MessageHit(
          convId: idText(r['conv_id']),
          title: idText(r['title']),
          snippet:
              AttachmentMessage.previewOf(idText(r['text'])) ??
              _snippet(idText(r['text']), q),
          ts: intOf(r['ts']),
        ),
    ]);
    hasSearched.value = true;
  }

  static String _snippet(String text, String q) {
    final flat = text.replaceAll(RegExp(r'\s+'), ' ');
    final at = flat.toLowerCase().indexOf(q.toLowerCase());
    final start = at > 24 ? at - 24 : 0;
    final end = start + 90 > flat.length ? flat.length : start + 90;
    return '${start > 0 ? '…' : ''}${flat.substring(start, end)}${end < flat.length ? '…' : ''}';
  }

  @override
  void onClose() {
    _minuteTimer?.cancel();
    _searchTimer?.cancel();
    _tourTrigger.dispose();
    tour?.cancel();
    searchField.dispose();
    searchFocus.dispose();
    for (final s in _liveSubs) {
      s.cancel();
    }
    super.onClose();
  }
}
