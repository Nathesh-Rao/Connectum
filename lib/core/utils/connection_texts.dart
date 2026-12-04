/// The words of connection requests, connections and live thread notices, as
/// the web writes them.
class ConnectionTexts {
  ConnectionTexts._();

  static String wantsToConnect(String who) => '$who wants to connect with you.';

  static String asksToBeConnected(String who, String label) =>
      '$who asks to be connected as ${label.isEmpty ? 'another kind of member' : label}.';

  static String introduce(String who, String to) =>
      '$who would like to introduce you to ${to.isEmpty ? 'a colleague' : to}.';

  static String invitesToGroup(String who, String group) =>
      '$who invites you to join the group $group. You are added only if you accept.';

  static String waitingForInvitee(String who, String group) =>
      'Waiting for $who to accept the invitation to ${group.isEmpty ? 'the group' : group}.';

  static const cannotMessageYet = "You can't message this person yet.";
  static const askToConnect = 'Ask to connect';

  static String requestSentTo(String user) =>
      'Connection request sent to @$user';

  static String requestSentNotice(String user) =>
      'Connection request sent to @$user. You can message them once they accept.';

  static const couldNotSend = "Couldn't send the request.";

  static const disconnect = 'Disconnect';
  static String disconnectTitle(String user) => 'Disconnect @$user?';
  static String disconnected(String user) => 'Disconnected @$user';
  static const couldNotDisconnect = 'Failed to disconnect';

  /// The preview and third line of a connection with no chat yet.
  static const tapToChat = 'Tap to chat in workspace';

  static const connectionAdded = 'A new connection was added to your account';

  static String requestWaiting(String who) =>
      'A new request is waiting for you from $who';

  static String signUpWaiting(String who) =>
      'New sign-up waiting for you: $who';

  static String requestsWaiting(int n) =>
      '$n request${n > 1 ? 's' : ''} waiting for your decision';
  static const requestsWaitingSub =
      'Open each one to see the details, then approve or decline.';
  static const review = 'Review';

  static String entriesWaiting(int n) =>
      '$n User${n > 1 ? 's' : ''} Waiting for Entry Approval';
  static const entriesWaitingSub =
      'Verify applicant details and authorize access to enter Connectum Chat.';
  static const reviewEntry = 'Review & Allow Entry';

  static const groupCreated = 'Group created';
  static const addedToThread = 'You have been added to the thread';
  static String addedBy(String by) => 'Added by ${by.isEmpty ? 'member' : by}';

  /// Where a connection with no chat yet would show its time.
  static const available = 'available';

  static const noMessagesYet = 'No messages yet';

  static String youWereAddedToGroup(String group, String by) =>
      'You were added to group "$group" by ${by.isEmpty ? 'someone' : by}';

  static String youWereAddedTo(String title, {required bool isRecord}) =>
      isRecord
      ? 'You were added to $title'
      : "You were added to $title's thread";

  static const apiFrom = 'from';
  static const apiResponse = 'The response';
  static const apiMarkResolved = 'Mark resolved';
  static const apiDismiss = 'Dismiss';
  static const apiResolved = 'Resolved';
  static const apiSucceeded = 'Succeeded';
  static const apiFailed = 'Failed';
  static const apiInfo = 'Info';
  static const apiDefaultTitle = 'Message';

  static String moreCharacters(int n) => '… ($n more characters)';

  static const photo = 'Photo';
  static const video = 'Video';
  static const voiceNote = 'Voice note';
  static const document = 'Document';
  static const linkPreview = 'Link preview';
}
