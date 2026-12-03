import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Captures the studio frame as a PNG and hands it to the system share sheet.
class StudioExporter {
  StudioExporter._();

  /// The PNG of the [RepaintBoundary] under [key], [pixelRatio] times its
  /// logical size. Waits for the current frame (and the entrance animations
  /// the real widgets still play once) before it reads the pixels.
  static Future<Uint8List> capturePng(
    GlobalKey key,
    double pixelRatio, {
    Duration settle = const Duration(milliseconds: 400),
  }) async {
    await Future<void>.delayed(settle);
    // Wait for a frame only when one is pending; with none scheduled the
    // screen is already drawn and nothing would ever complete the wait.
    if (WidgetsBinding.instance.hasScheduledFrame) {
      await WidgetsBinding.instance.endOfFrame;
    }
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderRepaintBoundary) {
      throw StateError('The frame is not on screen');
    }
    final image = await box.toImage(pixelRatio: pixelRatio);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('The frame could not be encoded');
      return data.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  /// "chat_group_iphone69.png".
  static String fileName(String sceneId, String presetId) =>
      '${sceneId}_$presetId.png';

  static Future<File> saveTemp(Uint8List bytes, String name) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  static Future<void> share(File file) => SharePlus.instance.share(
    ShareParams(files: [XFile(file.path, mimeType: 'image/png')]),
  );
}
