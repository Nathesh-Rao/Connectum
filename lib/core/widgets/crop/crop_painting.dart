import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'crop_geometry.dart';

/// The one drawing of the picture used by the screen and by the export, so
/// what is shown is what is saved.
class CropPainting {
  CropPainting._();

  /// Draws [image] for [transform] with the origin at the stage centre.
  /// [imageSize] is the size [transform] counts in; [image] may be a bigger
  /// or smaller copy of the same picture.
  static void paintImage(
    Canvas canvas,
    ui.Image image,
    CropTransform transform,
    Size imageSize,
  ) {
    canvas.save();
    canvas.translate(transform.translation.dx, transform.translation.dy);
    canvas.rotate(transform.rotation);
    canvas.scale(transform.scale * imageSize.width / image.width);
    canvas.translate(-image.width / 2, -image.height / 2);
    canvas.drawImage(
      image,
      Offset.zero,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..isAntiAlias = true,
    );
    canvas.restore();
  }
}
