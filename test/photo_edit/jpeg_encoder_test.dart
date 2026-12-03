import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:connectum/core/utils/utils.dart';
import 'package:flutter_test/flutter_test.dart';

/// A [w] x [h] picture: red left half, blue right half, a vertical ramp of
/// green.
Uint8List _pixels(int w, int h) {
  final out = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      out[i] = x < w ~/ 2 ? 230 : 20;
      out[i + 1] = (y * 255 ~/ (h - 1)).clamp(0, 255);
      out[i + 2] = x < w ~/ 2 ? 20 : 230;
      out[i + 3] = 255;
    }
  }
  return out;
}

Future<({int w, int h, Uint8List rgba})> _decode(Uint8List jpeg) async {
  final codec = await ui.instantiateImageCodec(jpeg);
  final frame = await codec.getNextFrame();
  final data = await frame.image.toByteData();
  return (
    w: frame.image.width,
    h: frame.image.height,
    rgba: data!.buffer.asUint8List(),
  );
}

void main() {
  test('the Huffman tables hold as many values as their counts say', () {
    final sizes = JpegEncoder.tableSizes;
    expect(sizes[0], sizes[1]);
    expect(sizes[2], sizes[3]);
    expect(sizes[0], 162);
  });

  test('the file starts and ends like a JPEG and carries no EXIF', () {
    final bytes = JpegEncoder.encode(_pixels(40, 24), 40, 24);
    expect(bytes.sublist(0, 2), [0xFF, 0xD8]);
    expect(bytes.sublist(bytes.length - 2), [0xFF, 0xD9]);
    // No APP1 (EXIF) marker.
    for (var i = 0; i < bytes.length - 1; i++) {
      if (bytes[i] == 0xFF && bytes[i + 1] == 0xE1) fail('APP1 found');
    }
  });

  testWidgets('the engine reads it back, with its size and its colours', (
    tester,
  ) async {
    await tester.runAsync(() async {
      // A size that is not a multiple of 8, to cover the edge blocks.
      const w = 83, h = 51;
      final jpeg = JpegEncoder.encode(_pixels(w, h), w, h, quality: 90);
      final back = await _decode(jpeg);
      expect(back.w, w);
      expect(back.h, h);
      int at(int x, int y, int c) => back.rgba[(y * w + x) * 4 + c];
      // Left of the middle: red; right: blue (some tolerance for the loss).
      expect(at(10, 25, 0), greaterThan(180));
      expect(at(10, 25, 2), lessThan(70));
      expect(at(70, 25, 2), greaterThan(180));
      expect(at(70, 25, 0), lessThan(70));
      // The ramp goes down the picture.
      expect(at(10, 45, 1), greaterThan(at(10, 5, 1) + 100));
    });
  });

  testWidgets('a lower quality is a smaller file', (tester) async {
    await tester.runAsync(() async {
      const w = 160, h = 120;
      final noisy = Uint8List(w * h * 4);
      var seed = 7;
      for (var i = 0; i < noisy.length; i++) {
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        noisy[i] = i % 4 == 3 ? 255 : (seed >> 16) & 0xFF;
      }
      final high = JpegEncoder.encode(noisy, w, h, quality: 90);
      final low = JpegEncoder.encode(noisy, w, h, quality: 40);
      expect(low.length, lessThan(high.length));
      expect((await _decode(low)).w, w);
    });
  });

  testWidgets('the background encode gives the same bytes', (tester) async {
    await tester.runAsync(() async {
      const w = 64, h = 48;
      final pixels = _pixels(w, h);
      final direct = JpegEncoder.encode(pixels, w, h);
      final off = await JpegEncoder.encodeInBackground(
        Uint8List.fromList(pixels),
        w,
        h,
      );
      expect(off, direct);
    });
  });

  test('pixels that do not fit the size are refused', () {
    expect(() => JpegEncoder.encode(Uint8List(8), 10, 10), throwsArgumentError);
  });
}
