import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '../../core/debug/seed_messages.dart';
import '../../core/routes/conversation_route.dart';
import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/tour/tour.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import 'package:connectum/features/commands/commands.dart';
import 'package:connectum/features/conversation/conversation.dart';
import 'package:connectum/features/forms/forms.dart';
import 'package:connectum/features/home_shell/home_shell.dart';
import 'package:connectum/features/tickets/tickets.dart';
import 'workspace_tour.dart';
import '../../core/debug/seed_ui.dart';
import '../../core/routes/app_routes.dart';
import '../../core/selection/message_selection.dart';
import '../../core/selection/selection_rules.dart';
import '../../data/commands/command_line.dart';
import '../../data/commands/command_reply.dart';

import '../../data/session_store.dart';
import 'models/api_message.dart';
import 'models/requests_notice.dart';
import 'package:connectum/features/notifications/notifications.dart';
import 'models/workspace_note.dart';
import 'models/workspace_row.dart';
import '../../data/voice/voice_player_service.dart';

/// My Work Space: the submissions I made as sent-style cards, newest at the
/// bottom. It reads the cache; opening it refreshes the list when online.
class WorkspaceController extends GetxController {
  WorkspaceController({
    required this.submissions,
    required this.store,
    required this.connectivity,
    required this.formOptions,
    required this.shell,
    required this.commands,
    required this.messages,
    required this.marks,
    this.conversations,
    required this.workspace,
    required this.tickets,
    required this.newTicketDetail,
    this.smartView,
    this.e2e,
    this.tour,
    this.commandsTour,
    this.emojiRecents,
    this.voicePlayer,
    this.approvals,
    this.feed,
  });

  /// The requests drawn as cards here; null where they are not set up.
  final ChatApprovals? approvals;

  /// The messages other systems sent through the API; null where not set up.
  final FeedRepository? feed;

  /// How long the requests banner stays, as on the web.
  static const bannerShown = Duration(seconds: 8);

  final requestsNotice = Rxn<RequestsNotice>();
  Timer? _bannerTimer;
  int _bannerCount = 0;
  final _cardWorkers = <Worker>[];

  /// Plays a voice note that is among my notes; null where it is not set up.
  final VoicePlayerService? voicePlayer;

  final SubmissionRepository submissions;
  final SessionStore store;
  final ConnectivityService connectivity;
  final FormOptionsRepository formOptions;
  final HomeShellController? shell;
  final CommandRepository commands;
  final MessageRepository messages;
  final MarksRepository marks;

  /// My chats, to forward a note into; null where they are not set up.
  final ConversationRepository? conversations;
  final WorkspaceRepository workspace;
  final TicketRepository tickets;
  final SmartViewRepository? smartView;

  /// What the emoji panel remembers; null keeps it in memory only.
  final EmojiRecentsRepository? emojiRecents;

  ComposerEmoji? _emoji;

  /// The emoji button, panel and suggestions of this composer.
  ComposerEmoji get emoji => _emoji ??= ComposerEmoji(
    text: text,
    focus: focus,
    onEdited: onChanged,
    recents: emojiRecents,
  );

  /// Where recovery is read from; null where it is not set up.
  final E2eRepository? e2e;

  /// The first-run tours of this screen; null where tours are not set up.
  final WorkspaceTour? tour;
  final CommandsTour? commandsTour;
  late final TourTrigger _tourTrigger = TourTrigger(
    canTry: _canTryTour,
    start: _startTour,
  );
  final _tourWorkers = <Worker>[];
  final TicketDetailController Function(int id) newTicketDetail;

  /// The latest own records shown as cards (the web's `MWS_CARDS`); older
  /// ones are in My submissions.
  static const ownCards = 100;

  static const placeholder = 'Note, #command or @name';
  static const tooLongText =
      'A note can have at most ${SelfConversation.maxLength} characters.';

  final text = TextEditingController();
  final focus = FocusNode();
  final length = 0.obs;

  /// The gentle line under the field for text that is sent nowhere.
  final nudge = RxnString();
  late final prompt = CommandPrompt(commands);
  late final runner = CommandRunner(
    commands,
    prompt,
    submissions: submissions,
    smartView: smartView,
    shell: shell,
  );
  final _notes = <WorkspaceNote>[];
  final _noteWorkers = <Worker>[];
  int _noteSeq = 0;
  bool _wasFailing = false;
  bool _isRunning = false;

