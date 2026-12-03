import 'dart:typed_data';
import 'dart:ui' as ui;

import '../../core/log/app_log.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/jpeg_encoder.dart';
import '../../core/widgets/crop/crop_image_loader.dart';
import 'profile_photo_picker.dart';

/// Makes a chosen photo safe for the crop screen: readable, no larger than
/// [maxSide], and PNG, JPEG, GIF or WebP.
class ProfilePhotoPreparer {
  ProfilePhotoPreparer._();

  static const maxSide = 2048;

  /// A photo larger than this is encoded again even when it is small enough
  /// in pixels.
  static const maxBytes = 8 * 1024 * 1024;

  static const _quality = 90;

  /// [bytes] themselves when they already fit, otherwise an upright JPEG made
  /// by the engine's codec (which reads HEIC on iOS). Throws
  /// [PhotoPickException] for anything it cannot read.
  static Future<Uint8List> prepare(Uint8List bytes) async {
    if (bytes.isEmpty) throw PhotoPickException.unusable;
    CropImage? decoded;
    try {
      decoded = await CropImageLoader.decode(bytes, maxSide);
      final fits =
          decoded.sourceRatio <= 1 &&
          bytes.length <= maxBytes &&
          _isAccepted(bytes);
      return fits ? bytes : await _toJpeg(decoded.image);
    } catch (e) {
      AppLog.w('profile_photo', 'prepare failed: ${e.runtimeType}');
      throw PhotoPickException.unusable;
    } finally {
      decoded?.image.dispose();
    }
  }

  /// JPEG has no transparency: the picture is laid on white first.
  static Future<Uint8List> _toJpeg(ui.Image image) async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..drawColor(AppColors.white, ui.BlendMode.src)
      ..drawImage(image, ui.Offset.zero, ui.Paint());
    final picture = recorder.endRecording();
    ui.Image? flat;
    try {
      flat = await picture.toImage(image.width, image.height);
      final data = await flat.toByteData();
      if (data == null) throw PhotoPickException.unusable;
      return await JpegEncoder.encodeInBackground(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flat.width,
        flat.height,
        quality: _quality,
      );
    } finally {
      flat?.dispose();
      picture.dispose();
    }
  }

  static bool _isAccepted(Uint8List b) {
    bool has(List<int> magic, [int at = 0]) {
      if (b.length < at + magic.length) return false;
      for (var i = 0; i < magic.length; i++) {
        if (b[at + i] != magic[i]) return false;
      }
      return true;
    }

    return has([0x89, 0x50, 0x4E, 0x47]) ||
        has([0xFF, 0xD8, 0xFF]) ||
        has([0x47, 0x49, 0x46, 0x38]) ||
        (has([0x52, 0x49, 0x46, 0x46]) && has([0x57, 0x45, 0x42, 0x50], 8));
  }
}
