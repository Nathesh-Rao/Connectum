import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show Offset, Size;

import 'package:connectum/core/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// [w] x [h]: left half red, right half blue.
Future<ui.Image> _halves(int w, int h) async {
  final r = ui.PictureRecorder();
  final canvas = ui.Canvas(r);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, w / 2, h.toDouble()),
    ui.Paint()..color = const ui.Color(0xFFFF0000),
  );
  canvas.drawRect(
    ui.Rect.fromLTWH(w / 2, 0, w / 2, h.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF0000FF),
  );
  return r.endRecording().toImage(w, h);
}

class _Pixels {
  _Pixels(this.w, this.h, this.rgba);
  final int w, h;
  final Uint8List rgba;
  ui.Color at(int x, int y) {
    final i = (y * w + x) * 4;
    return ui.Color.fromARGB(rgba[i + 3], rgba[i], rgba[i + 1], rgba[i + 2]);
  }
}

Future<_Pixels> _decode(Uint8List png) async {
  final c = await CropImageLoader.decode(png, 4096);
  final data = await c.image.toByteData();
  return _Pixels(c.image.width, c.image.height, data!.buffer.asUint8List());
}

bool _isRed(ui.Color c) => c.r > 0.9 && c.g < 0.1 && c.b < 0.1;
bool _isBlue(ui.Color c) => c.b > 0.9 && c.g < 0.1 && c.r < 0.1;

CropGeometry _geo(Size image, CropShape shape, Size shapeSize) =>
    CropGeometry(imageSize: image, shape: shape, shapeSize: shapeSize);

void main() {
  testWidgets('the avatar export is a 512 square PNG cut from the full image', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final src = await _halves(1600, 800);
      // The on-screen copy is half the size; the export uses the original.
      final g = _geo(
        const Size(800, 400),
        const CropShape.circle(coversBounds: true),
        const Size(300, 300),
      );
      final png = await CropExporter.render(
        source: src,
        transform: g.fit,
        geometry: g,
        outputWidth: 512,
        background: const ui.Color(0xFFFFFFFF),
      );
      expect(png.sublist(0, 8), [
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
      ]);
      final px = await _decode(png);
      expect(px.w, 512);
      expect(px.h, 512);
      // The middle 400 px of the 800 x 400 picture: red to the left of the
      // seam, blue to the right.
      expect(_isRed(px.at(100, 256)), isTrue);
      expect(_isBlue(px.at(400, 256)), isTrue);
      // The seam is in the middle.
      expect(_isRed(px.at(254, 256)), isTrue);
      expect(_isBlue(px.at(258, 256)), isTrue);
      // No corner is empty (white ground): the square is all picture.
      for (final p in [(0, 0), (511, 0), (0, 511), (511, 511)]) {
        final c = px.at(p.$1, p.$2);
        expect(_isRed(c) || _isBlue(c), isTrue, reason: '$p is $c');
      }
    });
  });

  testWidgets('a turned and zoomed view exports with the corners covered', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final src = await _halves(800, 400);
      final g = _geo(
        const Size(800, 400),
        const CropShape.circle(coversBounds: true),
        const Size(300, 300),
      );
      for (final angle in [math.pi / 4, math.pi / 2, 0.3, -1.1]) {
        var t = g.clamp(CropTransform(scale: 0.1, rotation: angle));
        t = g.clamp(t.aroundFocal(const Offset(40, -30), 1.7));
        final png = await CropExporter.render(
          source: src,
          transform: t,
          geometry: g,
          outputWidth: 256,
          background: const ui.Color(0xFFFFFFFF),
        );
        final px = await _decode(png);
        expect([px.w, px.h], [256, 256]);
        for (final p in [(0, 0), (255, 0), (0, 255), (255, 255)]) {
          final c = px.at(p.$1, p.$2);
          expect(_isRed(c) || _isBlue(c), isTrue, reason: '$angle $p is $c');
        }
      }
    });
  });

  testWidgets('a quarter turn moves the halves round', (tester) async {
    await tester.runAsync(() async {
      final src = await _halves(800, 800);
      final g = _geo(
        const Size(800, 800),
        const CropShape.circle(coversBounds: true),
        const Size(300, 300),
      );
      final turned = g.clamp(g.fit.copyWith(rotation: math.pi / 2));
      final px = await _decode(
        await CropExporter.render(
          source: src,
          transform: turned,
          geometry: g,
          outputWidth: 200,
          background: const ui.Color(0xFFFFFFFF),
        ),
      );
      // Turned clockwise: the left (red) half is now on top.
      expect(_isRed(px.at(100, 20)), isTrue);
      expect(_isBlue(px.at(100, 180)), isTrue);
    });
  });

  testWidgets('a rectangle outline exports at its own shape', (tester) async {
    await tester.runAsync(() async {
      final src = await _halves(800, 400);
      final g = _geo(
        const Size(800, 400),
        const CropShape.rect(aspect: 4 / 3),
        const Size(320, 240),
      );
      final png = await CropExporter.render(
        source: src,
        transform: g.fit,
        geometry: g,
        outputWidth: 400,
        background: const ui.Color(0xFFFFFFFF),
      );
      final px = await _decode(png);
      expect([px.w, px.h], [400, 300]);
    });
  });

  testWidgets('a see-through picture gets a white ground', (tester) async {
    await tester.runAsync(() async {
      final r = ui.PictureRecorder();
      ui.Canvas(r); // nothing drawn: fully transparent
      final src = await r.endRecording().toImage(100, 100);
      final g = _geo(
        const Size(100, 100),
        const CropShape.circle(coversBounds: true),
        const Size(100, 100),
      );
      final px = await _decode(
        await CropExporter.render(
          source: src,
          transform: g.fit,
          geometry: g,
          outputWidth: 64,
          background: const ui.Color(0xFFFFFFFF),
        ),
      );
      expect(px.at(32, 32), const ui.Color(0xFFFFFFFF));
    });
  });
}
