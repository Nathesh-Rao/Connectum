import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'crop_geometry.dart';
import 'crop_painting.dart';

/// Cuts the part under the outline out of the full-quality picture.
class CropExporter {
  CropExporter._();

  /// Draws [source] (the original, any size) with [transform] into a
  /// canvas [outputWidth] wide and as tall as the outline, on [background]
  /// (a see-through picture has no see-through result), and encodes it as
  /// PNG. The encode runs on the engine's own thread; the UI thread only
  /// records the drawing.
  ///
  /// The result is drawn fresh from pixels, so nothing of the original file
  /// travels with it: no EXIF, no position, no camera name. Flutter can only
  /// encode PNG without a package.
  static Future<Uint8List> render({
    required ui.Image source,
    required CropTransform transform,
    required CropGeometry geometry,
    required int outputWidth,
    required ui.Color background,
  }) async {
    final image = await _draw(
      source,
      transform,
      geometry,
      outputWidth,
      background,
    );
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw StateError('The picture could not be encoded.');
      }
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  }

  /// The same drawing as [render], handed back as raw RGBA pixels for an
  /// encoder of the caller's choice. [outputWidth] wide, as tall as the
  /// outline.
  static Future<CropPixels> renderPixels({
    required ui.Image source,
    required CropTransform transform,
    required CropGeometry geometry,
    required int outputWidth,
    required ui.Color background,
  }) async {
    final image = await _draw(
      source,
      transform,
      geometry,
      outputWidth,
      background,
    );
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) {
        throw StateError('The picture could not be read.');
      }
      return CropPixels(
        image.width,
        image.height,
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  }

  static Future<ui.Image> _draw(
    ui.Image source,
    CropTransform transform,
    CropGeometry geometry,
    int outputWidth,
    ui.Color background,
  ) async {
    final k = outputWidth / geometry.shapeSize.width;
    final width = outputWidth;
    final height = (geometry.shapeSize.height * k).round().clamp(1, 1 << 14);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      Paint()..color = background,
    );
    canvas.translate(width / 2, height / 2);
    canvas.scale(k);
    CropPainting.paintImage(canvas, source, transform, geometry.imageSize);
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    picture.dispose();
    return image;
  }
}

/// Raw RGBA pixels (four bytes each, row after row).
class CropPixels {
  const CropPixels(this.width, this.height, this.rgba);

  final int width;
  final int height;
  final Uint8List rgba;
}
