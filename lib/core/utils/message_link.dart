/// A message named by a link: the app's conversation id and the message id.
typedef MessageLinkTarget = ({String convId, String msgId});

/// A link to one message, in the web's format (`utils/messageLink.js`):
/// `<origin>/?chat=<chat id>&msg=<message id>`, where the chat id is
/// `user-<name>`, `room-<group>`, `room-general` or `host-<key>`. It carries
/// no token, organisation or text. My Work Space has no such id.
class MessageLink {
  MessageLink._();

  static const chatParam = 'chat';
  static const msgParam = 'msg';

  static final _chat = RegExp(r'^(user|room|host)-.{1,80}$');
  static final _msg = RegExp(r'^\d{1,18}$');
  static final _control = RegExp(r'[\x00-\x1F\x7F]');

  /// The web's chat id of an app conversation, or null when it has none.
  static String? chatIdOf(String convId) {
    if (convId == 'global') return 'room-general';
    for (final (prefix, web) in const [
      ('dm:', 'user-'),
      ('group:', 'room-'),
      ('host:', 'host-'),
    ]) {
      if (convId.startsWith(prefix) && convId.length > prefix.length) {
        return '$web${convId.substring(prefix.length)}';
      }
    }
    return null;
  }

  /// The app's conversation id of a web chat id, or null.
  static String? convIdOf(String chatId) {
    if (!_chat.hasMatch(chatId) || _control.hasMatch(chatId)) return null;
    if (chatId == 'room-general') return 'global';
    final rest = chatId.substring(chatId.indexOf('-') + 1);
    if (chatId.startsWith('user-')) return 'dm:${rest.toLowerCase()}';
    if (chatId.startsWith('room-')) return 'group:$rest';
    return 'host:$rest';
  }

  /// The address that opens this message, or null when the chat or the
  /// message cannot be named (My Work Space, a message still being sent).
  static String? build(String origin, String convId, String msgId) {
    final chat = chatIdOf(convId);
    final base = origin.replaceAll(RegExp(r'/+$'), '');
    if (chat == null || base.isEmpty) return null;
    if (!_chat.hasMatch(chat) || !_msg.hasMatch(msgId)) return null;
    return '$base/?$chatParam=${Uri.encodeComponent(chat)}&$msgParam=$msgId';
  }

  /// The message [link] names, when it is a message link on [origin]'s host.
  /// A link to any other host or path is not one.
  static MessageLinkTarget? parse(String link, String origin) {
    final uri = Uri.tryParse(link.trim());
    final base = Uri.tryParse(origin);
    if (uri == null || base == null || base.host.isEmpty) return null;
    if (uri.scheme != 'https' && uri.scheme != 'http') return null;
    if (uri.host.toLowerCase() != base.host.toLowerCase()) return null;
    if (uri.port != base.port && uri.scheme == base.scheme) return null;
    if (uri.path.isNotEmpty && uri.path != '/') return null;
    try {
      final chat = uri.queryParameters[chatParam] ?? '';
      final msg = uri.queryParameters[msgParam] ?? '';
      final conv = convIdOf(chat);
      if (conv == null || !_msg.hasMatch(msg)) return null;
      return (convId: conv, msgId: msg);
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }
}