  /// The forms button's sheet. A form filled in here has no conversation.
  late final picker = FormsPickerController(
    options: formOptions,
    connectivity: connectivity,
    shell: shell,
  );

  final notice = RxnString();
  final highlighted = <String>{}.obs;
  final _signatures = <String, String>{};
  Timer? _noticeTimer;

  /// Newest first, for a list that is reversed.
  final rows = <WorkspaceRow>[].obs;
  final viewState = AppViewState.loading.obs;

  Worker? _submissionsWorker;
  Worker? _definitionsWorker;
  Worker? _loadedWorker;
  Worker? _legacyWorker;
  Worker? _receivedWorker;
  Worker? _workspaceStateWorker;
  Worker? _connectivityWorker;
  Worker? _selfWorker;
  StreamSubscription<String>? _noticesSub;
  StreamSubscription<String>? _marksNoticesSub;

  /// My notes kept on the server, read from SQLite (shown with no network).
  final selfNotes = <Message>[].obs;
  final _details = <int, TicketDetailController>{};

  String get me => store.userId ?? SeedMessages.me;

  void openTasks() => Get.toNamed(AppRoutes.tasks);

  /// The existing encryption setup (devices and recovery).
  void openEncryptionSetup() => Get.toNamed(AppRoutes.security);

  bool get hasRecoveryStep =>
      (e2e?.isRecoveryOn.value ?? false) && E2eRepository.canUseRecoveryHere;

  /// Notes written before this phone was set up that it cannot open yet.
  bool get hasLockedNotes =>
      rows.any((r) => r.message?.unreadableCode == 'not_for_this_device');

  /// The Inbox with its Approvals pane open.
  void openApprovals() => shell?.openInbox(approvals: true);

  /// The workspace's greeting, word for word as the web app builds it.
  String get welcome {
    final name = store.myDisplayName;
    final who = name.isNotEmpty ? name : 'User';
    return 'Welcome $who. This is your personal workspace for direct tasks, enterprise updates, and automation commands. You can type hash commands in the composer below to trigger actions, or use the sliders on the left and right to navigate conversations and priority notifications.';
  }

  @override
  void onInit() {
    super.onInit();
    if (tour != null) {
      _tourWorkers.add(ever(viewState, (_) => _tourTrigger.schedule()));
      _tourWorkers.add(ever(selection.ids, (_) => _tourTrigger.schedule()));
    }
    final cmdTour = commandsTour;
    if (cmdTour != null) {
      _tourWorkers.add(ever(prompt.query, (_) => cmdTour.onListChanged()));
      _tourWorkers.add(ever(prompt.command, (_) => cmdTour.onListChanged()));
    }
    _submissionsWorker = ever(submissions.submissions, (_) => _apply());
    final requests = approvals;
    if (requests != null) {
      _cardWorkers.add(
        ever(requests.approvals.all, (_) {
          _apply();
          _showBanner();
        }),
      );
      requests.start();
      _showBanner();
    }
    final items = feed;
    if (items != null) {
      _cardWorkers.add(ever(items.items, (_) => _apply()));
    }
    _definitionsWorker = ever(submissions.definitions, (_) => _apply());
    _loadedWorker = ever(submissions.isLoaded, (_) => _apply());
    _legacyWorker = ever(submissions.legacy, (_) => _apply());
    _receivedWorker = ever(workspace.received, (_) => _apply());
    _workspaceStateWorker = everAll([
      workspace.isLoaded,
      workspace.hasError,
      workspace.reads,
      workspace.isSyncing,
    ], (_) => _apply());
    _connectivityWorker = ever(connectivity.state, (_) => _apply());
    _noticesSub = messages.notices.listen(
      _say,
      onError: streamOnError('workspace_controller'),
    );
    _marksNoticesSub = marks.notices.listen(
      _say,
      onError: streamOnError('workspace_controller'),
    );
    _apply();
    fireAndLog('workspace_controller', _openNotes);
    if (connectivity.state.value == AppConnectivity.online) {
      workspace.request(now: true);
    }
  }

  /// Reads the stored notes first; the network fills them in the background.
  Future<void> _openNotes() async {
    if (SeedUi.isActive) return;
    try {
      final list = await messages.openSelf();
      selfNotes.assignAll(list);
      _selfWorker = ever(list, (items) {
        selfNotes.assignAll(items);
        _apply();
      });
      _apply();
      await marks.open();
      ConversationRoute.jumpListeners[SelfConversation.id] = _runJump;
      fireAndLog('workspace_controller', _runJump);
    } catch (e, st) {
      AppLog.e('workspace_controller', e, st, 'open notes');
    }
  }

