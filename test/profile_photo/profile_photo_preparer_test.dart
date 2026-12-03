import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:connectum/core/utils/jpeg_encoder.dart';
import 'package:connectum/core/widgets/crop/crop_image_loader.dart';
import 'package:connectum/data/profile_photo/profile_photo_picker.dart';
import 'package:connectum/data/profile_photo/profile_photo_preparer.dart';
import 'package:flutter_test/flutter_test.dart';

/// Left half red, right half blue, so a turned picture can be told apart.
Uint8List _jpeg(int width, int height) {
  final rgba = Uint8List(width * height * 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final i = (y * width + x) * 4;
      rgba[i] = x < width / 2 ? 255 : 0;
      rgba[i + 2] = x < width / 2 ? 0 : 255;
      rgba[i + 3] = 255;
    }
  }
  return JpegEncoder.encode(rgba, width, height);
}

/// [jpeg] with an EXIF block saying "turn a quarter clockwise" (6).
Uint8List _turned(Uint8List jpeg) {
  const exif = [
    0xFF, 0xE1, 0x00, 0x22, // APP1, 34 bytes
    0x45, 0x78, 0x69, 0x66, 0x00, 0x00, // Exif
    0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08, // big endian TIFF
    0x00, 0x01, // one entry
    0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, 0x00, 0x06, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00,
  ];
  return Uint8List.fromList([...jpeg.take(2), ...exif, ...jpeg.skip(2)]);
}

Future<Uint8List> _png(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, width / 2, height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF3366CC),
  );
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

/// The size of the upright picture and its top-left and bottom-left pixels.
Future<(int, int, List<int>, List<int>)> _read(Uint8List bytes) async {
  final decoded = await CropImageLoader.decode(bytes, 100000);
  final image = decoded.image;
  final data = (await image.toByteData())!;
  List<int> at(int x, int y) {
    final i = (y * image.width + x) * 4;
    return [for (var c = 0; c < 3; c++) data.getUint8(i + c)];
  }

  final out = (image.width, image.height, at(2, 2), at(2, image.height - 3));
  image.dispose();
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a JPEG that fits is kept as it is', () async {
    final bytes = _jpeg(400, 300);
    expect(await ProfilePhotoPreparer.prepare(bytes), same(bytes));
  });

  test('a PNG that fits is kept as it is', () async {
    final bytes = await _png(400, 300);
    expect(await ProfilePhotoPreparer.prepare(bytes), same(bytes));
  });

  test('an oversized photo becomes a smaller JPEG', () async {
    final out = await ProfilePhotoPreparer.prepare(await _png(3000, 1500));
    expect(out.take(3), [0xFF, 0xD8, 0xFF]);
    final (width, height, topLeft, _) = await _read(out);
    expect((width, height), (ProfilePhotoPreparer.maxSide, 1024));
    expect(topLeft[2], greaterThan(150));
  });

  test('a turned photo that fits stays upright', () async {
    final bytes = _turned(_jpeg(400, 200));
    final out = await ProfilePhotoPreparer.prepare(bytes);
    final (width, height, top, bottom) = await _read(out);
    expect((width, height), (200, 400));
    expect(top[0], greaterThan(200));
    expect(bottom[2], greaterThan(200));
  });

  test('a turned oversized photo comes out upright and smaller', () async {
    final out = await ProfilePhotoPreparer.prepare(_turned(_jpeg(3000, 1500)));
    final (width, height, top, bottom) = await _read(out);
    expect((width, height), (1024, ProfilePhotoPreparer.maxSide));
    expect(top[0], greaterThan(200));
    expect(bottom[2], greaterThan(200));
  });

  test('an empty or unreadable file fails clearly', () async {
    for (final bytes in [
      Uint8List(0),
      Uint8List.fromList([1, 2, 3, 4]),
      Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0, 0]),
    ]) {
      await expectLater(
        ProfilePhotoPreparer.prepare(bytes),
        throwsA(
          isA<PhotoPickException>().having(
            (e) => e.error,
            'error',
            PhotoPickError.unreadable,
          ),
        ),
      );
    }
  });
}
