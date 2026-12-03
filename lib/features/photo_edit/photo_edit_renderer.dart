import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path/path.dart' as p;

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/repositories/repositories.dart';

/// An edited photo as JPEG bytes.
class EditedJpeg {
  const EditedJpeg(this.bytes, this.width, this.height, this.quality);

  final Uint8List bytes;
  final int width;
  final int height;
  final int quality;
}

/// Turns the crop on screen into the file that is sent: drawn fresh from the
/// original's pixels (so the file's turn is applied and nothing else of it
/// travels), at most [maxSide] on the long side, as a JPEG. The drawing is
/// recorded on the UI thread and rendered by the engine; the encode runs on
/// another isolate.
class PhotoEditRenderer {
  const PhotoEditRenderer();

  static const maxSide = 2560;

  /// The qualities tried, best first, until the file fits its limit.
  static const qualities = [85, 75, 65, 55, 45];

  /// The width of the result in pixels for the crop shown: the outline's
  /// size in the original's pixels, brought down to [maxSide] on the long
  /// side (never scaled up).
  static int outputWidth({
    required CropGeometry geometry,
    required CropTransform transform,
    required double sourceRatio,
    int maxSide = PhotoEditRenderer.maxSide,
  }) {
    final k = sourceRatio / transform.scale;
    final w = geometry.shapeSize.width * k;
    final h = geometry.shapeSize.height * k;
    final cap = math.min(1.0, maxSide / math.max(w, h));
    return math.max(1, (w * cap).round());
  }

  /// Renders [source] with [transform] and encodes it, trying the
  /// [qualities] in turn until the bytes are at most [maxBytes]. Null when
  /// even the lowest does not fit.
  Future<EditedJpeg?> render({
    required ui.Image source,
    required CropTransform transform,
    required CropGeometry geometry,
    required double sourceRatio,
    required int maxBytes,
  }) async {
    final pixels = await CropExporter.renderPixels(
      source: source,
      transform: transform,
      geometry: geometry,
      outputWidth: outputWidth(
        geometry: geometry,
        transform: transform,
        sourceRatio: sourceRatio,
      ),
      background: AppColors.white,
    );
    for (final q in qualities) {
      final bytes = await JpegEncoder.encodeInBackground(
        pixels.rgba,
        pixels.width,
        pixels.height,
        quality: q,
      );
      if (bytes.length <= maxBytes) {
        return EditedJpeg(bytes, pixels.width, pixels.height, q);
      }
    }
    return null;
  }

  /// The name of the edited copy: the picked name with a `.jpg` ending.
  static String nameOf(String name) {
    final base = p.basenameWithoutExtension(name);
    return '${base.isEmpty ? 'photo' : base}.jpg';
  }

  /// Writes [jpeg] to a new file in the temporary folder and describes it as
  /// a tray file named after [name].
  Future<PickedAttachment> save(EditedJpeg jpeg, String name) async {
    final dir = Directory(p.join(Directory.systemTemp.path, 'photo_edit'));
    await dir.create(recursive: true);
    final now = DateTime.now();
    final file = File(
      p.join(dir.path, 'edit_${now.microsecondsSinceEpoch}.jpg'),
    );
    await file.writeAsBytes(jpeg.bytes, flush: true);
    return PickedAttachment(
      kind: 'image',
      path: file.path,
      name: nameOf(name),
      mime: 'image/jpeg',
      bytes: jpeg.bytes.length,
      modifiedMs: now.millisecondsSinceEpoch,
    );
  }
}
