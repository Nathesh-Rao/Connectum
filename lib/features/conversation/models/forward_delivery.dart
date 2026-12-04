import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'forward.dart';

/// Sends one message on to chosen chats as an ordinary message, from a chat
/// or from My Work Space, and says how it went. A refusal is told by chat
/// name, with Retry for those that failed.
class ForwardDelivery {
  ForwardDelivery._();

  static Future<void> run(
    Message m,
    List<Conversation> chosen, {
    required String forwarder,
    required String author,
    required Future<SendResult> Function(
      Conversation to,
      String line,
      List<AttachmentTag> files,
    )
    send,
  }) async {
    final line = Forward.text(m, forwarder: forwarder, author: author);
    final files = Forward.filesOf(m);
    final failed = <Conversation>[];
    for (final c in chosen) {
      if (await send(c, line, files) != SendResult.queued) failed.add(c);
    }
    final done = chosen.length - failed.length;
    if (failed.isEmpty) {
      AppNotices.success(
        'Message forwarded to $done recipient${done == 1 ? '' : 's'}',
      );
      return;
    }
    AppNotices.show(
      "Couldn't forward to ${failed.map((c) => c.title).join(', ')}",
      variant: AppNoticeVariant.error,
      actionLabel: 'Retry',
      isPersistent: true,
      onAction: () =>
          run(m, failed, forwarder: forwarder, author: author, send: send),
    );
  }

  /// The plain send: the outbox, with encryption, ticks and retry.
  static Future<SendResult> through(
    MessageRepository messages,
    Conversation to,
    String line,
    List<AttachmentTag> files,
  ) => files.isEmpty
      ? messages.sendText(to.convId, line)
      : messages.sendForwardedAttachment(to.convId, line, files);
}
