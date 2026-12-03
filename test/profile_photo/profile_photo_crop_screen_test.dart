import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:connectum/core/theme/app_theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/features/profile_photo/profile_photo_crop_controller.dart';
import 'package:connectum/features/profile_photo/profile_photo_crop_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

Future<Uint8List> _png() async {
  final r = ui.PictureRecorder();
  ui.Canvas(r).drawRect(
    const ui.Rect.fromLTWH(0, 0, 400, 300),
    ui.Paint()..color = const ui.Color(0xFF3366CC),
  );
  final image = await r.endRecording().toImage(400, 300);
  return (await image.toByteData(
    format: ui.ImageByteFormat.png,
  ))!.buffer.asUint8List();
}

Future<ProfilePhotoCropController> _pump(
  WidgetTester tester, {
  required Size logical,
  double textScale = 1,
}) async {
  tester.view.physicalSize = logical * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  Get.reset();
  Get.testMode = true;
  addTearDown(Get.reset);
  final bytes = (await tester.runAsync(_png))!;
  final c = ProfilePhotoCropController(bytes: bytes);
  Get.put(c);
  await tester.pumpWidget(
    GetMaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const ProfilePhotoCropView(),
    ),
  );
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await tester.pump(const Duration(milliseconds: 100));
  return c;
}

void main() {
  for (final scale in [1.0, 1.5]) {
    testWidgets('fits a 320 px wide phone at text x$scale', (tester) async {
      final c = await _pump(
        tester,
        logical: const Size(320, 568),
        textScale: scale,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Adjust your photo'), findsOneWidget);
      expect(find.text('Rotate left'), findsOneWidget);
      expect(find.text('Rotate right'), findsOneWidget);
      expect(find.text('Reset'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      expect(find.byType(GestureCropView), findsOneWidget);
      // The stage is as big as the room allows, and no scroll view is
      // around it to steal a drag.
      expect(
        tester.getSize(find.byType(GestureCropView)).height,
        greaterThan(200),
      );
      expect(find.byType(Scrollable), findsNothing);
      expect(c.crop.value!.isConfigured, isTrue);
    });
  }

  testWidgets('the sliders are gone', (tester) async {
    await _pump(tester, logical: const Size(360, 740));
    expect(find.byType(Slider), findsNothing);
    expect(find.text('Straighten'), findsNothing);
    expect(find.text('Zoom'), findsNothing);
  });

  testWidgets(
    'one finger moves a zoomed picture up and down on a short phone',
    (tester) async {
      // The short screen is where the old page scrolled and took the drag.
      final c = await _pump(tester, logical: const Size(320, 533));
      final crop = c.crop.value!;
      crop.zoomBy(3);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final centre = tester.getCenter(find.byType(GestureCropView));
      for (final by in const [
        Offset(0, 40),
        Offset(0, -40),
        Offset(40, 0),
        Offset(-40, 0),
      ]) {
        final before = crop.transform.translation;
        final g = await tester.startGesture(centre);
        for (var i = 0; i < 10; i++) {
          await g.moveBy(by / 10);
          await tester.pump(const Duration(milliseconds: 16));
        }
        await g.up();
        await tester.pump(const Duration(seconds: 2));
        final moved = crop.transform.translation - before;
        expect(moved.distance, greaterThan(5), reason: 'drag $by');
      }
    },
  );

  testWidgets('the hint fades after the first gesture', (tester) async {
    final c = await _pump(tester, logical: const Size(360, 740));
    final hint = find.text('Drag to move. Pinch to zoom. Twist to rotate.');
    expect(
      tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(of: hint, matching: find.byType(AnimatedOpacity))
                .first,
          )
          .opacity,
      1,
    );
    c.crop.value!.zoomBy(2);
    await tester.pump();
    expect(
      tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(of: hint, matching: find.byType(AnimatedOpacity))
                .first,
          )
          .opacity,
      0,
    );
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Reset is only on when something changed', (tester) async {
    final c = await _pump(tester, logical: const Size(360, 740));
    expect(c.canReset.value, isFalse);
    await tester.tap(find.text('Rotate right'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(c.canReset.value, isTrue);
    expect(c.crop.value!.degrees, closeTo(90, 1e-6));
    await tester.tap(find.text('Reset'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(c.canReset.value, isFalse);
  });

  testWidgets('the cropped view exports a 512 square', (tester) async {
    final c = await _pump(tester, logical: const Size(360, 740));
    c.crop.value!.zoomBy(2);
    await tester.pump(const Duration(seconds: 1));
    Uint8List? out;
    await tester.runAsync(() async {
      final geometry = c.crop.value!.geometry!;
      final full = await CropImageLoader.decode(c.bytes, 4096);
      out = await CropExporter.render(
        source: full.image,
        transform: c.crop.value!.transform,
        geometry: geometry,
        outputWidth: ProfilePhotoCropController.outputSize,
        background: const Color(0xFFFFFFFF),
      );
    });
    final back = await tester.runAsync(
      () => CropImageLoader.decode(out!, 4096),
    );
    expect(back!.image.width, 512);
    expect(back.image.height, 512);
  });
}
