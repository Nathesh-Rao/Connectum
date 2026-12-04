import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';

enum ChatItemKind {
  message,
  day,
  unread,
  system,

  /// A request drawn as a card in a direct chat. Not a message.
  approval,

  /// Under a direct message the rules refused: the line that says so, with
  /// "Ask to connect" until a request is out. Not a message.
  connect,
  loadingOlder,
  olderError,
  start,

  /// The end-to-end encryption notice at the very top of an encrypted chat.
  /// Not a message: it has no [ChatItem.message].
  e2eNotice,
}

/// One row of the conversation list: a message, or a divider or status row
/// between messages. Built from the cached messages, newest first.
class ChatItem {
  const ChatItem.message(
    Message this.message, {
    this.isFirstOfRun = true,
    this.isLastOfRun = true,
    this.showName = false,
    this.isGrouped = false,
    this.senderName = '',
    this.isFresh = false,
  }) : kind = ChatItemKind.message,
       label = '',
       refId = '',
       approval = null,
       canAsk = false;

  const ChatItem.day(this.label)
    : kind = ChatItemKind.day,
      refId = '',
      message = null,
      isFirstOfRun = true,
      isLastOfRun = true,
      showName = false,
      isGrouped = false,
      senderName = '',
      isFresh = false,
      approval = null,
      canAsk = false;

  const ChatItem.unread(this.label)
    : kind = ChatItemKind.unread,
      refId = '',
      message = null,
      isFirstOfRun = true,
      isLastOfRun = true,
      showName = false,
      isGrouped = false,
      senderName = '',
      isFresh = false,
      approval = null,
      canAsk = false;

  /// A small row of my own, not stored: the answer of a `#` command.
  const ChatItem.system(this.label, {required this.refId})
    : kind = ChatItemKind.system,
      message = null,
      isFirstOfRun = true,
      isLastOfRun = true,
      showName = false,
      isGrouped = false,
      senderName = '',
      isFresh = false,
      approval = null,
      canAsk = false;

  /// A request as a card between messages; [isFresh] is not used.
  const ChatItem.approval(Approval this.approval)
    : kind = ChatItemKind.approval,
      refId = '',
      label = '',
      message = null,
      isFirstOfRun = true,
      isLastOfRun = true,
      showName = false,
      isGrouped = false,
      senderName = '',
      isFresh = false,
      canAsk = false;

  /// [canAsk]: the "Ask to connect" action is offered; [refId] is the refused
  /// message.
  const ChatItem.connect(this.label, {required this.refId, this.canAsk = false})
    : kind = ChatItemKind.connect,
      message = null,
      isFirstOfRun = true,
      isLastOfRun = true,
      showName = false,
      isGrouped = false,
      senderName = '',
      isFresh = false,
      approval = null;

  const ChatItem.status(this.kind)
    : message = null,
      label = '',
      refId = '',
      isFirstOfRun = true,
      isLastOfRun = true,
      showName = false,
      isGrouped = false,
      senderName = '',
      isFresh = false,
      approval = null,
      canAsk = false;

  final ChatItemKind kind;
  final Message? message;

  /// The request of an [ChatItemKind.approval] row.
  final Approval? approval;
  final String label;
  final String refId;

  /// A [ChatItemKind.connect] row that still offers "Ask to connect".
  final bool canAsk;

  /// First and last message of a run from the same sender: the tail sits on
  /// one of them (`BubbleTail.isOnFirstOfRun`), a received name above the
  /// first.
  final bool isFirstOfRun;
  final bool isLastOfRun;
  final bool showName;

  /// A received message of a chat with several senders: it sits beside a
  /// left gutter (the avatar column) and its name and avatar show on the
  /// first bubble of a run ([showName]).
  final bool isGrouped;

  /// The sender's display name (the username when no name is known).
  final String senderName;

  /// Arrived live while the list was at the bottom: enters with a rise.
  final bool isFresh;

  String get key => switch (kind) {
    ChatItemKind.message => 'm-${message!.cid ?? message!.msgId}',
    ChatItemKind.day => 'd-$label',
    ChatItemKind.unread => 'unread',
    ChatItemKind.system => 's-$refId',
    ChatItemKind.approval => 'a-${approval!.id}',
    ChatItemKind.connect => 'c-$refId',
    _ => kind.name,
  };
}

/// When a run of messages from one sender starts and ends. Worked out once
/// per list change, never while a row is built.
class ChatRuns {
  ChatRuns._();

  /// A pause longer than this starts a new run.
  static const gap = Duration(minutes: 5);

  /// [b] cannot sit in the same run as [a]: another sender, a change between
  /// mine and theirs, or a long pause.
  static bool breaks(Message a, Message b) =>
      a.isMine != b.isMine ||
      a.sender != b.sender ||
      (b.ts - a.ts) > gap.inMilliseconds;

  /// A new day always starts a run (a date separator sits between).
  static bool starts(Message? prev, Message m) =>
      prev == null || !ChatTime.isSameDay(prev.ts, m.ts) || breaks(prev, m);

  static bool ends(Message m, Message? next) =>
      next == null || !ChatTime.isSameDay(m.ts, next.ts) || breaks(m, next);
}

/// When the end-to-end encryption notice sits at the top of a chat.
class E2eNoticeRule {
  E2eNoticeRule._();

  /// Only in an encrypted chat, and only once the beginning of the history is
  /// known: not while older pages load or failed, and in a chat with no
  /// messages as soon as nothing older is expected.
  static bool isShown({
    required bool isEncrypted,
    required bool isEmpty,
    required bool? hasMore,
    required bool isLoadingOlder,
    required bool hasOlderError,
  }) =>
      isEncrypted &&
      !isLoadingOlder &&
      !hasOlderError &&
      (isEmpty ? hasMore != true : hasMore == false);
}

/// The vertical gap above each row of a thread, in one place. A row's top gap
/// is the only space between two rows: the row widgets add none of their own
/// when they are given one.
class ChatGaps {
  ChatGaps._();

  static const double text = AppSpacing.chatGapText;
  static const double large = AppSpacing.chatGapLarge;
  static const double runs = AppSpacing.chatGapRuns;
  static const double notices = AppSpacing.chatGapNotices;

  static bool _isCard(ChatItem i) =>
      i.kind == ChatItemKind.message || i.kind == ChatItemKind.approval;

  /// Anything taller than a normal text bubble: a picture, album, video or
  /// file, a form or record card, a request card, an unsupported-message card.
  static bool isLarge(ChatItem i) {
    if (i.kind == ChatItemKind.approval) return true;
    final m = i.message;
    if (m == null) return false;
    if (!m.isKnownKind || m.kind == 'form') return true;
    return m.text.contains('[ATTACHMENT:') &&
        AttachmentMessage.parse(m.text).hasFiles;
  }

  /// The gap above [item], whose older neighbour (above it) is [older]; null
  /// at the top of the thread.
  static double above(ChatItem? older, ChatItem item) {
    if (older == null || !_isCard(older) || !_isCard(item)) {
      final isNotice = (older != null && _isNotice(older)) || _isNotice(item);
      return isNotice ? notices : runs;
    }
    if (item.isFirstOfRun) return runs;
    return isLarge(older) || isLarge(item) ? large : text;
  }

  static bool _isNotice(ChatItem i) =>
      i.kind == ChatItemKind.day ||
      i.kind == ChatItemKind.unread ||
      i.kind == ChatItemKind.system ||
      i.kind == ChatItemKind.connect;
}