  /// The note a reply points to, when it is loaded.
  Message? originalOf(Message m) => m.replyTo == null
      ? null
      : selfNotes.where((n) => n.msgId == m.replyTo).firstOrNull;

  /// The read failed and there is nothing to show: an error with Retry, never
  /// an empty list. Offline is not an error: the cache is shown.
  void retry() {
    viewState.value = AppViewState.loading;
    workspace.request(now: true);
  }

  void _apply() {
    final all = submissions.submissions
        .where((s) => s.byUser.toLowerCase() == me.toLowerCase())
        .toList();
    all.sort((a, b) => b.ts.compareTo(a.ts));
    final mine = all.take(ownCards).toList();
    final ownIds = {for (final s in mine) s.submissionId};
    final got = [
      for (final t in workspace.received)
        if (!ownIds.contains('${t.id}')) t,
    ];
    final now = DateTime.now();
    final entries = <({int ts, WorkspaceRow row})>[
      for (final s in mine)
        (
          ts: s.ts,
          row: WorkspaceRow.card(
            FormCardData.fromSubmission(
              s,
              definition: submissions.definitions[s.tstruct],
            ),
          ),
        ),
      // What an older version left unsent is always shown.
      for (final l in submissions.legacy)
        (
          ts: l.createdTs,
          row: WorkspaceRow.card(
            l.card(me, definition: submissions.definitions[l.name]),
          ),
        ),
      for (final t in got)
        (
          ts: t.editedTs > 0 ? t.editedTs : t.ts,
          row: WorkspaceRow.received(FormCardData.fromTicket(t)),
        ),
      for (final a in approvals?.cards ?? const <Approval>[])
        (ts: ApprovalChatCards.stampOf(a), row: WorkspaceRow.approval(a)),
      for (final n in ApiMessage.cards(feed?.items ?? const <FeedItem>[]))
        (ts: n.ts, row: WorkspaceRow.api(n)),
      for (final n in _notes) (ts: n.ts, row: WorkspaceRow.note(n)),
      for (final m in selfNotes)
        if (!m.isDeleted) (ts: m.ts, row: WorkspaceRow.message(m)),
    ];
    // Same time keeps the order the rows were added (a pending note after the
    // one before it).
    final order = {for (var i = 0; i < entries.length; i++) entries[i].row: i};
    entries.sort((a, b) {
      final byTime = a.ts.compareTo(b.ts);
      return byTime != 0 ? byTime : order[a.row]!.compareTo(order[b.row]!);
    });
    final asc = <WorkspaceRow>[];
    int? prevTs;
    for (final e in entries) {
      if (prevTs == null || !ChatTime.isSameDay(prevTs, e.ts)) {
        asc.add(WorkspaceRow.day(ChatTime.day(e.ts, now)));
      }
      asc.add(e.row);
      prevTs = e.ts;
    }
    rows.assignAll(asc.reversed);
    selection.prune({
      for (final r in asc)
        if (r.message != null) r.message!.msgId,
    });
    for (final s in mine) {
      final sig = '${s.valuesJson.hashCode}|${s.editedTs}|${s.status}';
      final before = _signatures[s.submissionId];
      _signatures[s.submissionId] = sig;
      if (before != null && before != sig) {
        highlighted.add(s.submissionId);
        Timer(AppDurations.slow * 3, () => highlighted.remove(s.submissionId));
      }
    }
    final isOnline = connectivity.state.value == AppConnectivity.online;
    final hasCards = entries.any(
      (e) => e.row.card != null || e.row.approval != null || e.row.api != null,
    );
    if (!submissions.isLoaded.value) {
      viewState.value = AppViewState.loading;
    } else if (!hasCards &&
        isOnline &&
        !workspace.isLoaded.value &&
        workspace.isSyncing.value) {
      viewState.value = AppViewState.loading;
    } else if (!hasCards && isOnline && workspace.hasError.value) {
      viewState.value = AppViewState.error;
    } else {
      viewState.value = AppViewState.content;
    }
    final isFailing = workspace.hasError.value && hasCards && isOnline;
    if (isFailing && !_wasFailing) {
      _say("Couldn't refresh your workspace. Showing what was saved.");
    }
    _wasFailing = isFailing;
  }

  // ---- requests and API messages ---------------------------------------------

