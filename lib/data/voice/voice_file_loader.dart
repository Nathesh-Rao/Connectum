import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../core/log/log.dart';
import '../../core/utils/attachment_tag.dart';
import '../../core/utils/voice_note.dart';
import '../../core/utils/voice_texts.dart';
import '../attachment_cache.dart';
import '../repositories/attachment_repository.dart';
import '../repositories/e2e_repository.dart';
import 'opus_caf.dart';

/// A file the player can open. [release] removes a copy made only for
/// playing (a decrypted or repackaged one).
class VoiceFile {
  const VoiceFile(this.path, {this.release});

  final String path;
  final Future<void> Function()? release;
}

/// Gets a voice message ready to play with the chat's own media cache rules: a
/// sealed one is cached as received and opened into a temporary copy, and on
/// iOS a WebM or Ogg recording is repackaged ([OpusCaf]).
class VoiceFileLoader {
  VoiceFileLoader(this._cache, this._e2e, {bool? isApple})
    : _isApple = isApple ?? Platform.isIOS;

  final AttachmentCache _cache;
  final E2eRepository _e2e;
  final bool _isApple;

  /// Whether the player of this phone needs [tag]'s file repackaged.
  static bool needsRepackage(AttachmentTag tag) {
    final type = VoiceNote.extensionOf(
      tag.type.isEmpty ? tag.url.replaceAll('.e2e', '') : tag.type,
    );
    return type == 'webm' || type == 'ogg';
  }

  /// Throws [AttachmentException] with the reason.
  Future<VoiceFile> load(
    AttachmentTag tag, {
    required void Function(double progress) onProgress,
    required CancelToken cancel,
  }) async {
    if (tag.isUnreadable || tag.resolvedUrl == null) {
      throw const AttachmentException(VoiceTexts.cantOpen, isRetryable: false);
    }
    final shouldRepackage = _isApple && needsRepackage(tag);
    if (!tag.isEncrypted) {
      var file = await _cache.cached(tag);
      file ??= await _cache.fetch(tag, onProgress: onProgress, cancel: cancel);
      await _cache.touch(file);
      if (!shouldRepackage) return VoiceFile(file.path);
      return _repackaged(await _read(file));
    }
    var blob = await _cache.readBlob(tag);
    if (blob == null) {
      await _cache.forget(tag);
      await _cache.fetch(tag, onProgress: onProgress, cancel: cancel);
      blob = await _cache.readBlob(tag);
    }
    if (blob == null) {
      await _cache.forget(tag);
      throw const AttachmentException(VoiceTexts.cantOpen);
    }
    final Uint8List plain;
    try {
      plain = await _e2e.decryptFile(blob, tag.e2eKey!, tag.e2eIv!);
    } catch (e, st) {
      AppLog.e('voice_file', e, st);
      await _cache.forget(tag);
      throw const AttachmentException(VoiceTexts.cantOpen);
    }
    if (shouldRepackage) return _repackaged(plain);
    return _temporary('voice.${VoiceNote.extensionOf(tag.type)}', plain);
  }

  Future<Uint8List> _read(File file) async {
    try {
      return await file.readAsBytes();
    } on FileSystemException {
      throw const AttachmentException(VoiceTexts.cantOpen);
    }
  }

  Future<VoiceFile> _repackaged(Uint8List bytes) async {
    final caf = await compute(OpusCaf.convert, bytes);
    if (caf == null) {
      throw const AttachmentException(VoiceTexts.cantPlay, isRetryable: false);
    }
    return _temporary('voice.caf', caf);
  }

  Future<VoiceFile> _temporary(String name, Uint8List bytes) async {
    final file = await _cache.writeDecrypted(name, bytes);
    if (file == null) throw const AttachmentException(VoiceTexts.cantOpen);
    return VoiceFile(file.path, release: () => _cache.dropDecrypted(file));
  }
}
