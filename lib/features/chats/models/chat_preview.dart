import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/e2e/e2e_texts.dart';
import 'package:connectum/data/models/models.dart';

/// The picture beside a chat list preview.
enum PreviewMark {
  none,
  approval,
  form,
  locked,
  forwarded,
  photo,
  video,
  voice,
  file,
}

/// The one line under a conversation's title, per kind of its newest thing, as
/// the web writes it (`getAttachmentPreviewText`, `chatEvents/messages.js`):
/// a file shows its type, not its caption; a forward names who forwarded it;
/// mine starts with "You: " and a group message with its sender. Pure.
class ChatPreview {
  const ChatPreview(this.text, [this.mark = PreviewMark.none]);

  final String text;
  final PreviewMark mark;

  static ChatPreview of(Conversation c) {
    if (c.lastKind == Conversation.kApprovalPreview) {
      return ChatPreview(c.lastText, PreviewMark.approval);
    }
    if (c.isConnectionOnly) return ChatPreview(c.lastText);
    if (c.lastIsDeleted) return const ChatPreview('Message deleted');
    if (c.lastKind == 'form') {
      return ChatPreview(
        '${c.lastFormName ?? 'Form'} submitted',
        PreviewMark.form,
      );
    }
    if (c.lastIsWaiting) {
      return const ChatPreview(E2eTexts.waitingShort, PreviewMark.locked);
    }
    if (c.lastIsEncrypted) {
      return const ChatPreview('Encrypted message', PreviewMark.locked);
    }
    if (c.lastText.isEmpty) {
      return const ChatPreview(ConnectionTexts.noMessagesYet);
    }
    final forwarded = ForwardedText.parse(c.lastText, sender: c.lastFrom);
    final body = _body(forwarded.text);
    if (forwarded.isForwarded) {
      final by = forwarded.forwardedBy ?? '';
      return ChatPreview(
        by.isEmpty ? body.text : '$by: ${body.text}',
        PreviewMark.forwarded,
      );
    }
    // A group's own first line ("Group created") has no sender.
    final prefix = c.lastIsMine
        ? 'You: '
        : c.kind == 'group' && c.lastFrom.isNotEmpty
        ? '${c.lastFrom}: '
        : '';
    return ChatPreview('$prefix${body.text}', body.mark);
  }

  /// Read by the shared [MessagePreview]; the list names a file by its type,
  /// not by its caption, as the web's does.
  static ChatPreview _body(String text) {
    final preview = MessagePreview.of(text: text);
    final file = preview.file;
    if (file == null) return ChatPreview(preview.words);
    if (preview.files.length > 1) {
      return ChatPreview(
        AttachmentMessage.countLabel(preview.files.length),
        PreviewMark.file,
      );
    }
    if (file.isVoice) return ChatPreview(file.label, PreviewMark.voice);
    return switch (file.kind) {
      'image' => const ChatPreview(ConnectionTexts.photo, PreviewMark.photo),
      'video' => const ChatPreview(ConnectionTexts.video, PreviewMark.video),
      _ => ChatPreview(
        file.name.isEmpty ? ConnectionTexts.document : file.name,
        PreviewMark.file,
      ),
    };
  }
}
