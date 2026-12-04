/// Short words used across the app.
class AppTexts {
  AppTexts._();

  static const pressBackAgain = 'Press back again to exit';

  // Message actions, pins, saved messages and message links.
  static const replyAction = 'Reply';
  static const forwardAction = 'Forward';
  static const copyAction = 'Copy text';
  static const copyLinkAction = 'Copy link';
  static const editAction = 'Edit';
  static const saveAction = 'Save this message';
  static const unsaveAction = 'Remove from saved';
  static const pinAction = 'Pin for everyone';
  static const pinSelfAction = 'Pin';
  static const unpinAction = 'Unpin';
  static const unreadAction = 'Mark as unread';
  static const selectAction = 'Select';
  static const saveToDeviceAction = 'Save to device';
  static const retryAction = 'Retry';
  static const removeAction = 'Remove';
  static const deleteAction = 'Delete';
  static const messageActions = 'Message actions';
  static const closeMenu = 'Close menu';
  static const moreReactions = 'More reactions';
  static String reactWith(String emoji) => 'React with $emoji';

  static const savedToast = 'Saved';
  static const unsavedToast = 'Removed from saved messages';
  static const unpinnedToast = 'Unpinned';
  static const pinnedToast = 'Pinned for everyone in this chat';
  static const pinnedSelfToast = 'Pinned';

  static const copied = 'Copied';
  static const linkCopied = 'Link copied';
  static const couldNotCopy = "Couldn't copy";
  static const couldNotCopyLink = "Couldn't copy the link";
  static const messageGone = 'That message is gone';
  static const needsConnection = 'Needs a connection';
  static const couldNot = "That didn't work. Try again";
  static String markedUnread(String chat) => 'Marked "$chat" as unread';

  static String pinLimit(int max) =>
      'A conversation can have at most $max pinned messages: unpin one first.';
  static const pinnedTitle = 'Pinned';
  static const pinnedMessages = 'Pinned messages';
  static const showPinned = 'Show all pinned messages';
  static const showInChat = 'Show in the chat';
  static String pinnedBy(String who) => 'Pinned by $who';
  static const you = 'You';
  static String pinPosition(int index, int total) => '$index of $total pinned';

  static const savedTitle = 'Saved messages';
  static const savedEmpty = 'Nothing saved yet.';
  static const savedEmptyHint =
      "Open a message's menu and choose Save to keep it here.";
  static const savedFailed = 'Could not load your saved messages.';
  static const savedMore = 'Show more';
  static const savedGeneral = 'General';
  static const savedWorkspace = 'My Work Space';
  static String savedIn(String chat) => 'in $chat';

  static const chatNotAvailable = 'That chat is not available to you.';
  static const messageTooOld =
      'That message is older than what this chat shows. Scroll up to find it.';
  static const messageNotShown = 'Could not show that message.';

  static const previewMessage = 'Message';
  static const previewPhoto = 'Photo';
  static const previewVideo = 'Video';
  static const previewAudio = 'Audio';
  static const previewFile = 'File';
  static const previewForm = 'Form';
  static const previewDeleted = 'This message was deleted';
  static const previewUnreadable = "Message can't be read";
  static const previewDecrypting = 'Decrypting…';
}
