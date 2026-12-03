import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'package:connectum/core/theme/theme.dart';

/// Pictures made in code: soft gradients with a sun and hills, tinted from
/// the app's own tones. No photo, no asset, nothing real in a screenshot.
class StudioArt {
  StudioArt._();

  static const _tones = [
    AppTones.blue,
    AppTones.teal,
    AppTones.violet,
    AppTones.indigo,
    AppTones.green,
    AppTones.slate,
  ];

  static AppTone toneOf(int seed) => _tones[seed % _tones.length];

  /// Paints picture [seed] into [rect].
  static void paint(Canvas canvas, Rect rect, int seed) {
    final tone = toneOf(seed);
    final rnd = math.Random(seed * 7919 + 13);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, [
          tone.tintStrong,
          tone.solid,
        ]),
    );
    final sun = Offset(
      rect.left + rect.width * (0.25 + rnd.nextDouble() * 0.5),
      rect.top + rect.height * (0.22 + rnd.nextDouble() * 0.2),
    );
    canvas.drawCircle(
      sun,
      rect.shortestSide * (0.12 + rnd.nextDouble() * 0.08),
      Paint()..color = AppColors.white.withValues(alpha: 0.75),
    );
    for (var layer = 0; layer < 3; layer++) {
      final base = rect.top + rect.height * (0.55 + layer * 0.13);
      final path = Path()..moveTo(rect.left, rect.bottom);
      path.lineTo(rect.left, base);
      final wave = rect.height * (0.05 + rnd.nextDouble() * 0.06);
      final phase = rnd.nextDouble() * math.pi * 2;
      for (var i = 0; i <= 24; i++) {
        final t = i / 24;
        path.lineTo(
          rect.left + rect.width * t,
          base + math.sin(t * math.pi * 2 + phase + layer) * wave,
        );
      }
      path
        ..lineTo(rect.right, rect.bottom)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = tone.strong.withValues(alpha: 0.28 + layer * 0.22),
      );
    }
  }

  /// A PNG of picture [seed], for the places that need a file (the tray reads
  /// its thumbnails from a path). Cached in the temp folder.
  static Future<String> file(
    int seed, {
    int width = 360,
    int height = 360,
  }) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/studio_art_${seed}_${width}x$height.png');
    if (await f.exists()) return f.path;
    final recorder = ui.PictureRecorder();
    final rect = Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
    paint(Canvas(recorder, rect), rect, seed);
    final image = await recorder.endRecording().toImage(width, height);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data != null) {
        await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
      }
    } finally {
      image.dispose();
    }
    return f.path;
  }
}

/// Picture [seed] as a widget that fills its box.
class StudioPicture extends StatelessWidget {
  const StudioPicture({super.key, required this.seed});

  final int seed;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _ArtPainter(seed), child: const SizedBox.expand());
}

class _ArtPainter extends CustomPainter {
  const _ArtPainter(this.seed);

  final int seed;

  @override
  void paint(Canvas canvas, Size size) =>
      StudioArt.paint(canvas, Offset.zero & size, seed);

  @override
  bool shouldRepaint(_ArtPainter old) => old.seed != seed;
}