  /// Shows the banner for a few seconds when the number waiting changes.
  void _showBanner() {
    final all = approvals?.approvals.all;
    if (all == null) return;
    final count = all.where(ApprovalChatCards.isWaiting).length;
    if (count == _bannerCount) return;
    _bannerCount = count;
    _bannerTimer?.cancel();
    requestsNotice.value = RequestsNotice.of(all);
    if (count == 0) return;
    _bannerTimer = Timer(bannerShown, () => requestsNotice.value = null);
  }

  void reviewRequests() {
    requestsNotice.value = null;
    openApprovals();
  }

  /// Mark resolved and Dismiss: the feed changes at once and goes back when
  /// the server refuses.
  void resolveApiMessage(String id) => _feedAction((f) => f.resolve(id));

  void dismissApiMessage(String id) => _feedAction((f) => f.dismiss(id));

  void _feedAction(Future<void> Function(FeedRepository) run) {
    final items = feed;
    if (items == null) return;
    fireAndLog('workspace_controller', () async {
      try {
        await run(items);
      } on SocketCallError catch (e) {
        AppLog.w('workspace_controller', 'feed action code=${e.code}');
        _say(MarksRepository.couldNot);
      }
    });
  }

  // ---- composing -----------------------------------------------------------

  void onChanged(String value) {
    length.value = value.characters.length;
    nudge.value = null;
    final caret = text.selection;
    prompt.onTextChanged(value, caret: caret.isValid ? caret.baseOffset : null);
    commandsTour?.onTyped();
  }

  /// Puts `#name ` into the field; nothing runs until send.
  void pickCommand(HashCommand command) => _setText('#${command.name} ');

  void pickCommandItem(CommandSuggestion item) => _setText(prompt.insert(item));

  void renameCommand(String name) =>
      _setText(CommandPrompt.rename(text.text, name));

  void _setText(String value) {
    text.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    onChanged(value);
    focus.requestFocus();
  }

  void _say(String message) {
    notice.value = message;
    _noticeTimer?.cancel();
    _noticeTimer = Timer(const Duration(seconds: 4), () => notice.value = null);
  }

  /// `#` lines run as commands (not stored), `@name text` is a direct
  /// message; any other text is a note of mine, kept on the server.
  Future<void> send() async {
    if (_isRunning || runner.isRunning.value) return;
    final body = text.text.trim();
    if (body.isEmpty) return;
    nudge.value = null;
    final edited = editing.value;
    if (edited != null) {
      await _saveEdit(edited, body);
      return;
    }
    final at = RegExp(r'^@(\S+)\s+([\s\S]+)$').firstMatch(body);
    final isCommand =
        CommandRepository.isHashLine(body) || CommandLine.isEscape(body);
    if (!isCommand && at == null) {
      if (body.startsWith('@') && !body.contains(RegExp(r'\s'))) {
        nudge.value = 'Add a message after $body.';
        return;
      }
      await _sendNote(body);
      return;
    }
    if (isCommand) {
      if (await runner.run(body) && text.text.trim() == body) {
        text.clear();
        length.value = 0;
        prompt.close();
      }
      return;
    }
    _isRunning = true;
    try {
      final result = await commands.sendDirect(
        at!.group(1)!,
        at.group(2)!.trim(),
      );
      switch (result.kind) {
        case HashKind.info:
          _addNote(
            WorkspaceNote(
              id: 'n${_noteSeq++}',
              text: result.text,
              ts: DateTime.now().millisecondsSinceEpoch,
            ),
          );
        case HashKind.directQueued:
          final note = WorkspaceNote(
            id: 'n${_noteSeq++}',
            text: 'Sent to @${result.user}',
            ts: DateTime.now().millisecondsSinceEpoch,
            convId: result.convId,
            user: result.user,
          );
          _addNote(note);
          fireAndLog('workspace_controller', () => _watch(note, result.cid));
        case HashKind.done:
          break;
        default:
          _say(result.text);
      }
      if (result.isFinished) {
        text.clear();
        length.value = 0;
        prompt.close();
      }
    } finally {
      _isRunning = false;
    }
  }

  /// The text becomes a note: it shows at once as pending and goes out
  /// through the outbox (offline too). It stays in the field when refused.
  Future<void> _sendNote(String body) async {
    if (body.length > SelfConversation.maxLength) {
      nudge.value = tooLongText;
      return;
    }
    _isRunning = true;
    try {
      final quoted = replying.value;
      final result = await messages.sendText(
        SelfConversation.id,
        body,
        replyTo: quoted?.msgId,
      );
      switch (result) {
        case SendResult.queued:
          replying.value = null;
          text.clear();
          length.value = 0;
          prompt.close();
        case SendResult.tooLong:
          nudge.value = tooLongText;
        case SendResult.blocked:
          nudge.value = messages.lastBlock;
        case SendResult.invalid:
          if (quoted != null) {
            replying.value = null;
            nudge.value = 'That note is no longer there.';
          }
        case SendResult.noSession:
          break;
      }
    } finally {
      _isRunning = false;
    }
  }

