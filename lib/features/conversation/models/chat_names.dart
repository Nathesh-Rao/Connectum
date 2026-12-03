import 'package:connectum/data/models/models.dart';

/// How a person's name is shown in a chat, from MY point of view: my own
/// messages show "You", everyone else keeps the real name. It is a display
/// rule of this device only; the text that is sent and stored never changes,
/// so the other person's phone shows my real name for the same message.
class ChatNames {
  ChatNames._();

  /// The word for myself (the chat list says "You:" too).
  static const you = 'You';

  /// The sender of [m]: "You" when the message is mine (decided by the
  /// message's own `isMine`, which compares the sender's id with mine), else
  /// the sender as stored.
  static String senderOf(Message m) => m.isMine ? you : m.sender;

  /// [name] as the name of [m]'s sender, or [name] unchanged when [m] is not
  /// known.
  static String senderOfOrName(Message? m, String name) =>
      m == null ? name : senderOf(m);

  /// The forwarder on a forwarded bubble: "You" when the forwarding message is
  /// mine, else the name in the forward line.
  static String forwarderOf(Message m, String forwardedBy) =>
      m.isMine ? you : forwardedBy;

  /// The original author named in a forward line. The line carries a name, not
  /// an id, so it is "You" only when it equals my own username or the display
  /// name I put in the line when I forward ([myNames], lower case).
  static String authorOf(String author, Set<String> myNames) =>
      myNames.contains(author.trim().toLowerCase()) ? you : author;
}
