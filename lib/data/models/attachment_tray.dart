import 'dart:math' as math;

import 'package:get/get.dart';

import '../repositories/attachment_repository.dart';
import 'pending_upload.dart';
import 'photo_edit_result.dart';

/// The files picked for the message being written (the tray above the box):
/// at most [maxFiles] and [maxTotalBytes] in all, each within its kind's
/// limit (docs/Connectum_Combined_Chat_and_Form_Edit_Delete_for_the_mobile_team.md,
/// 1.3). Nothing is uploaded here; the files are the local ones until send.
class AttachmentTray {
  static const maxFiles = 10;
  static const maxTotalBytes = 100 * 1024 * 1024;

  static const busyNotice = 'Wait until the files are sent, then add more.';

  final items = <PendingUpload>[].obs;

  /// True from the press of send until every file is uploaded and the
  /// message is queued, or one failed: no adding and no removing meanwhile.
  final isSending = false.obs;
  int _seq = 0;

  bool get isEmpty => items.isEmpty;
  bool get isNotEmpty => items.isNotEmpty;

  /// How many more files fit (what a picker may be allowed to return).
  int get remaining => (maxFiles - items.length).clamp(0, maxFiles);
  bool get isFull => remaining == 0;

  static const fullNotice = 'Up to $maxFiles files go in one message.';

  int get totalBytes => items.fold(0, (n, u) => n + u.file.bytes);

  /// Adds what fits and returns the one sentence about what did not (null
  /// when everything went in). [refused] are files the picker already
  /// refused. Never silent, never more than one sentence.
  String? add(
    Iterable<PickedAttachment> files, {
    Iterable<AttachRefusal> refused = const [],
    String? replyTo,
  }) {
    if (isSending.value) return busyNotice;
    final out = <AttachRefusal>[...refused];
    var total = totalBytes;
    final seen = {for (final u in items) _keyOf(u.file)};
    for (final file in files) {
      final String? reason;
      if (file.bytes == 0) {
        reason = 'is empty';
      } else if (items.length >= maxFiles) {
        reason = 'was not added: at most $maxFiles files go in one message';
      } else if (file.bytes > AttachmentRepository.limitOf(file.kind)) {
        reason = _tooBigReason(file.kind);
      } else if (seen.contains(_keyOf(file))) {
        reason = 'is already added';
      } else if (total + file.bytes > maxTotalBytes) {
        reason = _totalReason;
      } else {
        reason = null;
      }
      if (reason != null) {
        out.add(AttachRefusal(file.name, reason));
        continue;
      }
      seen.add(_keyOf(file));
      total += file.bytes;
      items.add(PendingUpload(id: 'u${_seq++}', file: file, replyTo: replyTo));
    }
    return refusedText(out);
  }

  /// Takes one file out. False (and nothing changes) while sending.
  bool remove(PendingUpload upload) {
    if (isSending.value || !items.contains(upload)) return false;
    upload.cancel.cancel();
    items.remove(upload);
    upload.deleteEditFiles();
    return true;
  }

  static const editBusyNotice = 'Wait until this photo is uploaded to edit it.';

  /// True when [upload] is a photo in the tray that nothing is sending now:
  /// a photo that is on its way cannot be edited.
  bool canEdit(PendingUpload upload) =>
      upload.file.isImage &&
      items.contains(upload) &&
      !isSending.value &&
      !upload.isUploading.value;

  /// How many bytes [upload]'s file may be after an edit: its kind's limit,
  /// and what is left of the message's total once the others are counted.
  int editLimitFor(PendingUpload upload) {
    final others = totalBytes - upload.file.bytes;
    return math.min(
      AttachmentRepository.limitOf(upload.file.kind),
      maxTotalBytes - others,
    );
  }

  /// The sentence for an edited copy of [bytes] that does not fit, or null
  /// when it does: the same words as when adding a file.
  String? editRefusal(PendingUpload upload, String name, int bytes) {
    final String reason;
    if (bytes > AttachmentRepository.limitOf(upload.file.kind)) {
      reason = _tooBigReason(upload.file.kind);
    } else if (bytes > editLimitFor(upload)) {
      reason = _totalReason;
    } else {
      return null;
    }
    return refusedText([AttachRefusal(name, reason)]);
  }

  /// Puts the edit's result in place of [upload]'s file ([result] restores
  /// the picked file instead). Returns the sentence about why it was refused
  /// (nothing changes then), or null when it went in. The order of the tray
  /// is kept.
  String? applyEdit(PendingUpload upload, PhotoEditResult result) {
    if (isSending.value) return busyNotice;
    if (!canEdit(upload)) return editBusyNotice;
    final edited = result.file;
    if (edited == null) {
      final original = upload.original;
      if (original == null) return null;
      final refusal = _restoreRefusal(upload, original);
      if (refusal != null) return refusal;
      upload.restoreOriginal();
      return null;
    }
    final refusal = editRefusal(upload, edited.name, edited.bytes);
    if (refusal != null) return refusal;
    upload.replaceWith(edited);
    return null;
  }

  String? _restoreRefusal(PendingUpload upload, PickedAttachment original) {
    final others = totalBytes - upload.file.bytes;
    if (others + original.bytes > maxTotalBytes) {
      return refusedText([AttachRefusal(original.name, _totalReason)]);
    }
    return null;
  }

  static String _tooBigReason(String kind) =>
      'is too big (at most ${AttachmentRepository.limitText(kind)} for this kind of file)';

  static final _totalReason =
      'was not added: one message carries at most ${maxTotalBytes ~/ (1024 * 1024)} MB in all';

  /// Moves the file at [from] to [to] (the new place in the list). The order
  /// is the order of the tags in the message. False while sending.
  bool move(int from, int to) {
    if (isSending.value ||
        from < 0 ||
        from >= items.length ||
        to < 0 ||
        to >= items.length ||
        from == to) {
      return false;
    }
    items.insert(to, items.removeAt(from));
    return true;
  }

  /// Empties the tray (after a send, or when the conversation changes) and
  /// stops any upload still running.
  void clear() {
    for (final u in items) {
      u.cancel.cancel();
      u.deleteEditFiles();
    }
    items.clear();
    isSending.value = false;
  }

  static const changedConversation =
      'Attachments were removed because you changed conversation.';

  /// The person leaves this conversation: the files were chosen for it, so
  /// they go. Returns what to tell them, or null when the tray was empty.
  String? leave() {
    if (isEmpty) return null;
    clear();
    return changedConversation;
  }

  static String _keyOf(PickedAttachment f) =>
      '${f.name}|${f.bytes}|${f.modifiedMs}';

  /// `"x.pdf" is too big (...), and 2 more were not added.` Null when [refused]
  /// is empty.
  static String? refusedText(List<AttachRefusal> refused) {
    if (refused.isEmpty) return null;
    final first = '"${refused.first.name}" ${refused.first.reason}';
    return refused.length == 1
        ? '$first.'
        : '$first, and ${refused.length - 1} more were not added.';
  }
}
