/// One thing the menu of a message can do.
enum MessageAction {
  reply,
  forward,
  copy,
  copyLink,
  edit,
  save,
  pin,
  unread,
  retry,
  saveToDevice,
  select,
  delete,
}

/// The facts the menu of one message depends on.
class MessageFacts {
  const MessageFacts({
    required this.chat,
    required this.isMine,
    this.isForm = false,
    this.isSettled = true,
    this.isFailed = false,
    this.isDeleted = false,
    this.isUnreadable = false,
    this.hasCopyText = false,
    this.hasLink = false,
    this.hasFiles = false,
    this.canReply = false,
    this.canForward = false,
    this.canEdit = false,
    this.canReact = false,
    this.canDelete = false,
  });

  /// `dm`, `group`, `global`, `host` or `self`.
  final String chat;
  final bool isMine;

  /// A form or record card.
  final bool isForm;

  /// The server holds it (it has a server id and did not fail).
  final bool isSettled;
  final bool isFailed;
  final bool isDeleted;

  /// Encrypted and not readable on this phone.
  final bool isUnreadable;
  final bool hasCopyText;

  /// The message and its chat can be named in a link.
  final bool hasLink;
  final bool hasFiles;
  final bool canReply;
  final bool canForward;
  final bool canEdit;
  final bool canReact;

  /// The chat lets me delete my message.
  final bool canDelete;
}

/// Which actions the menu shows, in the web's order and groups
/// (`MessageList.jsx` `menuItems`): reply, forward, copy, copy link, edit;
/// save, pin, mark as unread; then what only the phone has (retry, save to
/// device, select); delete last. A record card's own actions (from
/// `record.actions`) are added by the screen between the groups. Pure.
class MessageActionRules {
  MessageActionRules._();

  static bool _isPinnable(String chat) =>
      chat == 'dm' || chat == 'group' || chat == 'self';

  static bool _isMarkable(String chat) => _isPinnable(chat) || chat == 'global';

  static List<List<MessageAction>> groups(MessageFacts f) {
    if (f.isDeleted) return const [];
    final isOnServer = f.isSettled && !f.isFailed;
    if (!isOnServer) {
      return _only([
        [
          if (f.isFailed && !f.isForm) MessageAction.retry,
          if (f.hasCopyText && !f.isUnreadable) MessageAction.copy,
          MessageAction.select,
        ],
        [if (f.isMine && f.canDelete) MessageAction.delete],
      ]);
    }
    final isReadable = !f.isUnreadable;
    return _only([
      [
        if (f.canReply && isReadable) MessageAction.reply,
        if (f.canForward && isReadable && !f.isForm) MessageAction.forward,
        if (f.hasCopyText && isReadable) MessageAction.copy,
        if (f.hasLink && !f.isForm) MessageAction.copyLink,
        if (f.canEdit && !f.isForm) MessageAction.edit,
      ],
      [
        // The server refuses to save or pin a form.
        if (_isMarkable(f.chat) && !f.isForm) MessageAction.save,
        if (_isPinnable(f.chat) && !f.isForm) MessageAction.pin,
        if (_isMarkable(f.chat) && !f.isMine && f.chat != 'self')
          MessageAction.unread,
      ],
      [
        if (f.hasFiles && isReadable && !f.isForm) MessageAction.saveToDevice,
        MessageAction.select,
      ],
      // A form that reached the server is a record: it is never deleted.
      [if (f.isMine && f.canDelete && !f.isForm) MessageAction.delete],
    ]);
  }

  static List<List<MessageAction>> _only(List<List<MessageAction>> groups) => [
    for (final g in groups)
      if (g.isNotEmpty) g,
  ];

  /// The quick reactions sit over the menu of an ordinary message: never on a
  /// card, in My Work Space or in a team chat, and never before the server
  /// holds it.
  static bool showsReactions(MessageFacts f) =>
      f.canReact &&
      !f.isForm &&
      !f.isDeleted &&
      !f.isFailed &&
      f.isSettled &&
      f.chat != 'host' &&
      f.chat != 'self';
}
