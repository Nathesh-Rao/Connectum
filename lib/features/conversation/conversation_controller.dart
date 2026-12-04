import '../../core/selection/message_selection.dart';
import '../../core/selection/selection_rules.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:get/get.dart';
import 'package:mime/mime.dart' show extensionFromMime;

import '../../data/device_save/device_save_service.dart';
import '../../data/device_save/save_name.dart';

import '../../core/debug/seed_messages.dart';
import '../../core/config/app_config.dart';
import '../../data/marks/mark_commands.dart';
import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/network/ws_actions.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/tour/tour.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import 'package:connectum/features/ai_chat/ai_chat.dart';
import 'package:connectum/features/commands/commands.dart';
import 'package:connectum/features/forms/forms.dart';
import 'package:connectum/features/home_shell/home_shell.dart';
import 'package:connectum/features/person_profile/person_profile.dart';
import 'package:connectum/features/tickets/tickets.dart';
import 'chat_approvals.dart';
import 'models/connect_notice.dart';
import 'emoji/composer_emoji.dart';
import 'conversation_tour.dart';
import '../../core/debug/seed_ui.dart';
import '../../core/routes/app_routes.dart';
import '../../core/routes/conversation_route.dart';
import '../../core/routes/home_reload.dart';
import '../../data/commands/command_line.dart';
import '../../data/commands/command_reply.dart';
import '../../core/debug/records_log.dart';

import '../../data/attachment_cache.dart';
import '../../data/e2e/e2e_models.dart';
import '../../data/e2e/e2e_texts.dart';
import '../../data/profile/presence.dart';
import '../../data/session_store.dart';
import '../../data/ai/ai_repository.dart';
import '../../data/ai/ai_setup_cache.dart';
import '../../data/ai/care_summary_text.dart';
import 'models/chat_item.dart';
import 'models/command_prompt.dart';
import 'models/file_download.dart';
import 'models/forward.dart';
import 'models/forward_delivery.dart';
import 'models/mention_picker.dart';
import '../../data/voice/voice_player_service.dart';
import '../../data/voice/voice_recorder_gateway.dart';
import 'voice/voice_recorder.dart';