  // ---- selection -----------------------------------------------------------

  /// The notes picked with a long press, then taps. Notes take no reaction.
  final selection = MessageSelection();

  /// The selected notes, oldest first.
  List<Message> get selectedNotes => [
    for (final r in rows)
      if (r.message != null && selection.isSelected(r.message!.msgId))
        r.message!,
  ]..sort((a, b) => a.ts.compareTo(b.ts));

  bool isUnsent(Message m) => m.isLocalTemp || m.status == MessageStatus.failed;

  /// What one note allows from the selection bar. A note that was not sent
  /// only keeps retry (when it failed) and remove.
  SelectionTarget targetOf(Message m) {
    final isSent = !isUnsent(m);
    return SelectionTarget(
      id: m.msgId,
      canReply: isSent && canReplyNote(m),
      canStar: isSent && canMarkNote(m),
      canPin: isSent && canMarkNote(m),
      canEdit: isSent && canEditNote(m),
      canCopy: isSent && canCopyNote(m),
      canDelete: isSent ? canDeleteNote(m) : true,
      canRetry: m.status == MessageStatus.failed,
    );
  }

  /// Saves every selected note, or takes them all off the saved list when
  /// each one is saved already.
  Future<void> toggleSaveMany(List<Message> list) async {
    final isAllSaved = list.every(isSaved);
    for (final m in list) {
      if (isSaved(m) == isAllSaved) await toggleSave(m);
    }
  }

  Future<void> copyMany(List<Message> list) => Clipboard.setData(
    ClipboardData(
      text: list.map((m) => AttachmentMessage.copyText(m.text)).join('\n'),
    ),
  );

  Future<void> deleteMany(List<Message> list) async {
    for (final m in list) {
      await deleteNote(m);
    }
  }

  // ---- edit, reply, delete a note ------------------------------------------

  /// The note being edited (the composer shows its text and an "Editing note"
  /// bar), or null.
  final editing = Rxn<Message>();

  /// The note a new note quotes (the composer shows it above the field).
  final replying = Rxn<Message>();

  bool canEditNote(Message m) => messages.canEditNote(m);

  bool canReplyNote(Message m) => messages.canReplyToNote(m);

  /// A sent note can be deleted at any age; one that never reached the server
  /// keeps its retry and remove actions instead.
  bool canDeleteNote(Message m) =>
      m.isMine && !m.isLocalTemp && m.status != MessageStatus.failed;

  bool canCopyNote(Message m) =>
      !m.isEncryptedUnsupported &&
      AttachmentMessage.copyText(m.text).trim().isNotEmpty;

  // ---- save and pin a note -------------------------------------------------

  /// The thread's scroll, so a pinned or saved note can be shown.
  final scroll = ScrollController();

  /// The note that flashes after it was shown from the pinned bar or the
  /// saved list.
  final flashId = RxnString();

  final _noteKeys = <String, GlobalKey>{};
  Timer? _flashTimer;

  static const olderNoteText =
      'That note is older than what is loaded. Scroll up to find it.';

  GlobalKey keyForNote(String id) => _noteKeys.putIfAbsent(id, GlobalKey.new);

  /// A sent note (it has a server id) can be saved or pinned.
  bool canMarkNote(Message m) =>
      m.isMine &&
      !m.isLocalTemp &&
      numericId(m.msgId) != null &&
      m.status != MessageStatus.failed &&
      !m.isDeleted &&
      m.kind == 'chat';

  bool isSaved(Message m) => marks.isSaved(m.msgId);

  bool isPinned(Message m) => marks.isPinned(m.msgId);

  Future<void> toggleSave(Message m) =>
      safeCall<void>('workspace_controller', () => marks.toggleSave(m.msgId));

  Future<void> togglePin(Message m) =>
      safeCall<void>('workspace_controller', () => marks.togglePin(m.msgId));

  Future<void> unpinNote(String id) =>
      safeCall<void>('workspace_controller', () => marks.unpin(id));

  final _pinCycle = PinCycle();

  /// Bumped when a tap moves the bar to the next pin.
  final pinTurn = 0.obs;

