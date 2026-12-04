import '../config/app_config.dart';
import 'package:connectum/core/utils/utils.dart';

/// The one door for a link to a message that is tapped inside the app.
class MessageLinkRoute {
  MessageLinkRoute._();

  /// Set by the link service; null in tests and samples.
  static void Function(MessageLinkTarget target)? handler;

  /// True when [url] is a message link of this server and the app took it.
  static bool tryOpen(String url) {
    final open = handler;
    final target = MessageLink.parse(url, AppConfig.baseUrl);
    if (open == null || target == null) return false;
    open(target);
    return true;
  }
}
