import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:connectum/features/profile_photo/profile_photo_crop_controller.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Uint8List> _png(int w, int h) async {
  final r = ui.PictureRecorder();
  ui.Canvas(r).drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF3366CC),
  );
  final image = await r.endRecording().toImage(w, h);
  return (await image.toByteData(
    format: ui.ImageByteFormat.png,
  ))!.buffer.asUint8List();
}

void main() {
  testWidgets('loads the picture and builds the crop engine', (tester) async {
    late ProfilePhotoCropController c;
    await tester.runAsync(() async {
      c = ProfilePhotoCropController(bytes: await _png(400, 200));
      c.onInit();
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    expect(c.isLoading.value, isFalse);
    expect(c.hasLoadFailed.value, isFalse);
    final crop = c.crop.value!;
    expect(crop.imageSize, const Size(400, 200));
    expect(crop.isConfigured, isFalse); // no stage size yet
    expect(c.canReset.value, isFalse);

    crop.configure(const Size(300, 400));
    crop.zoomBy(2); // no vsync here: jumps to the end
    expect(c.canReset.value, isTrue);
    expect(c.hasInteracted.value, isTrue);
    c.rotate(1);
    expect(crop.degrees, closeTo(90, 1e-6));
    c.reset();
    expect(c.canReset.value, isFalse);
    c.onClose();
  });

  testWidgets('a file that is not a picture ends in the failed state', (
    tester,
  ) async {
    late ProfilePhotoCropController c;
    await tester.runAsync(() async {
      c = ProfilePhotoCropController(bytes: Uint8List.fromList([1, 2, 3, 4]));
      c.onInit();
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    expect(c.hasLoadFailed.value, isTrue);
    expect(c.photo.value, isNull);
    expect(c.crop.value, isNull);
    expect(c.isLoading.value, isFalse);
  });
}
