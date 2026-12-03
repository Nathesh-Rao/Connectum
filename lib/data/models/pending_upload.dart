import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/painting.dart';
import 'package:get/get.dart';

import '../../core/log/log.dart';
import '../e2e/e2e_models.dart';
import '../repositories/attachment_repository.dart';

/// A photo or document in the tray above the message box (or a file being
/// shared): its local file until the message is sent, then its upload. Not
/// stored; it lives with the conversation screen.
class PendingUpload {
  PendingUpload({
    required this.id,
    required PickedAttachment file,
    this.replyTo,
    this.uploaded,
  }) : _file = Rx<PickedAttachment>(file);

  final String id;
  final String? replyTo;

  final Rx<PickedAttachment> _file;

  /// The file that goes up: the picked one, or the edited copy that replaced
  /// it. Reading it inside an `Obx` follows the edit.
  PickedAttachment get file => _file.value;

  /// The picked file while [file] is an edited copy of it; null when the
  /// photo was never edited. Kept so the edit can be undone.
  PickedAttachment? get original => _original;
  PickedAttachment? _original;

  bool get isEdited => _original != null;

  /// Set once the server has the file, so a retry after a failed send does not
  /// upload it again.
  UploadedFile? uploaded;

  /// The key and iv of the encrypted blob made for this file. Set once, then
  /// kept for every retry, so the blob that was uploaded stays openable.
  /// Null for a plain upload.
  String? e2eKey;
  String? e2eIv;

  /// The encrypted blob until the server has it (the same blob on a retry of
  /// a failed upload; dropped after).
  E2eEncryptedFile? sealed;

  bool get isEncrypted => e2eKey != null;

  /// Puts the edited copy [edited] in place of the file. The picked file is
  /// kept (the first time) so the edit can be undone; an earlier edited copy
  /// is deleted. Whatever was uploaded or sealed of the old file is dropped,
  /// because the file is another one now.
  void replaceWith(PickedAttachment edited) {
    final previous = _file.value;
    if (_original == null) {
      _original = previous;
    } else {
      _deleteFile(previous);
    }
    _forgetUpload();
    _evict(previous);
    _file.value = edited;
  }

  /// Back to the picked file; the edited copy is deleted. False when there
  /// was no edit.
  bool restoreOriginal() {
    final original = _original;
    if (original == null) return false;
    final edited = _file.value;
    _original = null;
    _forgetUpload();
    _evict(edited);
    _file.value = original;
    _deleteFile(edited);
    return true;
  }

  /// Deletes the files this item made or kept for an edit: the edited copy
  /// and the picked file it came from. Does nothing for an unedited item.
  void deleteEditFiles() {
    final original = _original;
    if (original == null) return;
    _deleteFile(_file.value);
    _deleteFile(original);
  }

  void _forgetUpload() {
    uploaded = null;
    e2eKey = null;
    e2eIv = null;
    sealed = null;
    isReady.value = false;
    isFailed.value = false;
    error.value = null;
    progress.value = 0;
  }

  static void _evict(PickedAttachment file) =>
      FileImage(File(file.path)).evict();

  static void _deleteFile(PickedAttachment file) {
    fireAndLog('pending_upload', () async {
      final f = File(file.path);
      if (await f.exists()) await f.delete();
    });
  }

  CancelToken cancel = CancelToken();
  final progress = 0.0.obs;

  /// The state a tray item shows: waiting (none of these), uploading, ready
  /// (the server holds it) or failed with [error].
  final isUploading = false.obs;
  final isReady = false.obs;
  final isFailed = false.obs;
  final error = RxnString();
  final canRetry = true.obs;
}