/// One conversation. A controller exists per conversation id (the binding puts
/// it under that id as its tag), so one route's disposal can never delete
/// another conversation's controller. It owns its text controller, focus node,
/// scroll controller and timers and disposes them with the route.
class ConversationController extends GetxController
    with WidgetsBindingObserver {
  ConversationController({
    required this.conversationId,
    required this.messages,
    required this.conversations,
    required this.presence,
    this.profiles,
    required this.typing,
    required this.submissions,
    required this.smartView,
    required this.formOptions,
    required this.connectivity,
    required this.shell,
    required this.socket,
    required this.store,
    required this.e2e,
    required this.commands,
    required this.attachments,
    required this.attachmentCache,
    required this.tickets,
    required this.newTicketDetail,
    required this.aiRepository,
    required this.aiSetup,
    this.avatars,
    this.approvals,
    this.connections,
    this.tour,
    this.commandsTour,
    this.emojiRecents,
    this.saver,
    this.voicePlayer,
    this.recorderGateway,
    this.marks,
  });

  /// Saved and pinned messages; null where they are not set up.
  final MarksRepository? marks;

  static const maxLength = 2000;
  static const _nearBottom = 120.0;
  static const _typingEvery = Duration(seconds: 3);
  static const _readDelay = Duration(milliseconds: 400);
  static const _flashFor = Duration(milliseconds: 1600);

  /// How many older pages a jump to a pinned or linked message reads at most.
  static const _maxJumpPages = 20;

  final String conversationId;

  /// People's pictures for mentions; null in tests.
  final PeopleAvatars? avatars;

  /// "Save to device"; null where it is not set up (it is then not offered).
  final DeviceSaveService? saver;

  /// The app's one voice player; null where voice messages are not set up (an
  /// audio file is then an ordinary file card).
  final VoicePlayerService? voicePlayer;

  /// The microphone; null where recording is not set up.
  final VoiceRecorderGateway? recorderGateway;

  /// The recording side of this composer.
  late final VoiceRecorder? voice = switch (recorderGateway) {
    final gateway? => VoiceRecorder(
      gateway: gateway,
      conversationId: conversationId,
      player: voicePlayer,
      send: sendVoice,
      say: (message) {
        if (!isClosed) _say(message);
      },
    ),
    null => null,
  };

  /// The microphone stands in for Send: nothing to send, and files may go
  /// here. Reads Rx values: call it inside an `Obx`.
  bool get offersVoice {
    final recorder = voice;
    if (recorder == null) return false;
    if (recorder.isBusy) return true;
    return length.value == 0 &&
        editing.value == null &&
        tray.isEmpty &&
        attachBlock == null;
  }

  /// The approval cards of a direct chat; null where they are not set up.
  final ChatApprovals? approvals;

  /// My connections, for the "Ask to connect" line of a refused direct
  /// message; null where it is not set up.
  final ConnectionsRepository? connections;

  Worker? _approvalWorker;
  Worker? _linkWorker;
  Worker? _threadWorker;
  StreamSubscription<String>? _marksNoticesSub;
  final _loggedKinds = <String>{};

  /// The first-run tours of this chat; null where tours are not set up.
  final ConversationTour? tour;
  final CommandsTour? commandsTour;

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
  late final TourTrigger _tourTrigger = TourTrigger(
    canTry: _canTryTour,
    start: _startTour,
  );
  final _tourWorkers = <Worker>[];

  /// A person's picture address, or null. Reads an Rx value: call it in Obx.
  String? pictureOf(String username) => avatars?.urlOf(username);
  final MessageRepository messages;
  final ConversationRepository conversations;
  final PresenceRepository presence;

  /// People's chosen presence; null where it is not set up.
  final PeopleProfiles? profiles;
  final TypingRepository typing;
  final SubmissionRepository submissions;
  final SmartViewRepository smartView;
  final FormOptionsRepository formOptions;
  final ConnectivityService connectivity;
  final HomeShellController? shell;
  final SocketService socket;
  final TicketRepository tickets;
  final AiRepository aiRepository;
  final AiSetupCache aiSetup;

  /// Builds the controller of one ticket, for the status sheet opened from a
  /// card.
  final TicketDetailController Function(int id) newTicketDetail;
  final SessionStore store;
  final E2eRepository e2e;
  final CommandRepository commands;
  final AttachmentRepository attachments;
  final AttachmentCache attachmentCache;

  /// The in-chat AI sheet.
  late final ai = AiSummaryController(
    ai: aiRepository,
    setup: aiSetup,
    chatId: conversationId,
    title: () => title,
    isEncrypted: () => isLocked.value || isBlocked.value,
    isOnline: () => connectivity.hasNetwork.value,
    post: (text) => messages.sendText(conversationId, text),
    isAdmin: () => commands.isAdmin.value,
    carePerson: CareSummaryText.personOf(conversationId),
  );

  /// The "#" commands list of the composer.
  late final prompt = CommandPrompt(commands);

  late final runner = CommandRunner(
    commands,
    prompt,
    activeConvId: conversationId,
    applyDraft: _applyDraft,
    submissions: submissions,
    smartView: smartView,
    shell: shell,
    chatConvId: kind == 'dm' || kind == 'group' ? conversationId : null,
    chatTitle: () => title,
  );

  /// The forms button's sheet. A form is posted into this conversation only
  /// where the server takes one (a direct message or a group).
  late final picker = FormsPickerController(
    options: formOptions,
    connectivity: connectivity,
    shell: shell,
    convId: kind == 'dm' || kind == 'group' ? conversationId : null,
    isEncrypted: () => isLocked.value,
  );

  final highlighted = <String>{}.obs;
  final _formJson = <String, String>{};

  final text = TextEditingController();
  final focus = FocusNode();
  final scroll = ScrollController();
  final listKey = GlobalKey();
  final unreadKey = GlobalKey();

  final items = <ChatItem>[].obs;
  final isLoaded = false.obs;
  final isLoadingOlder = false.obs;
  final hasOlderError = false.obs;
  final hasMore = RxnBool();
  final isRetired = false.obs;

  /// The composer is closed (the send can never work); [blockReason] says why.
  final isBlocked = false.obs;
  final blockReason = RxnString();

  /// The block is the full device list: the banner and the composer offer the
  /// device list again.
  final isDeviceLimit = false.obs;

  void openDeviceLimit() => shell?.openDeviceLimit();

  /// The blocked reason is a changed security key the person can review.
  final isKeyChange = false.obs;

  /// Messages here are end-to-end encrypted (lock and hint in the composer).
  final isLocked = false.obs;
  final isReviewing = false.obs;
  final isAway = false.obs;
  final newAway = 0.obs;
  final length = 0.obs;
  final reply = Rxn<Message>();

  /// The message being edited (the composer shows its text and an "Editing
  /// message" bar), or null.
  final editing = Rxn<Message>();
  StreamSubscription<String>? _noticesSub;

  /// The files picked for the next message (the tray above the box). They
  /// stay local until send; leaving the conversation empties it.
  final tray = AttachmentTray();

  /// Bumped to make an image that failed to load try again.
  final imageRetries = <String, int>{}.obs;

  /// Images already in the attachment cache, by tag url.
  final imageFiles = <String, File>{}.obs;

  /// Images the cache could not get; they fall back to a plain network image.
  final imageGaveUp = <String>{}.obs;
  final _imageStarted = <String>{};

  /// Decrypted pictures of encrypted attachments, by tag url. Memory only;
  /// the oldest go once [_secureKeep] are held.
  final secureImages = <String, Uint8List>{}.obs;
  final _secureOrder = <String>[];
  static const _secureKeep = 12;

  /// Why an encrypted attachment could not be opened, by tag url.
  final secureFailures = <String, String>{}.obs;
  final _imageCancel = CancelToken();

  /// Documents being downloaded (or that failed), by tag url.
  final downloads = <String, FileDownload>{}.obs;
  final _openingFiles = <String>{};
  final _seedCached = <String>{};

  /// Urls of documents already on this phone (the blob, for an encrypted one).
  final savedFiles = <String>{}.obs;
  final _savedChecked = <String>{};
  late final _sender = AttachmentSender(
    messages: messages,
    attachments: attachments,
    e2e: e2e,
  );
  final notice = RxnString();

  final _byId = <String, Message>{};
  final _seen = <String>{};
  final _fresh = <String>{};
  RxList<Message>? _list;
  Worker? _listWorker;
  Worker? _noticeRowWorker;
  Worker? _onlineWorker;
  Worker? _setupWorker;
  Worker? _voiceWorker;
  Timer? _readTimer;
  Timer? _noticeTimer;
  Timer? _seedTimer;
  DateTime _lastTyping = DateTime.fromMillisecondsSinceEpoch(0);
  String? _firstUnreadId;
  int _unreadCount = 0;
  bool _isUnreadMore = false;
  bool _isForeground = true;

  // ---- who this is ---------------------------------------------------------

  String get kind => ConversationRepository.kindOf(conversationId);
  String get target => ConversationRepository.targetOf(conversationId);
  bool get isDirect => kind == 'dm';
  bool get isTeam => kind == 'host';
  bool get canReply => isDirect || kind == 'group';
  bool get canDelete => kind != 'host';
  bool get canType => kind != 'host';
  bool get isOnline => socket.isOnline;
  String get me => (store.userId ?? SeedMessages.me).toLowerCase();

  Conversation? get conversation {
    final rows = SeedUi.isActive
        ? SeedUi.conversations()
        : conversations.conversations;
    for (final c in rows) {
      if (c.convId == conversationId) return c;
    }
    return null;
  }

  /// The conversation the header draws its avatar from: the stored row, or
  /// one made of the id and the title when nothing is stored yet.
  Conversation get avatarConversation =>
      conversation ??
      Conversation(convId: conversationId, kind: kind, title: title);

  /// The chat's colours, from the same name as its avatar in the chat list.
  ChatPalette get palette => chatPaletteFor(avatarConversation);

  String get title {
    final t = conversation?.title ?? '';
    return t.isEmpty ? (kind == 'global' ? 'Everyone' : target) : t;
  }

  /// The header's second line. A direct message shows "Active now" only while
  /// presence is live and the socket is online; a group shows its member
  /// count when known. Reads Rx values: call it inside an Obx.
  String? get status {
    if (isDirect) {
      final dot = SeedUi.isActive
          ? (SeedUi.online.contains(target)
                ? AppPresenceDot.online
                : AppPresenceDot.none)
          : switch (presence.dotFor(target)) {
              PresenceDot.online => AppPresenceDot.online,
              _ => AppPresenceDot.none,
            };
      return dot == AppPresenceDot.online ? 'Active now' : null;
    }
    final count = conversation?.memberCount ?? 0;
    return kind == 'group' && count > 0 ? '$count members' : null;
  }

  /// A group's members from the stored list, empty when not known.
  List<String> get members => conversation?.members ?? const [];

  /// Whose @tags are drawn as a name: me, the people of this conversation and
  /// everyone online. Only a direct chat's peer has a display name stored (the
  /// title); the others show their username. Read when a row is built.
  MentionPeople get mentionPeople => MentionPeople(
    me: me,
    names: {
      for (final u in presence.online) u: u,
      if (kind == 'group')
        for (final m in members) m.toLowerCase(): m
      else if (isDirect)
        target.toLowerCase(): title,
    },
  );

  // ---- the "@" list --------------------------------------------------------

  /// The rows of the "@" list; empty while it is closed.
  final mentionRows = <MentionPerson>[].obs;

  /// Only a group whose members are loaded offers it.
  bool get canMention =>
      kind == 'group' && members.isNotEmpty && !isBlocked.value;

  void _updateMentions() {
    final next = _mentionMatches();
    final same =
        next.length == mentionRows.length &&
        [
          for (var i = 0; i < next.length; i++)
            next[i].username == mentionRows[i].username,
        ].every((e) => e);
    if (!same) mentionRows.assignAll(next);
  }

  List<MentionPerson> _mentionMatches() {
    final sel = text.selection;
    if (!canMention || !sel.isValid || !sel.isCollapsed) return const [];
    final at = MentionPicker.detect(text.text, sel.baseOffset);
    if (at == null) return const [];
    return MentionPicker.filter(
      [for (final m in members) MentionPerson(username: m.toLowerCase())],
      at.query,
      me: me,
    );
  }

  void closeMentions() => mentionRows.clear();

  /// Replaces the typed `@query` with `@username `; the keyboard stays open.
  void pickMention(MentionPerson person) {
    final sel = text.selection;
    final at = sel.isValid && sel.isCollapsed
        ? MentionPicker.detect(text.text, sel.baseOffset)
        : null;
    if (at == null) return;
    final out = MentionPicker.insert(
      text.text,
      at,
      sel.baseOffset,
      person.username,
    );
    text.value = TextEditingValue(
      text: out.text,
      selection: TextSelection.collapsed(offset: out.caret),
    );
    length.value = out.text.characters.length;
    focus.requestFocus();
  }

  AppPresenceDot get presenceDot {
    if (!isDirect) return AppPresenceDot.none;
    if (SeedUi.isActive) {
      return SeedUi.online.contains(target)
          ? AppPresenceDot.online
          : AppPresenceDot.none;
    }
    return switch (presence.dotFor(target)) {
      PresenceDot.online => AppPresenceDot.online,
      PresenceDot.offline || PresenceDot.none => AppPresenceDot.none,
    };
  }

  /// What the person in a direct chat shows; null unless they are online.
  /// Reads Rx values: call it inside an Obx.
  Presence? get mood {
    if (presenceDot != AppPresenceDot.online || SeedUi.isActive) return null;
    return profiles?.presenceOf(target) ?? Presence.available;
  }

  /// The person's username when this is a direct chat, else null.
  String? get personUsername => isDirect && target.isNotEmpty ? target : null;

  /// The header avatar of a direct chat: the person's read-only profile.
  void openPersonProfile() {
    final user = personUsername;
    if (user == null) return;
    PersonRoute.open(PersonCard(username: user, name: title));
  }

  /// A key that is unique across open conversations: message ids repeat
  /// between conversations, and two can be mounted at once.
  GlobalKey keyFor(ChatItem item) =>
      _itemKeys.putIfAbsent(item.key, () => GlobalKey());

  final _itemKeys = <String, GlobalKey>{};

  final _cards = <String, FormCardData?>{};

  /// The card for a form message, or null when it is not one that can be
  /// shown as a card (then it stays an ordinary bubble). A message that
  /// carries no fields falls back to the stored submission and captions.
  FormCardData? formCardOf(Message m) {
    if (m.kind != 'form' || m.isDeleted || m.formJson == null) return null;
    final first = FormCardData.fromMessage(m);
    if (first == null) return null;
    // Reads the stored submission, so a card follows its status (waiting for
    // approval, declined) without a new message.
    final sub = submissions.submissionById(first.id);
    return _cards.putIfAbsent(
      '${m.msgId}|${m.formJson.hashCode}|${sub?.status}|${sub?.canResubmit}|${sub?.canEdit}',
      () => FormCardData.fromMessage(
        m,
        submission: first.entries.isEmpty ? sub : null,
        definition: submissions.definitions[first.structure],
        status: (sub?.status ?? '').isEmpty ? null : sub!.status,
        canResubmit: sub?.canResubmit ?? false,
        isServerEditable: sub?.canEdit == true,
      ),
    );
  }

  /// A card of an older version's queue: read only, reviewed or discarded.
  bool isLegacyForm(Message m) =>
      m.kind == 'form' && m.isLocalTemp && m.status != MessageStatus.sent;

  AppFormCardState formStateOf(Message m) =>
      isLegacyForm(m) ? AppFormCardState.failed : AppFormCardState.sent;

  /// What a leftover card says under its fields.
  String formProblemOf(Message m) =>
      submissions.legacyFor(m.msgId)?.note ??
      'Not sent. Discard it and fill the form in again.';

  bool isSentForm(FormCardData d) => d.by.toLowerCase() == me;

  bool canEditForm(Message m, FormCardData d) =>
      !RecordHistoryCard.isCard(d) &&
      !isLegacyForm(m) &&
      (d.canEdit(me, form: formOf(d)) || d.canFix(me));

  /// Tapping a card opens it; a leftover one has only its two actions.
  void tapForm(Message m, FormCardData d) {
    if (!isLegacyForm(m)) openForm(m, d);
  }

  /// A leftover submission opened in the form with its stored answers.
  Future<void> reviewForm(Message m) async {
    final item = submissions.legacyFor(m.msgId);
    final ready = item == null ? null : await submissions.resolveLegacy(item);
    if (ready == null) {
      _say("That form can't be opened. Discard it and fill it in again.");
      return;
    }
    await Get.toNamed(
      AppRoutes.form,
      arguments: FormLaunch.review(ready, isEncryptedChat: isBlocked.value),
    );
  }

  Future<void> discardForm(Message m) => submissions.discardCard(m.msgId);

  /// The pencil on my own card: the form again, filled in with what was
  /// saved. A declined card allowed to be fixed is resubmitted instead.
  Future<void> editForm(Message m, FormCardData d) async {
    FormSubmission? saved = submissions.submissionById(d.id);
    if (saved == null && socket.isOnline) {
      await submissions.syncFromServer();
      saved = submissions.submissionById(d.id);
    }
    if (saved == null) {
      _say("That submission can't be opened right now. Try again online.");
      return;
    }
    await Get.toNamed(
      AppRoutes.form,
      arguments: FormLaunch.forSubmission(
        d,
        saved,
        me: me,
        scope: submissions.definitions[d.structure]?.scope ?? '',
        convId: conversationId,
        isEncryptedChat: isBlocked.value,
      ),
    );
  }

  final _ticketDetails = <int, TicketDetailController>{};

  /// The record id of a form card, by the web's rule: the form carries a
  /// numeric `submissionId` and is not read-only and not a data-source
  /// result. Nothing is asked of the server here: the status line and the
  /// menu come from `record.actions`, read when the menu or the record opens.
  /// A record's history card is read-only; it opens the record named in its
  /// own "Record" field instead (see [openForm]).
  int? recordIdOf(FormCardData d) {
    final rule = RecordCardRule.of(d);
    _logCard(d, idNumber(d.id), rule.isRecord, rule.rule);
    return rule.id;
  }

  void _logCard(FormCardData d, int? id, bool isRecord, String rule) {
    if (!kDebugMode) return;
    RecordsLog.card(
      conversation: conversationId,
      messageId: id,
      structure: d.structure,
      isRecord: isRecord,
      rule: rule,
    );
  }

  /// What I may do with the record on a card: the items of `record.actions`
  /// from its last read (the same menu as the record screen). Empty until the
  /// menu or the record was opened, for a card that is not a record, and when
  /// the server offers nothing.
  List<RecordActionItem> ticketActionsOf(FormCardData d) {
    final id = recordIdOf(d);
    if (id == null) return const [];
    return tickets.itemsOf(id);
  }

  /// "Ticket #id" on a record card, once something showed the record has a
  /// status.
  String? recordMarkerOf(FormCardData d) {
    final id = recordIdOf(d);
    if (id == null) return null;
    if (tickets.liveOf(id).value.status.isEmpty) return null;
    return '${TicketsTexts.ticketMarker} #${d.id}';
  }

  /// The web offers Mark as unread (and Save) in direct chats, groups and
  /// the general room; never in a team chat.
  bool get isMarkable => kind == 'dm' || kind == 'group' || kind == 'global';

  /// The form behind a card, when its definition is stored.
  FormDefinition? formOf(FormCardData d) =>
      submissions.definitions[d.structure];

  /// The rows of a settled form or record card's menu, from what
  /// `record.actions` said (null until it was read). The same gating as the
  /// submission detail screen for Edit, Fix and send again, and Delete.
  List<CardMenuItem> cardMenuOf(Message m, FormCardData d, RecordState? state) {
    final isSettled = !m.isLocalTemp && m.status != MessageStatus.failed;
    final isHistoryRow = RecordHistoryCard.isCard(d);
    final recordId = recordIdOf(d);
    return CardMenu.build(
      canReply: canReply && isSettled && !m.isDeleted,
      canCopy: !m.isDeleted && m.text.trim().isNotEmpty,
      isMarkable: isMarkable && isSettled,
      isMine: m.isMine,
      record: recordId == null ? null : state,
      canEdit: isSettled && !isHistoryRow && canEditForm(m, d),
      isFix: d.canFix(me),
      canOpenHistory: recordId != null && isSentForm(d),
      canDelete: isSettled && !isHistoryRow && d.canDelete(me, form: formOf(d)),
    );
  }

  /// Asks, then deletes the submission on the server (online only). A
  /// refusal shows as a notice and the card stays.
  Future<void> deleteRecordCard(
    FormCardData d,
    Future<bool> Function() confirm,
  ) async {
    if (!d.canDelete(me, form: formOf(d)) || !await confirm()) return;
    final problem = await submissions.deleteSubmission(d.id);
    _say(problem ?? 'Submission deleted');
  }

  /// The record's own screen, where its history is.
  void openHistory(FormCardData d) {
    final id = recordIdOf(d);
    if (id != null) Get.toNamed(AppRoutes.ticketOf(id));
  }

  /// The menu of a record card opened: reads `record.actions` (cached 60 s).
  void openRecordMenu(Message m) {
    final d = formCardOf(m);
    final id = d == null ? null : recordIdOf(d);
    if (id != null)
      fireAndLog('conversation_controller', () => tickets.ensureMenu(id));
  }

  /// The controller the status sheet works on for the ticket on [d].
  TicketDetailController? ticketDetailOf(FormCardData d) {
    final id = recordIdOf(d);
    if (id == null) return null;
    return _ticketDetails.putIfAbsent(id, () {
      final c = newTicketDetail(id);
      c.onInit();
      return c;
    });
  }

  void openForm(Message m, FormCardData d) {
    final route = CardDestination.of(d, convId: conversationId, msgId: m.msgId);
    if (route != null) Get.toNamed(route);
  }

  Message? originalOf(Message m) => m.replyTo == null ? null : _byId[m.replyTo];

  /// "Priya is typing", "Priya and Ravi are typing", or null.
  String? get typingLabel {
    final list = typing.typingIn(conversationId);
    if (list.isEmpty) return null;
    final names = [
      for (var i = 0; i < list.length; i++)
        if (list[i].toLowerCase() != me) list[i],
    ];
    if (names.isEmpty) return null;
    if (names.length == 1) return '${names.first} is typing';
    return '${names.take(2).join(' and ')} are typing';
  }

  // ---- lifecycle -----------------------------------------------------------

  @override
  void onInit() {
    super.onInit();
    final player = voicePlayer;
    if (player != null) {
      fireAndLog('conversation_controller', player.played.load);
    }
    if (voice case final recorder?) {
      // A composer that closes takes its microphone with it.
      _voiceWorker = ever(isBlocked, (blocked) {
        if (blocked) {
          fireAndLog('conversation_controller', recorder.stopToPreview);
        }
      });
    }
    WidgetsBinding.instance.addObserver(this);
    scroll.addListener(_onScroll);
    text.addListener(_updateMentions);
    _noticesSub = messages.notices.listen(
      _say,
      onError: streamOnError('conversation_controller'),
    );
    _onlineWorker = ever(socket.connection, (state) {
      if (state == SocketState.online && !SeedUi.isActive) {
        _sync();
        fireAndLog(
          'conversation_controller',
          () => _refreshGate(isLookup: true),
        );
      }
    });
    _setupWorker = ever(e2e.phase, (_) {
      if (SeedUi.isActive) {
        _applySeedGate();
      } else {
        fireAndLog('conversation_controller', () => _refreshGate());
      }
    });
    ConversationRoute.jumpListeners[conversationId] = _runJump;
    final chatMarks = marks;
    if (chatMarks != null && !SeedUi.isActive) {
      _marksNoticesSub = chatMarks.notices.listen(
        _say,
        onError: streamOnError('conversation_controller'),
      );
      if (MarkCmd.isMarkable(conversationId)) {
        fireAndLog(
          'conversation_controller',
          () => chatMarks.watch(conversationId),
        );
      }
    }
    if (tour != null) {
      _tourWorkers.add(ever(isLoaded, (_) => _tourTrigger.schedule()));
      _tourWorkers.add(ever(selection.ids, (_) => _tourTrigger.schedule()));
    }
    final cmdTour = commandsTour;
    if (cmdTour != null) {
      _tourWorkers.add(ever(prompt.query, (_) => cmdTour.onListChanged()));
      _tourWorkers.add(ever(prompt.command, (_) => cmdTour.onListChanged()));
    }
    final draft = ConversationRoute.takeDraft(conversationId);
    if (draft != null) {
      text.text = draft;
      text.selection = TextSelection.collapsed(offset: draft.length);
      length.value = draft.characters.length;
    }
    _load();
  }

  /// A notification asked for a message: waits for the thread, then scrolls
  /// to it with the usual flash.
  Future<void> _runJump() async {
    final msgId = ConversationRoute.takeJump(conversationId);
    if (msgId == null) return;
    for (var tries = 0; tries < 40 && !isLoaded.value; tries++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await showMessage(msgId);
  }

  Future<void> _load() async {
    final unread = conversation;
    _unreadCount = unread?.unread ?? 0;
    _isUnreadMore = unread?.unreadMore ?? false;
    if (SeedUi.isActive) {
      _list = SeedMessages.of(conversationId);
      hasMore.value = false;
      _applySeedGate();
      _startSeedTimers();
    } else {
      _list = await messages.open(conversationId);
      await _refreshGate();
    }
    final list = _list!;
    _firstUnreadId = _firstUnread(list.toList());
    _rebuild(isFirst: true);
    isLoaded.value = true;
    fireAndLog('conversation_controller', () => _runJump());
    if (!SeedUi.isActive) {
      fireAndLog(
        'conversation_controller',
        () => conversations.clearUnreadMark(conversationId),
      );
    }
    _listWorker = ever(list, (_) => _rebuild());
    final cards = isDirect ? approvals : null;
    if (cards != null) {
      _approvalWorker = ever(cards.approvals.all, (_) => _rebuild());
      cards.start();
    }
    final people = connections;
    if (isDirect && people != null) {
      _linkWorker = everAll([people.list, people.invited], (_) => _rebuild());
    }
    if (conversationId.startsWith('group:')) {
      _threadWorker = ever(
        conversations.threadNoticeRevision,
        (_) => _rebuild(),
      );
    }
    _noticeRowWorker = everAll([
      isLocked,
      isBlocked,
      hasMore,
    ], (_) => _rebuild());
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialScroll());
    if (!SeedUi.isActive) {
      fireAndLog('conversation_controller', () => _checkEncryptedOnline());
      fireAndLog('conversation_controller', () => _sync());
    }
  }

  Future<void> _checkEncryptedOnline() async {
    if (!socket.isOnline) return;
    await _refreshGate(isLookup: true);
  }

  /// Asks what a send would do (caches only, unless [isLookup]) and sets the
  /// composer state from the answer. An unknown answer does not block typing.
  Future<void> _refreshGate({bool isLookup = false}) async {
    final gate = await messages.sendGate(conversationId, isLookup: isLookup);
    final hasHistory = await messages.hasEncryptedHistory(conversationId);
    final isClosed = gate.isBlocked && !gate.isTransient;
    final isLimit =
        isClosed &&
        e2e.phase.value == E2eSetupPhase.limit &&
        gate.reason == E2eSendDecision.notSetUpReason;
    isDeviceLimit.value = isLimit;
    isBlocked.value = isClosed;
    blockReason.value = isLimit
        ? E2eTexts.limitComposer
        : isClosed
        ? gate.message
        : null;
    isKeyChange.value = isClosed && gate.isKeyChange;
    keyChangeMember = gate.keyChangeUser;
    isLocked.value = gate.isEncrypt || hasHistory;
  }

  void _applySeedGate() {
    final seed = SeedUi.e2eGate(conversationId);
    isLocked.value = conversation?.isEncrypted ?? false;
    isBlocked.value = seed != null;
    blockReason.value = seed?.reason;
    isKeyChange.value = seed?.isKeyChange ?? false;
  }

  /// The member whose key changed, for the review sheet (set with the gate).
  String? keyChangeMember;

  /// The same flag as the green lock in the header.
  bool get isEncryptedChat => isLocked.value || isBlocked.value;

  /// The step "enter your recovery code" is shown only when the account has
  /// recovery on and this phone can use the code.
  bool get hasRecoveryStep =>
      e2e.isRecoveryOn.value && E2eRepository.canUseRecoveryHere;

  void openEncryptionSetup() => Get.toNamed(AppRoutes.security);

  Future<void> recheckGate() => _refreshGate(isLookup: true);

  /// Reads the keys for the key-changed sheet. Null when they cannot be read.
  Future<E2eKeyReview?> loadKeyReview() async {
    if (isReviewing.value) return null;
    isReviewing.value = true;
    try {
      if (SeedUi.isActive) return SeedUi.keyReview(target);
      return kind == 'group'
          ? await e2e.reviewKeys(keyChangeMember ?? '', group: target)
          : await e2e.reviewKeys(target);
    } on SocketCallError catch (e) {
      AppLog.w('conversation_controller', 'socket ${e.code}');
      _say("Couldn't check the security keys right now.");
      return null;
    } finally {
      isReviewing.value = false;
    }
  }

  /// "Trust new key": pins what the sheet showed, then opens the composer
  /// again if nothing else stands in the way.
  Future<void> trustKey(E2eKeyReview review) async {
    if (SeedUi.isActive) {
      SeedUi.trust(conversationId);
      _applySeedGate();
      return;
    }
    await e2e.trust(review);
    await messages.reopenKeyChanged(conversationId);
    await _refreshGate(isLookup: true);
  }

  /// The light sync on entering: the latest page, when online.
  Future<void> _sync() async {
    if (!socket.isOnline) return;
    await messages.syncConversation(conversationId);
    final state = await messages.olderState(conversationId);
    hasMore.value = state.hasMore;
    _rebuild();
  }

  void _startSeedTimers() {
    if (conversationId != 'dm:priya') return;
    typing.simulate(conversationId, 'Priya');
    var n = 0;
    _seedTimer = Timer.periodic(const Duration(seconds: 4), (t) {
      n++;
      if (n == 3) {
        SeedMessages.incoming(conversationId, 'priya', 'Sounds good, thanks!');
      } else if (n < 3) {
        typing.simulate(conversationId, 'Priya');
      } else {
        t.cancel();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;
    if (_isForeground) _scheduleRead();
    final recorder = voice;
    if (recorder != null &&
        recorder.isRecording &&
        (state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden)) {
      fireAndLog('conversation_controller', recorder.interrupted);
    }
  }

  /// Takes this screen down before its controller closes (a home reload).
  void retire() => isRetired.value = true;

  // ---- building the rows ---------------------------------------------------

  String? _firstUnread(List<Message> asc) {
    if (_unreadCount <= 0) return null;
    final others = asc.where((m) => !m.isMine && !m.isLocalTemp).toList();
    if (others.isEmpty) return null;
    return others[math.max(0, others.length - _unreadCount)].msgId;
  }

  String get _unreadLabel => _isUnreadMore || _unreadCount > 99
      ? '99+ new messages'
      : _unreadCount == 1
      ? '1 new message'
      : '$_unreadCount new messages';

  ConnectNotice? _connectLine(List<Message> asc) {
    final people = connections;
    if (!isDirect || people == null) return null;
    final peer = _peer;
    return ConnectNotice.of(
      asc,
      peer: peer,
      isConnected: people.isConnected(peer),
      isAsked:
          people.invited.contains(peer) ||
          ConnectNotice.isRequested(
            approvals?.approvals.all ?? const [],
            me: approvals?.me() ?? '',
            peer: peer,
          ),
    );
  }

  String get _peer =>
      ConversationRepository.targetOf(conversationId).toLowerCase();

  /// "Ask to connect": the line changes at once and goes back on a refusal.
  Future<void> askToConnect() async {
    final people = connections;
    if (people == null || !isDirect) return;
    final peer = _peer;
    final problem = await people.invite(peer);
    if (isClosed) return;
    if (problem != null) {
      AppNotices.error(problem);
    } else {
      AppNotices.show(ConnectionTexts.requestSentTo(peer));
    }
  }

  void _rebuild({bool isFirst = false}) {
    final list = _list;
    if (list == null) return;
    // A deleted message is gone from the thread: no placeholder, and a reply
    // to it falls back to "Replied message".
    final asc = list.where((m) => !m.isDeleted).toList();
    final now = DateTime.now();
    _byId
      ..clear()
      ..addEntries(asc.map((m) => MapEntry(m.msgId, m)));
    selection.prune(_byId.keys.toSet());
    final near = !isAway.value;
    for (final m in asc) {
      final key = m.cid ?? m.msgId;
      if (_seen.add(key) && !isFirst) {
        if (near || m.isMine) {
          _fresh.add(key);
        } else if (!m.isMine) {
          newAway.value++;
        }
      }
    }
    for (final m in asc) {
      final json = m.formJson;
      if (m.kind != 'form' || json == null) continue;
      final before = _formJson[m.msgId];
      _formJson[m.msgId] = json;
      if (before != null && before != json && !isFirst) _highlight(m.msgId);
    }
    for (final m in asc) {
      if (!m.isKnownKind && _loggedKinds.add(m.kind)) {
        AppLog.w('conversation', 'unsupported message kind=${m.kind}');
      }
    }
    final out = <ChatItem>[];
    final names = <String, String>{};
    final cards = isDirect
        ? (approvals?.cards ?? const <Approval>[])
        : const [];
    var nextCard = 0;
    final lines = conversationId.startsWith('group:')
        ? conversations.threadNoticesOf(conversationId)
        : const <ThreadNotice>[];
    var nextLine = 0;
    final refused = _connectLine(asc);
    int? prevTs;
    Message? prev;
    void addDay(int ts) {
      if (prevTs == null || !ChatTime.isSameDay(prevTs!, ts)) {
        out.add(ChatItem.day(ChatTime.day(ts, now)));
      }
      prevTs = ts;
    }

    // Request cards and live thread lines, slotted in by time.
    void addCards(int upTo) {
      while (true) {
        final cardTs = nextCard < cards.length
            ? ApprovalChatCards.stampOf(cards[nextCard])
            : null;
        final lineTs = nextLine < lines.length ? lines[nextLine].ts : null;
        final isCard = cardTs != null && (lineTs == null || cardTs <= lineTs);
        final ts = isCard ? cardTs : lineTs;
        if (ts == null || ts > upTo) return;
        addDay(ts);
        if (isCard) {
          out.add(ChatItem.approval(cards[nextCard++]));
        } else {
          final line = lines[nextLine++];
          out.add(ChatItem.system(line.text, refId: line.id));
        }
        prev = null;
      }
    }

    for (var i = 0; i < asc.length; i++) {
      final m = asc[i];
      if (m.ts > 0) addCards(m.ts);
      addDay(m.ts);
      final isUnreadStart = m.msgId == _firstUnreadId;
      if (isUnreadStart) out.add(ChatItem.unread(_unreadLabel));
      final next = i + 1 < asc.length ? asc[i + 1] : null;
      final nextIsCard =
          refused?.after == m.msgId ||
          (next != null &&
              next.ts > 0 &&
              ((nextCard < cards.length &&
                      ApprovalChatCards.stampOf(cards[nextCard]) <= next.ts) ||
                  (nextLine < lines.length && lines[nextLine].ts <= next.ts)));
      final startsRun = isUnreadStart || ChatRuns.starts(prev, m);
      final endsRun =
          nextIsCard ||
          (next?.msgId == _firstUnreadId) ||
          ChatRuns.ends(m, next);
      out.add(
        ChatItem.message(
          m,
          isFirstOfRun: startsRun,
          isLastOfRun: endsRun,
          showName: !m.isMine && !isDirect && startsRun,
          isGrouped: !m.isMine && !isDirect,
          senderName: !m.isMine && !isDirect
              ? (names[m.sender] ??= tickets.nameOf(m.sender))
              : '',
          isFresh: _fresh.contains(m.cid ?? m.msgId),
        ),
      );
      prev = m;
      if (refused != null && refused.after == m.msgId) {
        out.add(refused.item);
        prev = null;
      }
    }
    addCards(1 << 62);
    final reversed = out.reversed.toList();
    if (isLoadingOlder.value) {
      reversed.add(const ChatItem.status(ChatItemKind.loadingOlder));
    } else if (hasOlderError.value) {
      reversed.add(const ChatItem.status(ChatItemKind.olderError));
    } else if (hasMore.value == false && asc.isNotEmpty) {
      reversed.add(const ChatItem.status(ChatItemKind.start));
    }
    if (E2eNoticeRule.isShown(
      isEncrypted: isEncryptedChat,
      isEmpty: asc.isEmpty,
      hasMore: hasMore.value,
      isLoadingOlder: isLoadingOlder.value,
      hasOlderError: hasOlderError.value,
    )) {
      reversed.add(const ChatItem.status(ChatItemKind.e2eNotice));
    }
    items.assignAll(reversed);
    _scheduleRead();
  }

  /// Scrolls to the message a reply quotes and flashes it for 1.6 s. Does
  /// nothing when that message is not in the thread.
  Future<void> openOriginal(String msgId) async {
    final target = items.firstWhereOrNull((i) => i.message?.msgId == msgId);
    if (target == null) return;
    // A message newer than the screen is above the offset the walk starts at.
    if (keyFor(target).currentContext == null &&
        scroll.hasClients &&
        scroll.position.pixels > 0) {
      scroll.jumpTo(0);
      await WidgetsBinding.instance.endOfFrame;
    }
    for (var tries = 0; tries < 600; tries++) {
      if (isClosed) return;
      final ctx = keyFor(target).currentContext;
      if (ctx != null && ctx.mounted) {
        await Scrollable.ensureVisible(
          ctx,
          alignment: 0.4,
          duration: AppDurations.base,
          curve: AppCurves.out,
        );
        highlighted.add(msgId);
        Timer(_flashFor, () => highlighted.remove(msgId));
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

  bool _isSeeking = false;

  /// Shows a pinned, saved or linked message: scrolls to it, reading older
  /// pages first when the phone does not hold it yet. Says why when it cannot
  /// be shown.
  Future<void> showMessage(String msgId) async {
    if (_isSeeking) return;
    _isSeeking = true;
    try {
      for (var page = 0; page < _maxJumpPages; page++) {
        if (isClosed || _byId.containsKey(msgId)) break;
        if (_list?.any((m) => m.msgId == msgId && m.isDeleted) ?? false) {
          await marks?.forget(msgId);
          _say(AppTexts.previewDeleted);
          return;
        }
        if (!socket.isOnline || hasMore.value == false) break;
        if (isLoadingOlder.value) {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          continue;
        }
        await loadOlder();
        if (hasOlderError.value) break;
        await WidgetsBinding.instance.endOfFrame;
      }
      if (isClosed) return;
      if (_byId.containsKey(msgId)) {
        await openOriginal(msgId);
      } else if (!socket.isOnline) {
        _say(AppTexts.messageTooOld);
      } else {
        _say(
          hasMore.value == false
              ? AppTexts.messageNotShown
              : AppTexts.messageTooOld,
        );
      }
    } finally {
      _isSeeking = false;
    }
  }

  /// A card that an edit just rewrote flashes once.
  void _highlight(String msgId) {
    highlighted.add(msgId);
    Timer(AppDurations.slow * 3, () => highlighted.remove(msgId));
  }

  // ---- scrolling -----------------------------------------------------------

  void _onScroll() {
    if (!scroll.hasClients) return;
    final p = scroll.position;
    final away = p.pixels > _nearBottom;
    if (away != isAway.value) isAway.value = away;
    if (!away) newAway.value = 0;
    if (p.maxScrollExtent - p.pixels < 400)
      fireAndLog('conversation_controller', () => loadOlder());
    _scheduleRead();
  }

  void scrollToLatest() {
    if (!scroll.hasClients) return;
    scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  /// Opens at the "new messages" divider when there is unread, otherwise at
  /// the newest message (offset 0 of the reversed list).
  Future<void> _initialScroll() async {
    if (_firstUnreadId == null || !scroll.hasClients) return;
    for (var i = 0; i < 40; i++) {
      final context = unreadKey.currentContext;
      if (context != null && context.mounted) {
        await Scrollable.ensureVisible(context, alignment: 0.25);
        return;
      }
      final p = scroll.position;
      if (p.pixels >= p.maxScrollExtent) return;
      scroll.jumpTo(
        math.min(p.maxScrollExtent, p.pixels + p.viewportDimension * 0.8),
      );
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  Future<void> loadOlder() async {
    if (SeedUi.isActive ||
        isLoadingOlder.value ||
        hasMore.value == false ||
        !socket.isOnline ||
        !isLoaded.value) {
      return;
    }
    isLoadingOlder.value = true;
    hasOlderError.value = false;
    _rebuild();
    final page = await messages.loadOlder(conversationId);
    isLoadingOlder.value = false;
    if (page == null) {
      hasOlderError.value = socket.isOnline;
    } else {
      hasMore.value = page.hasMore;
    }
    _rebuild();
  }

  Future<void> retryOlder() {
    hasOlderError.value = false;
    return loadOlder();
  }

  // ---- read ----------------------------------------------------------------

  /// Reports the newest message from someone else that is on screen, only
  /// while the app is in the foreground and this is the conversation on top.
  /// Going back, backgrounding or being offline never reports a message that
  /// was not seen; the position is only ever moved forward by the repository.
  void _scheduleRead() {
    _readTimer?.cancel();
    _readTimer = Timer(_readDelay, _markVisibleRead);
  }

  void _markVisibleRead() {
    if (!_isForeground || !isLoaded.value || isRetired.value) return;
    if (Get.currentRoute != AppRoutes.conversationOf(conversationId)) return;
    final box = listKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached) return;
    final top = items.take(40).toList();
    for (final item in top) {
      final m = item.message;
      if (m == null || m.isMine || m.isLocalTemp) continue;
      final ctx = keyFor(item).currentContext;
      final render = ctx?.findRenderObject();
      if (render is! RenderBox || !render.attached) continue;
      final y = render.localToGlobal(Offset.zero, ancestor: box).dy;
      final visible =
          math.min(y + render.size.height, box.size.height) - math.max(y, 0);
      if (visible >= render.size.height * 0.6) {
        if (SeedUi.isActive) return;
        fireAndLog(
          'conversation_controller',
          () => conversations.markRead(conversationId, m.msgId),
        );
        return;
      }
    }
  }

  // ---- composing -----------------------------------------------------------

  void onChanged(String value) {
    length.value = value.characters.length;
    final caret = text.selection;
    prompt.onTextChanged(value, caret: caret.isValid ? caret.baseOffset : null);
    commandsTour?.onTyped();
    if (value.trim().isEmpty || !canType || !socket.isOnline) return;
    final now = DateTime.now();
    if (now.difference(_lastTyping) < _typingEvery) return;
    _lastTyping = now;
    final command = switch (kind) {
      'dm' => '${WsCommands.typing} dm $target',
      'group' => '${WsCommands.typing} group $target',
      'global' => '${WsCommands.typing} global',
      _ => null,
    };
    if (command != null)
      fireAndLog('conversation_controller', () => socket.sendCommand(command));
  }

  bool get canSend {
    final n = length.value;
    return (text.text.trim().isNotEmpty ||
            _isEditingFiles ||
            tray.isNotEmpty) &&
        n <= maxLength &&
        !tray.isSending.value;
  }

  /// An edit of a message with files: its words may be emptied.
  bool get _isEditingFiles => switch (editing.value) {
    final m? => AttachmentMessage.parse(m.text).hasFiles,
    null => false,
  };

  void _say(String message) {
    notice.value = message;
    _noticeTimer?.cancel();
    _noticeTimer = Timer(const Duration(seconds: 4), () => notice.value = null);
  }

  /// Puts `#name ` into the composer; nothing runs until send.
  void pickCommand(HashCommand command) => _setText('#${command.name} ');

  void pickCommandItem(CommandSuggestion item) => _setText(prompt.insert(item));

  void renameCommand(String name) =>
      _setText(CommandPrompt.rename(text.text, name));

  void _applyDraft(String draft) {
    _setText(draft);
    prompt.close();
  }

  void _setText(String value) {
    text.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    length.value = value.characters.length;
    prompt.onTextChanged(value);
    focus.requestFocus();
  }

  /// A `#` line: online only, answered by a notice, a screen, a sheet or a
  /// chat opened with a draft. The text stays when it needs fixing.
  Future<void> _runHash(String body) async {
    if (!await runner.run(body)) return;
    if (text.text.trim() == body) {
      text.clear();
      length.value = 0;
      prompt.close();
    }
  }

  /// Starts editing one of my messages: the composer takes its text.
  void startEdit(Message m) {
    if (!messages.canEditChat(m)) return;
    reply.value = null;
    editing.value = m;
    _setText(AttachmentMessage.parse(m.text).words);
  }

  void cancelEdit() {
    if (editing.value == null) return;
    editing.value = null;
    text.clear();
    length.value = 0;
    prompt.close();
  }

  Future<void> _saveEdit(Message message, String body) async {
    if (body.characters.length > maxLength) {
      _say('Messages can be up to $maxLength characters.');
      return;
    }
    messages.lastBlock = '';
    // The words are edited; the same tags go out again, in their order.
    final isDone = await messages.editText(
      message.msgId,
      AttachmentMessage.parse(message.text).withWords(body),
    );
    if (isDone) {
      editing.value = null;
      text.clear();
      length.value = 0;
      prompt.close();
      return;
    }
    if (messages.lastBlock.isNotEmpty) {
      _say(messages.lastBlock);
      messages.lastBlock = '';
    } else if (!messages.canEditChat(message)) {
      editing.value = null;
      text.clear();
      length.value = 0;
    }
  }

  Future<void> send() async {
    final body = text.text.trim();
    final edited = editing.value;
    // A message with files may have its words cleared; the files stay.
    if (body.isEmpty && !_isEditingFiles && tray.isEmpty) return;
    if (edited != null) return _saveEdit(edited, body);
    if (tray.isNotEmpty) return _sendTray(body);
    if (CommandRepository.isHashLine(body) || CommandLine.isEscape(body)) {
      return _runHash(body);
    }
    if (body.characters.length > maxLength) {
      _say('Messages can be up to $maxLength characters.');
      return;
    }
    final replied = reply.value;
    final replyTo = replied?.msgId;
    text.clear();
    length.value = 0;
    reply.value = null;
    _lastTyping = DateTime.fromMillisecondsSinceEpoch(0);
    if (SeedUi.isActive) {
      SeedMessages.send(
        conversationId,
        body,
        replyTo: replyTo,
        isEncrypted: isLocked.value,
      );
    } else {
      final result = await messages.sendText(
        conversationId,
        body,
        replyTo: replyTo,
      );
      switch (result) {
        case SendResult.blocked:
          text.text = body;
          length.value = body.characters.length;
          reply.value = replied;
          _say(messages.lastBlock);
          await _refreshGate();
        case SendResult.tooLong:
          _say('Messages can be up to $maxLength characters.');
        case SendResult.invalid:
        case SendResult.noSession:
          _say("That message couldn't be sent.");
        case SendResult.queued:
          break;
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => scrollToLatest());
  }

  void tapPlaceholder() => _say('Coming soon');

  // ---- attachments ---------------------------------------------------------

  /// Why photos cannot be attached here, or null. An encrypted thread is not
  /// a reason: its files are sealed first. A thread the policy blocks closes
  /// the composer, with its own reason.
  String? get attachBlock {
    if (kind != 'dm' && kind != 'group') {
      return 'Photos and documents can be sent in direct messages and groups.';
    }
    return null;
  }

  /// Why no more files can be added now (ten are staged), or null.
  String? get trayFullReason => tray.isFull ? AttachmentTray.fullNotice : null;

  /// True when the attach sheet may open; otherwise says why in the notice.
  bool tapAttach() {
    final reason = attachBlock ?? trayFullReason;
    if (reason != null) {
      _say(reason);
      return false;
    }
    if (!SeedUi.isActive && !socket.isOnline) {
      _say('Attachments need a connection');
      return false;
    }
    return true;
  }

  /// Adds what the person picks to the tray: several photos or documents in
  /// one go, one photo from the camera. Nothing is uploaded yet.
  Future<void> attach(AttachSource source) async {
    if (tray.isSending.value) {
      _say(AttachmentTray.busyNotice);
      return;
    }
    final room = tray.remaining;
    if (room == 0) {
      _say(AttachmentTray.fullNotice);
      return;
    }
    final PickedBatch? batch;
    try {
      batch = switch (source) {
        AttachSource.library => await attachments.pickPhotos(limit: room),
        AttachSource.document => await attachments.pickDocuments(),
        AttachSource.camera => switch (await attachments.pick(source)) {
          final photo? => PickedBatch([photo], const []),
          null => null,
        },
      };
    } on AttachmentException catch (e) {
      _say(e.message);
      return;
    }
    if (batch == null || isClosed) return;
    final refusal = tray.add(batch.files, refused: batch.refused);
    if (refusal != null) _say(refusal);
  }

  /// The "+" card: true when the attach sheet may open, else says why.
  bool tapAddMore() {
    if (tray.isSending.value) {
      _say(AttachmentTray.busyNotice);
      return false;
    }
    return tapAttach();
  }

  /// Takes every file out of the tray (not while the files are on their way).
  void clearTray() {
    if (tray.isSending.value || tray.isEmpty) return;
    tray.clear();
    _clearNotice();
  }

  /// Opens the photo editor on a staged photo and puts what it hands back in
  /// the tray in the photo's place. Not while the photo is on its way.
  Future<void> editPhoto(PendingUpload upload) async {
    if (!tray.canEdit(upload)) {
      _say(AttachmentTray.editBusyNotice);
      return;
    }
    // Untyped: GetX builds a GetPageRoute<dynamic>, which a typed
    // pushNamed<PhotoEditResult> cannot accept.
    final answer = await Get.toNamed(
      AppRoutes.photoEdit,
      arguments: {'upload': upload, 'tray': tray},
    );
    final result = answer is PhotoEditResult ? answer : null;
    if (result == null || isClosed) {
      _deleteIfUnused(result);
      return;
    }
    final refusal = tray.applyEdit(upload, result);
    if (refusal != null) {
      _deleteIfUnused(result);
      _say(refusal);
    }
  }

  /// An edited copy that did not go in is not used by anyone: delete it.
  void _deleteIfUnused(PhotoEditResult? result) {
    final path = result?.file?.path;
    if (path == null) return;
    fireAndLog('conversation_controller', () async {
      final f = File(path);
      if (await f.exists()) await f.delete();
    });
  }

  /// Moves a staged file to a new place (the order of the tags in the message).
  void moveInTray(int from, int to) => tray.move(from, to);

  /// Takes one file out of the tray (not while the files are on their way).
  void removeFromTray(PendingUpload upload) {
    if (!tray.remove(upload)) return;
    if (tray.isEmpty) _clearNotice();
  }

  /// Send again after a failed upload: the files already on the server stay
  /// there, the others are tried again.
  void retryTray() => fireAndLog('conversation_controller', send);

  void _clearNotice() {
    _noticeTimer?.cancel();
    notice.value = null;
  }

  static const _noCommandsWithFiles =
      "Commands can't be sent with files. Remove the files first.";

  /// The tray and the words as ONE message. Uploads happen now, three at a
  /// time; if any fails nothing is sent and the files stay, with their reason.
  Future<void> _sendTray(String body) async {
    if (tray.isSending.value) return;
    if (CommandRepository.isHashLine(body) || CommandLine.isEscape(body)) {
      _say(_noCommandsWithFiles);
      return;
    }
    if (body.characters.length > maxLength) {
      _say('Messages can be up to $maxLength characters.');
      return;
    }
    if (!SeedUi.isActive && !socket.isOnline) {
      _say('Attachments need a connection');
      return;
    }
    final replied = reply.value;
    tray.isSending.value = true;
    try {
      if (SeedUi.isActive) {
        await _seedTray(body, replied?.msgId);
      } else {
        final failed = await _sender.sendTray(
          tray.items.toList(),
          conversationId,
          words: body,
          replyTo: replied?.msgId,
        );
        if (failed > 0) {
          if (!isClosed) _say(AttachmentSender.failedText(failed));
          return;
        }
      }
      if (isClosed) return;
      tray.clear();
      text.clear();
      length.value = 0;
      reply.value = null;
      prompt.close();
      _lastTyping = DateTime.fromMillisecondsSinceEpoch(0);
      WidgetsBinding.instance.addPostFrameCallback((_) => scrollToLatest());
    } on AttachmentException catch (e) {
      if (isClosed) return;
      _say(e.message);
      await _refreshGate();
    } catch (e, st) {
      AppLog.e('conversation_controller', e, st);
      if (!isClosed) _say("That message couldn't be sent. Try again.");
    } finally {
      tray.isSending.value = false;
    }
  }

  /// Sends a recorded voice message as any other file: sealed first in an
  /// encrypted thread, uploaded, then queued as its tag. Null when it went,
  /// else why not (the take then stays to be tried again).
  Future<String?> sendVoice(PendingUpload upload) async {
    final replied = reply.value;
    if (SeedUi.isActive) {
      SeedMessages.send(
        conversationId,
        AttachmentSender.tagOf(
          upload
            ..uploaded = const UploadedFile(
              url: '/uploads/seed-voice.m4a',
              type: VoiceNote.mime,
            ),
        ).build(),
        replyTo: replied?.msgId,
        isEncrypted: isLocked.value,
      );
    } else {
      if (!socket.isOnline) return VoiceTexts.needsConnection;
      try {
        final failed = await _sender.sendTray(
          [upload],
          conversationId,
          replyTo: replied?.msgId,
        );
        if (failed > 0) return upload.error.value ?? VoiceTexts.sendFailed;
      } on AttachmentException catch (e) {
        if (!isClosed) await _refreshGate();
        return e.message;
      }
    }
    if (isClosed) return null;
    if (reply.value?.msgId == replied?.msgId) reply.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => scrollToLatest());
    return null;
  }

  /// The player item of a voice message in this chat.
  VoiceItem voiceItemOf(AttachmentTag tag, {required bool isMine}) => VoiceItem(
    key: tag.url,
    conversationId: conversationId,
    tag: tag,
    seconds: tag.seconds,
    isReceived: !isMine,
  );

  void openAppSettings() {
    final service = saver;
    if (service == null) return;
    fireAndLog('conversation_controller', service.openSettings);
  }

  /// Debug only: walks the progress of every file, then writes the message.
  Future<void> _seedTray(String body, String? replyTo) async {
    final files = tray.items.toList();
    for (var i = 1; i <= 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 120));
      for (final u in files) {
        u.isUploading.value = true;
        u.progress.value = i / 5;
      }
    }
    for (final u in files) {
      u.isUploading.value = false;
      u.isReady.value = true;
    }
    SeedMessages.send(
      conversationId,
      AttachmentMessage.compose(body, [
        for (final u in files)
          AttachmentTag(
            kind: u.file.kind,
            name: u.file.name,
            size: AttachmentTag.sizeText(u.file.bytes),
            url: '/uploads/seed-upload.${u.file.isImage ? 'jpg' : 'pdf'}',
            type: u.file.mime,
          ).build(),
      ]),
      replyTo: replyTo,
      isEncrypted: isLocked.value,
    );
  }

  /// The picture of an image attachment: the cached file when there is one, a
  /// network image when the cache could not get it. Null while the cache is
  /// fetching it ([isImageLoading]) or when its address is not a chat upload
  /// on this server (then it is not fetched). Asking starts the fetch once.
  /// An encrypted picture is decrypted in memory and never written to disk;
  /// it is never shown from the network.
  ImageProvider? imageOf(AttachmentTag tag) {
    if (SeedUi.isActive && tag.url.startsWith('/uploads/seed-')) {
      return tag.url == '/uploads/seed-photo.jpg' ||
              tag.url == '/uploads/seed-e2e-photo.e2e'
          ? const AssetImage('assets/images/connectum_logo_blue.png')
          : null;
    }
    if (tag.isEncrypted || tag.isUnreadable) {
      final bytes = secureImages[tag.url];
      if (bytes != null) return MemoryImage(bytes);
      if (!tag.isUnreadable && _imageStarted.add(tag.url)) {
        scheduleMicrotask(() => _openSecureImage(tag));
      }
      return null;
    }
    final url = tag.resolvedUrl;
    if (url == null) return null;
    final file = imageFiles[tag.url];
    if (file != null) return FileImage(file);
    if (imageGaveUp.contains(tag.url)) return NetworkImage(url);
    if (_imageStarted.add(tag.url)) scheduleMicrotask(() => _cacheImage(tag));
    return null;
  }

  /// Reads Rx values: call it inside an Obx.
  bool isImageLoading(AttachmentTag tag) {
    if (SeedUi.isActive && tag.url.startsWith('/uploads/seed-')) return false;
    if (tag.isEncrypted || tag.isUnreadable) {
      return !tag.isUnreadable &&
          !secureImages.containsKey(tag.url) &&
          !secureFailures.containsKey(tag.url);
    }
    return tag.resolvedUrl != null &&
        !imageFiles.containsKey(tag.url) &&
        !imageGaveUp.contains(tag.url);
  }

  /// What the picture shows when it cannot be shown; reads Rx values.
  String imageProblem(AttachmentTag tag) => tag.isEncrypted || tag.isUnreadable
      ? secureFailures[tag.url] ?? undecryptable
      : "Photo can't be shown";

  /// A wrong key, a damaged or a short blob. The same words for each, and no
  /// file name.
  static const undecryptable = 'Could not open this file';

  Future<void> _cacheImage(AttachmentTag tag) async {
    try {
      final file =
          await attachmentCache.cached(tag) ??
          await attachmentCache.fetch(
            tag,
            onProgress: (_) {},
            cancel: _imageCancel,
          );
      if (!isClosed) imageFiles[tag.url] = file;
    } on AttachmentException catch (e, st) {
      AppLog.e('conversation_controller', e, st);
      if (!isClosed) imageGaveUp.add(tag.url);
    }
  }

  /// The decrypted bytes of an encrypted blob: from the stored blob, or
  /// downloaded into the cache first (the blob only, still encrypted). A blob
  /// that does not open is deleted so the next try fetches it again.
  Future<Uint8List> _decryptedBytes(
    AttachmentTag tag, {
    void Function(double progress)? onProgress,
    CancelToken? cancel,
  }) async {
    if (tag.resolvedUrl == null) {
      throw const AttachmentException(undecryptable, isRetryable: false);
    }
    var blob = await attachmentCache.readBlob(tag);
    if (blob == null) {
      await attachmentCache.forget(tag);
      await attachmentCache.fetch(
        tag,
        onProgress: onProgress ?? (_) {},
        cancel: cancel ?? _imageCancel,
      );
      blob = await attachmentCache.readBlob(tag);
    }
    if (blob == null) {
      await attachmentCache.forget(tag);
      throw const AttachmentException(undecryptable);
    }
    try {
      return await e2e.decryptFile(blob, tag.e2eKey!, tag.e2eIv!);
    } catch (e, st) {
      AppLog.e('conversation_controller', e, st);
      await attachmentCache.forget(tag);
      throw const AttachmentException(undecryptable);
    }
  }

  Future<void> _openSecureImage(AttachmentTag tag) async {
    try {
      final bytes = await _decryptedBytes(tag);
      if (isClosed) return;
      _secureOrder.add(tag.url);
      secureImages[tag.url] = bytes;
      if (_secureOrder.length > _secureKeep) {
        final oldest = _secureOrder.removeAt(0);
        secureImages.remove(oldest);
        _imageStarted.remove(oldest);
      }
    } on AttachmentException catch (e) {
      if (!isClosed) secureFailures[tag.url] = e.message;
    }
  }

  /// The viewer is about to open: counts as the file's latest use.
  void viewedImage(AttachmentTag tag) {
    final file = imageFiles[tag.url];
    if (file != null)
      fireAndLog('conversation_controller', () => attachmentCache.touch(file));
  }

  void retryImage(AttachmentTag tag) {
    secureFailures.remove(tag.url);
    fireAndLog('conversation_controller', () async => imageOf(tag)?.evict());
    imageFiles.remove(tag.url);
    imageGaveUp.remove(tag.url);
    _imageStarted.remove(tag.url);
    imageRetries[tag.url] = (imageRetries[tag.url] ?? 0) + 1;
  }

  // ---- opening documents ---------------------------------------------------

  static const noAppNotice = 'No app on this phone can open this file type';

  /// A tap on a document row: opens the cached file, or downloads it first
  /// (progress and cancel on the row, the reason and a retry if it fails).
  Future<void> openFile(AttachmentTag tag, {bool shouldOpen = true}) async {
    final running = downloads[tag.url];
    if (running != null && !running.isFailed.value) return;
    if (!_openingFiles.add(tag.url)) return;
    final download = FileDownload();
    try {
      if (SeedUi.isActive) {
        await _seedOpen(tag, download, shouldOpen: shouldOpen);
        return;
      }
      if (tag.isEncrypted || tag.isUnreadable) {
        await _openSecureFile(tag, download, shouldOpen: shouldOpen);
        return;
      }
      if (tag.resolvedUrl == null) {
        _say("This file can't be opened here.");
        return;
      }
      var file = await attachmentCache.cached(tag);
      if (file == null) {
        downloads[tag.url] = download;
        file = await attachmentCache.fetch(
          tag,
          onProgress: (p) => download.progress.value = p,
          cancel: download.cancel,
        );
        downloads.remove(tag.url);
      }
      savedFiles.add(tag.url);
      if (shouldOpen) _report(await attachmentCache.open(file));
    } on AttachmentException catch (e) {
      if (download.cancel.isCancelled) return;
      download.isFailed.value = true;
      download.error.value = e.message;
      downloads[tag.url] = download;
    } finally {
      _openingFiles.remove(tag.url);
    }
  }

  /// An encrypted document: the stored blob (downloaded first if needed) is
  /// decrypted in memory, written to `open-tmp` just before the viewer opens
  /// it and removed at the next start, on sign out and on `session_replaced`.
  Future<void> _openSecureFile(
    AttachmentTag tag,
    FileDownload download, {
    required bool shouldOpen,
  }) async {
    if (tag.isUnreadable) {
      _say(undecryptable);
      return;
    }
    try {
      downloads[tag.url] = download;
      final bytes = await _decryptedBytes(
        tag,
        onProgress: (p) => download.progress.value = p,
        cancel: download.cancel,
      );
      downloads.remove(tag.url);
      savedFiles.add(tag.url);
      if (!shouldOpen) return;
      final file = await attachmentCache.writeForOpening(tag.name, bytes);
      if (file == null) {
        _say("This file can't be opened here.");
        return;
      }
      _report(await attachmentCache.open(file));
    } on AttachmentException {
      downloads.remove(tag.url);
      rethrow;
    }
  }

  void _report(OpenOutcome outcome) {
    switch (outcome) {
      case OpenOutcome.opened:
        break;
      case OpenOutcome.noApp:
        _say(noAppNotice);
      case OpenOutcome.failed:
        _say("This file couldn't be opened.");
    }
  }

  /// The card's download button: fetches (and for an encrypted file decrypts,
  /// to prove the key opens it) without opening. The decrypted copy is made
  /// only when the file is opened or shared.
  Future<void> downloadFile(AttachmentTag tag) =>
      openFile(tag, shouldOpen: false);

  /// Whether the document is on this phone; the first read looks at the cache.
  bool isSaved(AttachmentTag tag) {
    final isSaved = savedFiles.contains(tag.url);
    if (!isSaved && _savedChecked.add(tag.url)) {
      fireAndLog('conversation_controller', () => _checkSaved(tag));
    }
    return isSaved;
  }

  Future<void> _checkSaved(AttachmentTag tag) async {
    if (SeedUi.isActive || tag.isUnreadable) return;
    if (await attachmentCache.cached(tag) != null && !isClosed) {
      savedFiles.add(tag.url);
    }
  }

  /// Long press on a card: the system share sheet (also the way to save). An
  /// encrypted file is decrypted into the private `open-tmp` folder first.
  Future<void> shareFile(AttachmentTag tag) async {
    if (!isSaved(tag)) {
      _say('Download the file first');
      return;
    }
    if (SeedUi.isActive) {
      _say('Shared ${tag.name} (sample)');
      return;
    }
    try {
      final File? file;
      if (tag.isEncrypted) {
        file = await attachmentCache.writeForOpening(
          tag.name,
          await _decryptedBytes(tag),
        );
      } else {
        file = await attachmentCache.cached(tag);
      }
      if (file == null) {
        _say("This file can't be shared here.");
        return;
      }
      await attachmentCache.share(
        file,
        tag.isVoice ? VoiceNote.saveName(tag.name, tag.type) : tag.name,
      );
    } on AttachmentException catch (e) {
      _say(e.message);
    }
  }

  // ---- save to device -------------------------------------------------------

  /// What "Save to device" saves for [tag], null when it can't be saved. An
  /// encrypted file is saved decrypted, as it opens.
  SaveSource? saveSourceOf(AttachmentTag tag) {
    if (SeedUi.isActive || tag.isUnreadable || tag.resolvedUrl == null) {
      return null;
    }
    return SaveSource(
      key: tag.url,
      name: tag.isVoice ? VoiceNote.saveName(tag.name, tag.type) : tag.name,
      mime: tag.type,
      isImage: tag.isImage,
      local: () => _localCopy(tag),
      download: (onProgress, cancel) => _fetchCopy(tag, onProgress, cancel),
      release: tag.isEncrypted ? attachmentCache.dropDecrypted : null,
    );
  }

  /// The files of [m] that can be saved.
  List<SaveSource> saveSourcesOf(Message m) => saver == null
      ? const []
      : [
          for (final tag in AttachmentMessage.parse(m.text).files)
            ?saveSourceOf(tag),
        ];

  Future<File?> _localCopy(AttachmentTag tag) async {
    if (!tag.isEncrypted) return attachmentCache.cached(tag);
    final held = secureImages[tag.url];
    if (held == null && await attachmentCache.readBlob(tag) == null) {
      return null;
    }
    return _plainCopy(tag, held ?? await _decryptedBytes(tag));
  }

  Future<File> _fetchCopy(
    AttachmentTag tag,
    void Function(double progress) onProgress,
    CancelToken cancel,
  ) async {
    if (tag.isEncrypted) {
      final bytes = await _decryptedBytes(
        tag,
        onProgress: onProgress,
        cancel: cancel,
      );
      if (!isClosed) savedFiles.add(tag.url);
      return _plainCopy(tag, bytes);
    }
    final file = await attachmentCache.fetch(
      tag,
      onProgress: onProgress,
      cancel: cancel,
    );
    if (!isClosed) savedFiles.add(tag.url);
    return file;
  }

  Future<File> _plainCopy(AttachmentTag tag, Uint8List bytes) async {
    final file = await attachmentCache.writeDecrypted(
      SaveName.clean(
        tag.isVoice ? VoiceNote.saveName(tag.name, tag.type) : tag.name,
        fallbackExtension: extensionFromMime(tag.type) ?? '',
      ),
      bytes,
    );
    if (file == null) {
      throw const AttachmentException("The file couldn't be saved.");
    }
    return file;
  }

  void cancelDownload(AttachmentTag tag) {
    downloads.remove(tag.url)?.cancel.cancel();
  }

  /// Debug only. `seed-slow` takes a few seconds, `seed-fail` stops half way
  /// with "no longer on the server", a `.docx` ends with the no-app notice and
  /// anything else with a note that it would have opened.
  Future<void> _seedOpen(
    AttachmentTag tag,
    FileDownload download, {
    bool shouldOpen = true,
  }) async {
    if (tag.url.contains('seed-e2e-bad')) {
      throw const AttachmentException(undecryptable);
    }
    if (!_seedCached.contains(tag.url)) {
      downloads[tag.url] = download;
      final steps = tag.url.contains('seed-slow') ? 30 : 8;
      for (var i = 1; i <= steps; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 120));
        if (download.cancel.isCancelled) return;
        download.progress.value = i / steps;
        if (tag.url.contains('seed-fail') && i == steps ~/ 2) {
          throw const AttachmentException(
            'This file is no longer on the server.',
          );
        }
      }
      _seedCached.add(tag.url);
      savedFiles.add(tag.url);
      downloads.remove(tag.url);
    }
    if (!shouldOpen) return;
    if (tag.url.endsWith('.docx')) {
      _report(OpenOutcome.noApp);
    } else {
      _say('Opened ${tag.name} (sample)');
    }
  }

  void startReply(Message m) {
    cancelEdit();
    reply.value = m;
    focus.requestFocus();
  }

  void clearReply() => reply.value = null;

  Future<void> retry(Message m) async {
    if (SeedUi.isActive) {
      SeedMessages.retry(conversationId, m.msgId);
    } else {
      await messages.retry(m.msgId);
    }
  }

  // ---- selection -----------------------------------------------------------

  /// The messages picked with a long press, then taps. One for the screen;
  /// cleared when it closes.
  final selection = MessageSelection();

  /// The selected messages, oldest first.
  List<Message> get selectedMessages =>
      [for (final id in selection.ids) _byId[id]].whereType<Message>().toList()
        ..sort((a, b) => a.ts.compareTo(b.ts));

  // ---- saved, pinned, link, unread -----------------------------------------

  bool isSavedMessage(Message m) => marks?.isSaved(m.msgId) ?? false;
  bool isPinnedMessage(Message m) => marks?.isPinned(m.msgId) ?? false;

  /// The words Copy puts on the clipboard: never a file tag, and nothing of a
  /// message that cannot be read here.
  String copyTextOf(Message m) => m.isEncryptedUnsupported || m.isDeleted
      ? ''
      : AttachmentMessage.copyText(ForwardedText.parse(m.text).text);

  /// The web's link to [m], or null when it cannot be named.
  String? linkOf(Message m) => m.isLocalTemp
      ? null
      : MessageLink.build(AppConfig.baseUrl, conversationId, m.msgId);

  /// What the menu of [m] depends on.
  MessageFacts factsOf(Message m) {
    final t = targetOf(m);
    return MessageFacts(
      chat: kind,
      isMine: m.isMine,
      isForm: m.kind == 'form',
      isSettled: !m.isLocalTemp,
      isFailed: m.status == MessageStatus.failed,
      isDeleted: m.isDeleted,
      isUnreadable: m.isEncryptedUnsupported,
      hasCopyText: copyTextOf(m).trim().isNotEmpty,
      hasLink: linkOf(m) != null,
      hasFiles: t.canSave,
      canReply: canReply && !m.isDeleted,
      canForward: canForward(m),
      canEdit: t.canEdit,
      canReact: t.canReact,
      canDelete: t.canDelete,
    );
  }

  Future<void> _toClipboard(String value, String done, String failed) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
      AppNotices.success(done);
    } catch (e, st) {
      AppLog.e('conversation_controller', e, st, 'clipboard');
      _say(failed);
    }
  }

  Future<void> copyWords(Message m) =>
      _toClipboard(copyTextOf(m), AppTexts.copied, AppTexts.couldNotCopy);

  Future<void> copyLinkOf(Message m) async {
    final link = linkOf(m);
    if (link == null) return;
    await _toClipboard(link, AppTexts.linkCopied, AppTexts.couldNotCopyLink);
  }

  /// Saved or unsaved at once; a refusal puts it back with the reason.
  Future<void> toggleSaveMessage(Message m) async {
    final repo = marks;
    if (repo == null) return;
    final was = repo.isSaved(m.msgId);
    await safeCall<void>(
      'conversation_controller',
      () => repo.toggleSave(m.msgId, conv: conversationId),
    );
    AppNotices.success(was ? AppTexts.unsavedToast : AppTexts.savedToast);
  }

  Future<void> togglePinMessage(Message m) => _pin(m.msgId, isPinnedMessage(m));

  Future<void> unpinMessage(String msgId) => _pin(msgId, true);

  Future<void> _pin(String msgId, bool wasPinned) async {
    final repo = marks;
    if (repo == null) return;
    await safeCall<void>(
      'conversation_controller',
      () => wasPinned
          ? repo.unpin(msgId, conv: conversationId)
          : repo.togglePin(msgId, conv: conversationId),
    );
    AppNotices.success(
      wasPinned ? AppTexts.unpinnedToast : AppTexts.pinnedToast,
    );
  }

  bool _isUnreadMarked = false;

  /// "Mark as unread" from [m]: this message and the later ones count again
  /// in the chat list, here and on my other devices.
  Future<void> markUnreadFrom(Message m) async {
    final problem = await safeCall<String?>(
      'conversation_controller',
      () => conversations.markUnread(conversationId, m.msgId),
    );
    if (problem != null) {
      _say(problem);
      return;
    }
    _isUnreadMarked = true;
    AppNotices.success(AppTexts.markedUnread(title));
  }

  // ---- pinned bar ----------------------------------------------------------

  final _pinCycle = PinCycle();

  /// Bumped when a tap moves the bar to the next pin.
  final pinTurn = 0.obs;

  bool get hasPins => marks != null && MarkCmd.isPinnable(conversationId);

  /// This chat's pins as the bar and the list show them, newest pin first.
  /// Reads observable state: call it in an Obx.
  List<PinnedEntry> get pinnedEntries {
    final repo = marks;
    if (repo == null || !hasPins) return const [];
    // Rebuilds with the thread, so a pin's own row takes over once loaded.
    items.length;
    return [
      for (final p in repo.pinsOf(conversationId))
        if (!(_byId[p.msgId]?.isDeleted ?? false)) _entryOf(p),
    ];
  }

  PinnedEntry _entryOf(MessageMark p) {
    final m = _byId[p.msgId];
    final sender = (m?.sender ?? p.sender).trim();
    return PinnedEntry(
      msgId: p.msgId,
      preview: m == null
          ? MessagePreview.ofMark(p)
          : MessagePreview.ofMessage(m),
      pinnedBy: p.pinnedBy.isEmpty ? '' : personName(p.pinnedBy),
      senderName: sender.isEmpty ? '' : personName(sender),
      ts: m?.ts ?? p.msgTs,
    );
  }

  /// "You", or the name of [username].
  String personName(String username) {
    final u = username.toLowerCase();
    if (myNames.contains(u)) return AppTexts.you;
    if (isDirect && u == target.toLowerCase()) return title;
    return tickets.nameOf(username);
  }

  /// The loaded picture of a pinned message, or null (then its icon shows).
  ImageProvider? pinImage(PinnedEntry pin) {
    final tag = pin.preview.image;
    return tag == null || tag.isUnreadable ? null : imageOf(tag);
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
    await showMessage(id);
  }

  /// What one message allows from the selection bar. A message that is not on
  /// the server yet, or failed, only takes retry and delete (remove).
  SelectionTarget targetOf(Message m) {
    final isSettled = !m.isLocalTemp && m.status != MessageStatus.failed;
    final isForm = m.kind == 'form';
    // The text of a sealed file is its tag, which holds the key.
    final canCopy =
        isSettled &&
        !m.isDeleted &&
        !m.isEncryptedUnsupported &&
        !isForm &&
        AttachmentMessage.copyText(m.text).trim().isNotEmpty;
    final canSave =
        isSettled &&
        !m.isDeleted &&
        !m.isEncryptedUnsupported &&
        !isForm &&
        saveSourcesOf(m).isNotEmpty;
    return SelectionTarget(
      id: m.msgId,
      canSave: canSave,
      canReply:
          !isForm &&
          canReply &&
          isSettled &&
          !m.isDeleted &&
          !m.isEncryptedUnsupported,
      canForward: isSettled && !isForm && canForward(m),
      canCopy: canCopy,
      // A form that reached the server stays: it is a record. Only one that
      // never got there can be removed.
      canDelete:
          m.isMine && canDelete && !m.isDeleted && (!isForm || !isSettled),
      canRetry: !isForm && m.status == MessageStatus.failed,
      canEdit: !SeedUi.isActive && !isForm && messages.canEditChat(m),
      canStar:
          marks != null &&
          isSettled &&
          !m.isDeleted &&
          !isForm &&
          MarkCmd.isMarkable(conversationId),
      canPin: hasPins && isSettled && !m.isDeleted && !isForm,
      canCopyLink: isSettled && !m.isDeleted && !isForm && linkOf(m) != null,
      canUnread: isSettled && !m.isMine && !m.isDeleted && isMarkable,
      canReact: canReact(m),
      hasFormMenu: isForm,
    );
  }

  /// A long press on a message: it is selected (a form card also reads its
  /// menu, so the form menu opens ready).
  void onMessageLongPress(Message m) {
    if (m.kind == 'form' && selection.ids.isEmpty) openRecordMenu(m);
    selection.onLongPress(m.msgId);
  }

  /// Quick reaction on the one selected message: leaves selection, then
  /// sets it (a second tap on my own emoji removes it, another replaces it).
  Future<void> reactSelected(String emoji) async {
    final m = selectedMessages.singleOrNull;
    selection.clear();
    if (m != null) await toggleReaction(m, emoji);
  }

  Future<void> copyMany(List<Message> list) => _toClipboard(
    [for (final m in list) copyTextOf(m)].where((t) => t.isNotEmpty).join('\n'),
    AppTexts.copied,
    AppTexts.couldNotCopy,
  );

  /// Deletes each message in turn; stops at the first refusal and returns it.
  Future<String?> deleteMany(List<Message> list) async {
    for (final m in list) {
      final problem = await delete(m);
      if (problem != null) return problem;
    }
    return null;
  }

  // ---- reactions -----------------------------------------------------------

  /// Teams have no reaction command; a message that is not on the server yet,
  /// failed or deleted cannot take one. Encrypted messages can: a reaction is
  /// not part of the encrypted text.
  bool canReact(Message m) =>
      kind != 'host' &&
      !m.isLocalTemp &&
      m.status != MessageStatus.failed &&
      !m.isDeleted;

  List<Reaction> reactionsOf(Message m) =>
      m.isDeleted ? const [] : Reaction.parse(m.reactionsJson, me);

  /// Sets my [emoji] on [m] (one per person: a different emoji replaces mine,
  /// the same one removes it). Returns a plain-words problem, or null; the
  /// chips change at once and the server's reaction event settles them.
  Future<String?> react(Message m, String emoji) async {
    if (!canReact(m)) return "That message can't take a reaction yet.";
    if (SeedUi.isActive) {
      SeedMessages.react(conversationId, m.msgId, emoji);
      return null;
    }
    if (!socket.isOnline) return 'Needs a connection';
    final result = await messages.react(m, emoji);
    return switch (result) {
      ReactResult.sent => null,
      ReactResult.needsConnection => 'Needs a connection',
      ReactResult.notSupported => "Reactions aren't available here.",
    };
  }

  /// A tap on a chip: the same toggle, with a problem shown as a notice.
  Future<void> toggleReaction(Message m, String emoji) async {
    final problem = await react(m, emoji);
    if (problem != null) _say(problem);
  }

  // ---- forward -------------------------------------------------------------

  bool canForward(Message m) => Forward.canForward(m);

  /// Direct chats, groups and the general room; a plain file only to plain
  /// chats and a sealed one only to encrypted chats (`Forward.canGoTo`).
  List<Conversation> forwardTargets(Message m) {
    final rows = SeedUi.isActive
        ? SeedUi.conversations()
        : conversations.conversations;
    return [
      for (final c in rows)
        if (Forward.canGoTo(m, c)) c,
    ];
  }

  /// The chats every one of [list] may go to.
  List<Conversation> forwardTargetsFor(List<Message> list) {
    final rows = SeedUi.isActive
        ? SeedUi.conversations()
        : conversations.conversations;
    return [
      for (final c in rows)
        if (list.every((m) => Forward.canGoTo(m, c))) c,
    ];
  }

  Future<void> forwardMany(
    List<Message> list,
    List<Conversation> chosen,
  ) async {
    for (final m in list) {
      await forward(m, chosen);
    }
  }

  /// Every name of mine, lower case (the organisation's and the account's, so
  /// lines written under either one count): the author of a forward line is
  /// shown as "You" when it matches ([ChatNames.authorOf]).
  Set<String> get myNames => {me, ...store.ownNames};

  String get _myName {
    final name = store.myDisplayName;
    return name.isNotEmpty ? name : me;
  }

  String _authorOf(Message m) => m.isMine
      ? _myName
      : (isDirect && m.sender.toLowerCase() == target.toLowerCase()
            ? title
            : m.sender);

  /// Sends [m] to each of [chosen] as an ordinary message, so encryption, the
  /// outbox, ticks and retry work as for a typed one.
  Future<void> forward(Message m, List<Conversation> chosen) =>
      ForwardDelivery.run(
        m,
        chosen,
        forwarder: _myName,
        author: _authorOf(m),
        send: (to, line, files) async {
          if (!SeedUi.isActive) {
            return ForwardDelivery.through(messages, to, line, files);
          }
          SeedMessages.send(to.convId, line, isEncrypted: false);
          return SendResult.queued;
        },
      );

  Future<void> copy(Message m) => Clipboard.setData(
    ClipboardData(
      text: AttachmentMessage.copyText(ForwardedText.parse(m.text).text),
    ),
  );

  /// Deletes one of my messages. Returns a plain-words problem, or null.
  Future<String?> delete(Message m) async {
    if (SeedUi.isActive) {
      SeedMessages.delete(conversationId, m.msgId);
      return null;
    }
    if (m.kind == 'form' && m.isLocalTemp) {
      await submissions.discardCard(m.msgId);
      return null;
    }
    final result = await messages.deleteMessage(m);
    return switch (result) {
      DeleteResult.deleted => null,
      DeleteResult.denied => "You can't delete that message.",
      DeleteResult.needsConnection =>
        'Deleting needs a connection. Try again when you are online.',
      DeleteResult.notSupported => "Messages can't be deleted here.",
      DeleteResult.failed => "That didn't work. Try again.",
    };
  }

  // ---- first-run tour -----------------------------------------------------

  bool _canTryTour() =>
      tour != null &&
      !isClosed &&
      !isRetired.value &&
      isLoaded.value &&
      !selection.isActive;

  Future<TourStart> _startTour() async {
    final tour = this.tour;
    if (tour == null || isClosed) return TourStart.failed;
    await WidgetsBinding.instance.endOfFrame;
    if (isClosed) return TourStart.failed;
    final hold = ConversationTour.holdMessage(items, targetOf);
    return tour.start(
      tourCaps(hold),
      hasMessage: hold != null,
      holdId: hold?.msgId,
      select: selection.onLongPress,
      clear: selection.clear,
    );
  }

  /// What this chat lets the person do, for the tour's steps. [hold] is the
  /// real message the tour will select, if the chat has one.
  ConversationTourCaps tourCaps([Message? hold]) {
    final isBlockedNow = isBlocked.value;
    final isEncryptedNow = isLocked.value || isBlockedNow;
    return ConversationTourCaps(
      isEncrypted: isEncryptedNow,
      isBlocked: isBlockedNow,
      isDirect: isDirect,
      canAttach: !isBlockedNow && attachBlock == null,
      canReact: kind != 'host',
      canEdit:
          !isEncryptedNow &&
          (kind == 'dm' || kind == 'group' || kind == 'global'),
      canReply: canReply,
      canDelete: canDelete,
      holdTarget: hold == null ? null : targetOf(hold),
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
    commandsTour?.dispose();
    _emoji?.dispose();
    for (final d in _ticketDetails.values) {
      d.onClose();
    }
    _ticketDetails.clear();
    selection.clear();
    HomeReload.overlays.remove(conversationId);
    ConversationRoute.jumpListeners.remove(conversationId);
    WidgetsBinding.instance.removeObserver(this);
    _readTimer?.cancel();
    _noticeTimer?.cancel();
    _seedTimer?.cancel();
    _listWorker?.dispose();
    _approvalWorker?.dispose();
    _linkWorker?.dispose();
    _threadWorker?.dispose();
    _noticeRowWorker?.dispose();
    _onlineWorker?.dispose();
    _setupWorker?.dispose();
    _voiceWorker?.dispose();
    _noticesSub?.cancel();
    _marksNoticesSub?.cancel();
    marks?.unwatch(conversationId);
    if (_isUnreadMarked) {
      safeSync(
        'conversation_controller',
        () => conversations.releaseUnread(conversationId),
      );
    }
    final told = tray.leave();
    if (told != null) AppNotices.info(told);
    voicePlayer?.leave(conversationId);
    if (voice?.close() ?? false) {
      AppNotices.info(VoiceTexts.discardedOnLeave);
    }
    _imageCancel.cancel();
    for (final download in downloads.values) {
      download.cancel.cancel();
    }
    picker.onClose();
    scroll.removeListener(_onScroll);
    scroll.dispose();
    text.removeListener(_updateMentions);
    prompt.dispose();
    text.dispose();
    focus.dispose();
    super.onClose();
  }
}
