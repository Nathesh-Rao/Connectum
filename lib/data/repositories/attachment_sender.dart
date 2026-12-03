import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import 'attachment_repository.dart';
import 'e2e_repository.dart';
import 'message_repository.dart';

/// The one way a file goes into a chat: ask the policy how it must travel,
/// seal it first when the thread is encrypted, upload it, then send the tag
/// through the outbox like any message. The conversation screen and
/// "Share to Connectum" both use it.
class AttachmentSender {
  AttachmentSender({
    required this.messages,
    required this.attachments,
    required this.e2e,
  });

  final MessageRepository messages;
  final AttachmentRepository attachments;
  final E2eRepository e2e;

  /// Makes sure the server holds [upload]'s file in the form [convId] needs.
  /// The thread is asked again every time: a blob made for another answer
  /// (plain for an encrypted thread, or the reverse) is dropped, never sent.
  Future<void> uploadFor(
    PendingUpload upload,
    String convId, {
    AttachMode? knownMode,
  }) async {
    final mode = knownMode ?? await messages.attachMode(convId);
    if (mode == null) throw AttachmentException(messages.lastBlock);
    final isSealed = mode == AttachMode.encrypted;
    if (upload.isEncrypted != isSealed) {
      upload.uploaded = null;
      upload.e2eKey = null;
      upload.e2eIv = null;
      upload.sealed = null;
    }
    if (upload.uploaded != null) return;
    if (!isSealed) {
      upload.uploaded = await attachments.upload(
        upload.file,
        onProgress: (p) => upload.progress.value = p,
        cancel: upload.cancel,
      );
      return;
    }
    attachments.checkBlobSize(upload.file);
    var sealed = upload.sealed;
    if (sealed == null) {
      final bytes = await attachments.readBytes(upload.file);
      try {
        sealed = await e2e.encryptFile(bytes);
      } catch (e, st) {
        AppLog.e('attachment_sender', e, st);
        throw const AttachmentException(
          "That file couldn't be encrypted. Try again.",
        );
      }
      upload.sealed = sealed;
      upload.e2eKey = sealed.key;
      upload.e2eIv = sealed.iv;
    }
    upload.uploaded = await attachments.uploadBlob(
      Uint8List.fromList(sealed.ciphertext),
      onProgress: (p) => upload.progress.value = p,
      cancel: upload.cancel,
      isImage: upload.file.isImage,
    );
    upload.sealed = null;
  }

  /// The tag of an uploaded [upload].
  static AttachmentTag tagOf(PendingUpload upload) => AttachmentTag(
    kind: upload.file.kind,
    name: upload.file.name,
    size: AttachmentTag.sizeText(upload.file.bytes),
    url: upload.uploaded!.url,
    type: upload.file.mime,
    e2eKey: upload.e2eKey,
    e2eIv: upload.e2eIv,
  );

  /// How many files go up at the same time (the web's `PARALLEL`).
  static const parallel = 3;

  /// "2 files could not be uploaded. Try again, or remove them; nothing was
  /// sent."
  static String failedText(int n) =>
      '${n == 1 ? '1 file' : '$n files'} could not be uploaded. Try again, or remove ${n == 1 ? 'it' : 'them'}; nothing was sent.';

  /// The tray as ONE message. Every file that is not on the server yet (in
  /// the form [convId] needs) is uploaded, [parallel] at a time, strictly: no
  /// data-url fallback. Only when every upload worked is the message queued
  /// (the [words] and one tag per file, in order). Returns how many files
  /// failed; above 0 nothing was sent and each failed item keeps its reason.
  /// Throws [AttachmentException] when the chat refuses files or the message
  /// cannot be built.
  Future<int> sendTray(
    List<PendingUpload> items,
    String convId, {
    String words = '',
    String? replyTo,
  }) async {
    if (items.isEmpty) return 0;
    final mode = await messages.attachMode(convId);
    if (mode == null) throw AttachmentException(messages.lastBlock);
    final list = List<PendingUpload>.of(items);
    var next = 0;
    Future<void> worker() async {
      while (next < list.length) {
        await _uploadOne(list[next++], convId, mode);
      }
    }

    await Future.wait([
      for (var i = 0; i < math.min(parallel, list.length); i++) worker(),
    ]);
    final failed = list.where((u) => u.isFailed.value).length;
    if (failed > 0) return failed;
    final result = await messages.sendAttachments(convId, words, [
      for (final u in list) tagOf(u),
    ], replyTo: replyTo);
    switch (result) {
      case SendResult.queued:
        return 0;
      case SendResult.blocked:
        throw AttachmentException(messages.lastBlock);
      case SendResult.tooLong:
        throw const AttachmentException(MessageRepository.messageTooLong);
      case SendResult.invalid:
      case SendResult.noSession:
        throw const AttachmentException("That message couldn't be sent.");
    }
  }

  Future<void> _uploadOne(
    PendingUpload upload,
    String convId,
    AttachMode mode,
  ) async {
    final isSealed = mode == AttachMode.encrypted;
    if (upload.uploaded == null || upload.isEncrypted != isSealed) {
      upload.isReady.value = false;
      upload.progress.value = 0;
    }
    upload.isFailed.value = false;
    upload.error.value = null;
    upload.canRetry.value = true;
    upload.isUploading.value = true;
    upload.cancel = CancelToken();
    try {
      await uploadFor(upload, convId, knownMode: mode);
      upload.progress.value = 1;
      upload.isReady.value = true;
    } on AttachmentException catch (e) {
      upload.isFailed.value = true;
      upload.error.value = e.message;
      upload.canRetry.value = e.isRetryable;
    } catch (e, st) {
      AppLog.e('attachment_sender', e, st);
      upload.isFailed.value = true;
      upload.error.value =
          "That ${upload.file.isImage ? 'photo' : 'file'} couldn't be uploaded. Try again.";
    } finally {
      upload.isUploading.value = false;
    }
  }

  /// Uploads, then queues the tag message in [convId]. Throws
  /// [AttachmentException] when the file cannot go there.
  Future<void> send(PendingUpload upload, String convId) async {
    await uploadFor(upload, convId);
    upload.progress.value = 1;
    final result = await messages.sendAttachment(
      convId,
      tagOf(upload),
      replyTo: upload.replyTo,
    );
    switch (result) {
      case SendResult.queued:
        return;
      case SendResult.blocked:
        throw AttachmentException(messages.lastBlock);
      case SendResult.tooLong:
      case SendResult.invalid:
      case SendResult.noSession:
        throw AttachmentException(
          "That ${upload.file.isImage ? 'photo' : 'file'} couldn't be sent.",
        );
    }
  }
}