  /// The pinned notes, newest pin first. A note on the phone gives its own
  /// preview; one that is not loaded gives the server's. A note deleted here
  /// is left out. Reads observable state: call it in an Obx.
  List<PinnedEntry> get pinnedEntries {
    final notes = {for (final n in selfNotes) n.msgId: n};
    return [
      for (final p in marks.pinned)
        if (!(notes[p.msgId]?.isDeleted ?? false))
          PinnedEntry(
            msgId: p.msgId,
            preview: switch (notes[p.msgId]) {
              final note? => MessagePreview.ofMessage(note),
              null => MessagePreview.ofMark(p),
            },
            pinnedBy: AppTexts.you,
            senderName: AppTexts.you,
            ts: notes[p.msgId]?.ts ?? p.msgTs,
          ),
    ];
  }

  int pinIndex(List<PinnedEntry> pins) {
    pinTurn.value;
    return _pinCycle.indexIn([for (final p in pins) p.msgId]);
  }

  /// A tap on the bar: shows its pin and moves the bar to the next one.
  Future<void> tapPinnedBar(List<PinnedEntry> pins) async {
    final id = _pinCycle.advance([for (final p in pins) p.msgId]);
    if (id == null) return;
    pinTurn.value++;
    await openNote(id);
  }

  // ---- the menu of a note --------------------------------------------------

  /// What the menu of a note depends on. A note has no link and no reactions.
  MessageFacts factsOf(Message m) {
    final t = targetOf(m);
    return MessageFacts(
      chat: SelfConversation.id,
      isMine: true,
      isSettled: canMarkNote(m),
      isFailed: m.status == MessageStatus.failed,
      isDeleted: m.isDeleted,
      isUnreadable: m.isEncryptedUnsupported,
      hasCopyText: canCopyNote(m),
      canReply: t.canReply,
      canForward: conversations != null && Forward.canForward(m),
      canEdit: t.canEdit,
      canDelete: t.canDelete,
    );
  }

  Future<void> copyNote(Message m) async {
    try {
      await Clipboard.setData(
        ClipboardData(text: AttachmentMessage.copyText(m.text)),
      );
      AppNotices.success(AppTexts.copied);
    } catch (e, st) {
      AppLog.e('workspace_controller', e, st, 'clipboard');
      _say(AppTexts.couldNotCopy);
    }
  }

  Future<void> toggleSaveNote(Message m) async {
    final was = isSaved(m);
    await toggleSave(m);
    AppNotices.success(was ? AppTexts.unsavedToast : AppTexts.savedToast);
  }

  Future<void> togglePinNote(Message m) async {
    final was = isPinned(m);
    await togglePin(m);
    AppNotices.success(was ? AppTexts.unpinnedToast : AppTexts.pinnedSelfToast);
  }

  /// Where a note may be forwarded.
  List<Conversation> forwardTargets(Message m) => [
    for (final c in conversations?.conversations ?? const <Conversation>[])
      if (Forward.canGoTo(m, c)) c,
  ];

  Future<void> forwardNote(Message m, List<Conversation> chosen) =>
      ForwardDelivery.run(
        m,
        chosen,
        forwarder: store.myDisplayName.isNotEmpty ? store.myDisplayName : me,
        author: me,
        send: (to, line, files) =>
            ForwardDelivery.through(messages, to, line, files),
      );

  /// A saved message of mine asked to be shown here.
  Future<void> _runJump() async {
    final id = ConversationRoute.takeJump(SelfConversation.id);
    if (id == null || isClosed) return;
    await WidgetsBinding.instance.endOfFrame;
    await openNote(id);
  }

