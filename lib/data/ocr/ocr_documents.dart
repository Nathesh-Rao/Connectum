import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/log/log.dart';
import '../../core/utils/jpeg_encoder.dart';
import '../repositories/ocr_repository.dart';

enum OcrSource { camera, gallery, file }

enum OcrPickProblem {
  cameraDenied,
  photosDenied,
  unavailable,
  unreadable,
  empty,
  tooLarge,
}

class OcrPickException implements Exception {
  const OcrPickException(this.problem);

  final OcrPickProblem problem;

  @override
  String toString() => 'OcrPickException(${problem.name})';
}

/// A document in memory, ready to be read. It is never written anywhere.
class OcrDocument {
  const OcrDocument(this.bytes, this.mime);

  final Uint8List bytes;
  final String mime;
}

/// Takes a document from the camera, the gallery or the files, into memory,
/// and deletes the copy the picker made at once.
class OcrDocuments {
  OcrDocuments({
    ImagePicker? images,
    Future<List<String>> Function()? tempRoots,
  }) : _images = images ?? ImagePicker(),
       _tempRoots = tempRoots ?? _appTempRoots;

  static const fileExtensions = [
    'pdf',
    'jpg',
    'jpeg',
    'png',
    'webp',
    'bmp',
    'tif',
    'tiff',
  ];

  /// What the reader takes of the pictures; another kind (HEIC) is turned
  /// into JPEG.
  static const _readable = {
    'image/jpeg',
    'image/png',
    'image/webp',
    'image/bmp',
    'image/tiff',
  };

  /// A photo over the server's limit is made smaller, to this.
  static const longSide = 2400;
  static const quality = 85;

  final ImagePicker _images;
  final Future<List<String>> Function() _tempRoots;

  /// Null when the person backed out. Throws [OcrPickException].
  Future<OcrDocument?> pick(OcrSource source) async {
    final String? path;
    try {
      path = source == OcrSource.file
          ? (await FilePicker.pickFile(
              type: FileType.custom,
              allowedExtensions: fileExtensions,
            ))?.path
          : (await _images.pickImage(
              source: source == OcrSource.camera
                  ? ImageSource.camera
                  : ImageSource.gallery,
              requestFullMetadata: false,
            ))?.path;
    } on PlatformException catch (e) {
      AppLog.w('ocr', 'pick failed: ${e.code}');
      if (e.code == 'multiple_request') return null;
      throw OcrPickException(problemOf(e.code));
    } catch (e) {
      AppLog.w('ocr', 'pick failed: ${e.runtimeType}');
      throw const OcrPickException(OcrPickProblem.unavailable);
    }
    if (path == null) return null;
    return take(path, isPhoto: source != OcrSource.file);
  }

  static OcrPickProblem problemOf(String code) => switch (code) {
    'camera_access_denied' ||
    'camera_access_restricted' => OcrPickProblem.cameraDenied,
    'photo_access_denied' ||
    'photo_access_restricted' => OcrPickProblem.photosDenied,
    'invalid_image' => OcrPickProblem.unreadable,
    _ => OcrPickProblem.unavailable,
  };

  /// The picked file in memory; its temporary copy is gone when this ends.
  Future<OcrDocument> take(String path, {required bool isPhoto}) async {
    try {
      final file = File(path);
      final length = await file.length();
      if (length == 0) throw const OcrPickException(OcrPickProblem.empty);
      final head = await file.openRead(0, 16).expand((b) => b).toList();
      final mime = lookupMimeType(path, headerBytes: head) ?? '';
      final isTooLarge = length > OcrRepository.maxBytes;
      if (isPhoto && (isTooLarge || !_readable.contains(mime))) {
        return OcrDocument(
          await shrink(await file.readAsBytes()),
          'image/jpeg',
        );
      }
      if (isTooLarge) throw const OcrPickException(OcrPickProblem.tooLarge);
      return OcrDocument(
        await file.readAsBytes(),
        mime.isEmpty ? 'application/octet-stream' : mime,
      );
    } on OcrPickException {
      rethrow;
    } catch (e) {
      AppLog.w('ocr', 'document unreadable: ${e.runtimeType}');
      throw const OcrPickException(OcrPickProblem.unreadable);
    } finally {
      await discard(path);
    }
  }

  /// A picture as a JPEG with a long side of at most [longSide].
  static Future<Uint8List> shrink(Uint8List bytes) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        final scale = math.min(1.0, longSide / math.max(width, height));
        return ui.TargetImageSize(
          width: math.max(1, (width * scale).round()),
          height: math.max(1, (height * scale).round()),
        );
      },
    );
    try {
      final image = (await codec.getNextFrame()).image;
      try {
        final pixels = await image.toByteData();
        if (pixels == null) {
          throw const OcrPickException(OcrPickProblem.unreadable);
        }
        return await JpegEncoder.encodeInBackground(
          pixels.buffer.asUint8List(),
          image.width,
          image.height,
          quality: quality,
        );
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  static Future<List<String>> _appTempRoots() async => [
    Directory.systemTemp.path,
    (await getTemporaryDirectory()).path,
    (await getApplicationCacheDirectory()).path,
  ];

  /// Deletes the file only when it is a copy in the app's own temporary or
  /// cache folders: never the person's own file.
  Future<void> discard(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return;
      final real = await file.resolveSymbolicLinks();
      for (final root in await _tempRoots()) {
        final folder = Directory(root);
        if (!await folder.exists()) continue;
        if (p.isWithin(await folder.resolveSymbolicLinks(), real)) {
          await file.delete();
          return;
        }
      }
    } catch (e) {
      AppLog.w('ocr', 'temporary copy not deleted: ${e.runtimeType}');
    }
  }
}
