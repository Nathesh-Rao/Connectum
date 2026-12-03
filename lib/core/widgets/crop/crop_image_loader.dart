import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// A decoded picture and how much bigger the original is.
class CropImage {
  const CropImage(this.image, this.sourceRatio);

  final ui.Image image;

  /// Pixels of the original per pixel of [image] along the long side.
  final double sourceRatio;

  ui.Size get size => ui.Size(image.width.toDouble(), image.height.toDouble());
}

class CropImageLoader {
  CropImageLoader._();

  /// The longest side of the copy shown while cropping.
  static const previewSide = 2048;

  /// The longest side the original is decoded at for the export.
  static const sourceSide = 4096;

  /// Decodes [bytes] no larger than [maxSide] on the long edge, turned the
  /// way the file's orientation says (the engine's codec applies EXIF).
  /// Throws when the bytes are not a picture the engine can read.
  static Future<CropImage> decode(Uint8List bytes, int maxSide) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    var originalLong = 0;
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (w, h) {
        originalLong = math.max(w, h);
        if (originalLong <= maxSide) return ui.TargetImageSize();
        final ratio = maxSide / originalLong;
        return ui.TargetImageSize(
          width: (w * ratio).round().clamp(1, maxSide),
          height: (h * ratio).round().clamp(1, maxSide),
        );
      },
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    final long = math.max(frame.image.width, frame.image.height);
    return CropImage(frame.image, originalLong / long);
  }
}
