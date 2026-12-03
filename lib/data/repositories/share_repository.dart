import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/socket/socket.dart';
import 'attachment_repository.dart';
import 'attachment_sender.dart';
import 'conversation_repository.dart';

/// A file on this phone that is offered to Connectum chats, with the name the
/// receiver sees.
class ShareFile {
  const ShareFile({required this.name, required this.path});

  final String name;
  final String path;
}

/// A chat the picker lists. A disabled one says why.
class ShareTarget {
  const ShareTarget(this.chat, {this.disabledReason});

  final Conversation chat;
  final String? disabledReason;

  bool get isEnabled => disabledReason == null;
}

/// How sharing to one chat ended.
class ShareResult {
  const ShareResult(this.chat, {this.problem, this.isRetryable = true});

  final Conversation chat;

  /// Null when the message is queued in the outbox (or already sent).
  final String? problem;
  final bool isRetryable;

  bool get isOk => problem == null;
}

/// "Share to Connectum": the chats a file can go to, and the send. A file goes
/// through [AttachmentSender], the same upload, encryption and outbox path as
/// a file attached in a chat; nothing here builds a tag or a request.
class ShareRepository {
  ShareRepository({
    required this.conversations,
    required this.sender,
    required this.attachments,
    required this.socket,
  });

  final ConversationRepository conversations;
  final AttachmentSender sender;
  final AttachmentRepository attachments;
  final SocketService socket;

  static const noFilesReason =
      'Files can be sent in direct messages and groups.';
  static const maxNote = SelfConversation.maxLength;
  int _seq = 0;

  bool get isOnline => socket.isOnline;

  /// Reads the chat list again and returns it recent-first. Throws
  /// [StateError] when SQLite could not be read.
  Future<List<ShareTarget>> loadTargets() async {
    await conversations.reload();
    if (conversations.loadError.value != null) {
      throw StateError('chats not readable');
    }
    final rows = [...conversations.conversations]
      ..sort((a, b) => b.lastTs.compareTo(a.lastTs));
    return [
      for (final c in rows)
        ShareTarget(
          c,
          disabledReason: c.kind == 'dm' || c.kind == 'group'
              ? null
              : noFilesReason,
        ),
    ];
  }

  /// The files as chat attachments, checked by the chat rules. Throws
  /// [AttachmentException] for a type or size a chat refuses.
  Future<List<PickedAttachment>> prepare(List<ShareFile> files) => Future.wait([
    for (final f in files) attachments.describeFile(f.path, f.name),
  ]);

  /// Sends ONE message to each chat: the note (may be empty) and a tag per
  /// file, built by [AttachmentSender.sendTray] (the tray's own words-plus-tags
  /// path). One chat failing never stops the others. A plain upload is made
  /// once and reused for every plain chat; a sealed chat gets its own sealed
  /// blob. A note over [maxNote] characters is refused for every chat.
  Future<List<ShareResult>> send({
    required List<PickedAttachment> files,
    required List<Conversation> chats,
    String caption = '',
  }) async {
    final plain = <String, UploadedFile>{};
    final results = <ShareResult>[];
    final words = caption.trim();
    for (final chat in chats) {
      try {
        final uploads = [
          for (final file in files)
            PendingUpload(
              id: 'share${_seq++}',
              file: file,
              uploaded: plain[file.path],
            ),
        ];
        final failed = await sender.sendTray(
          uploads,
          chat.convId,
          words: words,
        );
        if (failed > 0) {
          final bad = uploads.firstWhere((u) => u.isFailed.value);
          results.add(
            ShareResult(
              chat,
              problem: bad.error.value ?? 'Could not be shared.',
              isRetryable: bad.canRetry.value,
            ),
          );
          continue;
        }
        for (final u in uploads) {
          if (!u.isEncrypted && u.uploaded != null) {
            plain[u.file.path] = u.uploaded!;
          }
        }
        results.add(ShareResult(chat));
      } on AttachmentException catch (e) {
        results.add(
          ShareResult(chat, problem: e.message, isRetryable: e.isRetryable),
        );
      } catch (e, st) {
        AppLog.e('share_repository', e, st);
        results.add(ShareResult(chat, problem: 'Could not be shared.'));
      }
    }
    return results;
  }
}