  /// Scrolls to the note and flashes it. A note older than what is loaded
  /// says so.
  Future<void> openNote(String id) async {
    final target = rows.firstWhereOrNull((r) => r.message?.msgId == id);
    if (target == null) {
      _say(olderNoteText);
      return;
    }
    final key = keyForNote(id);
    if (key.currentContext == null &&
        scroll.hasClients &&
        scroll.position.pixels > 0) {
      scroll.jumpTo(0);
      await WidgetsBinding.instance.endOfFrame;
    }
    for (var tries = 0; tries < 60; tries++) {
      final ctx = key.currentContext;
      if (ctx != null && ctx.mounted) {
        await Scrollable.ensureVisible(
          ctx,
          alignment: 0.4,
          duration: AppDurations.base,
          curve: AppCurves.out,
        );
        flashId.value = id;
        _flashTimer?.cancel();
        _flashTimer = Timer(AppDurations.slow * 3, () => flashId.value = null);
        return;
      }
      if (!scroll.hasClients) return;
      final p = scroll.position;
      if (p.pixels >= p.maxScrollExtent) return;
      scroll.jumpTo(
        math.min(p.maxScrollExtent, p.pixels + p.viewportDimension * 0.8),
      );
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  void startEdit(Message m) {
    if (!canEditNote(m)) return;
    replying.value = null;
    editing.value = m;
    _setText(m.text);
  }

  void cancelEdit() {
    if (editing.value == null) return;
    editing.value = null;
    text.clear();
    onChanged('');
  }

  void startReply(Message m) {
    if (!canReplyNote(m)) return;
    cancelEdit();
    replying.value = m;
    focus.requestFocus();
  }

  void cancelReply() => replying.value = null;

  /// Removes the note at once; it is sent to the server by the outbox.
  Future<void> deleteNote(Message m) async {
    if (editing.value?.msgId == m.msgId) cancelEdit();
    if (replying.value?.msgId == m.msgId) cancelReply();
    await safeCall<void>('workspace_controller', () async {
      await messages.deleteMessage(m);
    });
  }

  Future<void> _saveEdit(Message note, String body) async {
    if (body.length > SelfConversation.maxLength) {
      nudge.value = tooLongText;
      return;
    }
    _isRunning = true;
    try {
      final isDone = await messages.editText(note.msgId, body);
      if (isDone) {
        editing.value = null;
        text.clear();
        length.value = 0;
        prompt.close();
      } else if (messages.lastBlock.isNotEmpty) {
        nudge.value = messages.lastBlock;
        messages.lastBlock = '';
      }
    } finally {
      _isRunning = false;
    }
  }

  /// Tap on a note that was not sent.
  void retryNote(Message note) {
    fireAndLog('workspace_controller', () => messages.retry(note.msgId));
  }

  void _addNote(WorkspaceNote note) {
    _notes.add(note);
    _apply();
  }

  /// Turns the "Sent to" row into the reason when the message fails.
  Future<void> _watch(WorkspaceNote note, String cid) async {
    final convId = note.convId!;
    final list = SeedUi.isActive
        ? SeedMessages.of(convId)
        : await messages.open(convId);
    void sync() {
      final m = list.where((m) => m.cid == cid).firstOrNull;
      if (m == null) return;
      final isFailed = m.status == MessageStatus.failed;
      note.isProblem.value = isFailed;
      final secure = m.secureFailure;
      note.text.value = !isFailed
          ? 'Sent to @${note.user}'
          : secure != null
          ? "Couldn't send to @${note.user}: $secure"
          : CommandRepository.failureText(m.failReason, note.user);
    }

    sync();
    _noteWorkers.add(ever(list, (_) => sync()));
  }

  void openChat(WorkspaceNote note) {
    final id = note.convId;
    if (id != null) Get.toNamed(AppRoutes.conversationOf(id));
  }

  /// A record or ticket opens the record screen, mine or received; a plain
  /// submission opens its detail.
  void open(FormCardData d, {bool isReceived = false}) {
    final route = CardDestination.of(d);
    if (route != null) Get.toNamed(route);
  }

  /// The record menu of a card opened: `record.actions`, read once (cached
  /// 60 s), never while cards are drawn. Null for a card that is no record.
  int? recordIdOf(FormCardData d) => RecordCardRule.of(d).id;

  void openRecordMenu(FormCardData d) {
    final id = recordIdOf(d);
    if (id != null)
      fireAndLog('workspace_controller', () => tickets.ensureMenu(id));
  }

  TicketDetailController? detailOf(FormCardData d) {
    final id = recordIdOf(d);
    if (id == null) return null;
    return _details.putIfAbsent(id, () {
      final c = newTicketDetail(id);
      c.onInit();
      return c;
    });
  }

  /// The form behind a card, when its definition is stored.
  FormDefinition? formOf(FormCardData d) =>
      submissions.definitions[d.structure];

  bool canEdit(FormCardData d) =>
      d.canEdit(me, form: formOf(d)) || d.canFix(me);

  /// The rows of a card's menu: the record's actions and the card's own
  /// Edit, History and Delete (nothing of a chat message: there is none).
  List<CardMenuItem> cardMenuOf(FormCardData d, RecordState? state) {
    final isSettled = !d.isPending;
    return CardMenu.build(
      record: state,
      canEdit: isSettled && canEdit(d),
      isFix: d.canFix(me),
      canOpenHistory:
          isSettled &&
          recordIdOf(d) != null &&
          d.by.toLowerCase() == me.toLowerCase(),
      canDelete: isSettled && d.canDelete(me, form: formOf(d)),
    );
  }

  void openHistory(FormCardData d) {
    final id = recordIdOf(d);
    if (id != null) Get.toNamed(AppRoutes.ticketOf(id));
  }

  /// Asks, then deletes the submission on the server (online only).
  Future<void> deleteCard(
    FormCardData d,
    Future<bool> Function() confirm,
  ) async {
    if (!d.canDelete(me, form: formOf(d)) || !await confirm()) return;
    final problem = await submissions.deleteSubmission(d.id);
    _say(problem ?? 'Submission deleted');
  }

  /// The leftover of an older version behind a card, if it is one.
  LegacyForm? legacyOf(FormCardData d) =>
      submissions.legacy.where((l) => l.cardId == d.id).firstOrNull;

  AppFormCardState stateOf(FormCardData d) =>
      legacyOf(d) == null ? AppFormCardState.sent : AppFormCardState.failed;

  /// A leftover card has only its two actions; any other opens.
  void tap(FormCardData d, {bool isReceived = false}) {
    if (isReceived) return open(d, isReceived: true);
    if (legacyOf(d) == null) open(d);
  }

  /// A leftover submission opened in the form with its stored answers.
  Future<void> review(FormCardData d) async {
    final item = legacyOf(d);
    if (item == null) return;
    final ready = await submissions.resolveLegacy(item);
    if (ready == null) {
      _say('That record can\'t be opened right now. Try again online.');
      return;
    }
    await Get.toNamed(AppRoutes.form, arguments: FormLaunch.review(ready));
  }

  Future<void> discard(FormCardData d) async {
    final item = legacyOf(d);
    if (item != null) await submissions.discardLegacy(item);
  }

  Future<void> edit(FormCardData d) async {
    final saved = submissions.submissionById(d.id);
    if (saved == null) return;
    await Get.toNamed(
      AppRoutes.form,
      arguments: FormLaunch.forSubmission(
        d,
        saved,
        me: me,
        scope: submissions.definitions[d.structure]?.scope ?? '',
      ),
    );
  }

  // ---- first-run tour -----------------------------------------------------

  bool _canTryTour() =>
      tour != null &&
      !isClosed &&
      viewState.value == AppViewState.content &&
      !selection.isActive;

  Future<TourStart> _startTour() async {
    final tour = this.tour;
    if (tour == null || isClosed) return TourStart.failed;
    await WidgetsBinding.instance.endOfFrame;
    if (isClosed) return TourStart.failed;
    final notes = [
      for (final r in rows)
        if (r.message != null) r.message!,
    ];
    final hold = WorkspaceTour.holdNote(notes);
    return tour.start(
      hasNote: hold != null,
      holdId: hold?.msgId,
      target: hold == null ? null : targetOf(hold),
      select: selection.onLongPress,
      clear: selection.clear,
    );
  }

  bool get isTourActive => tour?.service.isActive.value ?? false;

  /// Back while a tour shows ends the tour and stays on the screen.
  void cancelTour() => tour?.service.cancel();

  @override
  void onClose() {
    _tourTrigger.dispose();
    for (final w in _tourWorkers) {
      w.dispose();
    }
    tour?.cancel();
    voicePlayer?.leave(SelfConversation.id);
    commandsTour?.dispose();
    _emoji?.dispose();
    prompt.dispose();
    _submissionsWorker?.dispose();
    _definitionsWorker?.dispose();
    _loadedWorker?.dispose();
    _legacyWorker?.dispose();
    _receivedWorker?.dispose();
    _workspaceStateWorker?.dispose();
    _connectivityWorker?.dispose();
    _selfWorker?.dispose();
    _bannerTimer?.cancel();
    for (final w in _cardWorkers) {
      w.dispose();
    }
    _noticesSub?.cancel();
    _marksNoticesSub?.cancel();
    ConversationRoute.jumpListeners.remove(SelfConversation.id);
    _flashTimer?.cancel();
    selection.clear();
    scroll.dispose();
    for (final c in _details.values) {
      c.onClose();
    }
    _noticeTimer?.cancel();
    for (final w in _noteWorkers) {
      w.dispose();
    }
    text.dispose();
    focus.dispose();
    picker.onClose();
    super.onClose();
  }
}
