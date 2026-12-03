import 'dart:io';
import 'dart:ui' as ui;

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/debug/screenshots/data/studio_env.dart';
import 'package:connectum/features/smart_view/viewers/sv_sheet_skeleton.dart';
import 'package:connectum/debug/screenshots/studio_exporter.dart';
import 'package:connectum/debug/screenshots/studio_preset.dart';
import 'package:connectum/debug/screenshots/studio_registry.dart';
import 'package:connectum/debug/screenshots/studio_scene.dart';
import 'package:connectum/debug/screenshots/widgets/studio_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _loadFonts() async {
  final icons = File(
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await loader.load();
  }
  for (final (family, weights) in [
    ('PlusJakartaSans', ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']),
    ('SpaceGrotesk', ['SemiBold', 'Bold']),
  ]) {
    final loader = FontLoader(family);
    for (final w in weights) {
      final bytes = File('assets/fonts/$family-$w.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

Future<void> _pump(
  WidgetTester tester,
  StudioScene scene,
  StudioPreset preset, {
  GlobalKey? key,
}) async {
  tester.view.physicalSize = preset.size * preset.pixelRatio;
  tester.view.devicePixelRatio = preset.pixelRatio;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: Material(
        child: Center(
          child: StudioFrame(
            frameKey: key,
            size: preset.size,
            pixelRatio: preset.pixelRatio,
            insets: preset.insets,
            hasMockStatus: true,
            child: Builder(builder: scene.builder),
          ),
        ),
      ),
    ),
  );
  // The composer scenes make their pictures in files first.
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  // A file viewer reads and parses its file on real time, one file call at a
  // time: give it short real turns until its loader is gone.
  for (var i = 0; i < 300; i++) {
    final isBusy =
        find.byType(CircularProgressIndicator).evaluate().isNotEmpty ||
        find.byType(SvSheetSkeleton).evaluate().isNotEmpty;
    if (!isBusy) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }
}

({int width, int height}) _pngSize(Uint8List bytes) {
  final d = ByteData.sublistView(bytes);
  return (width: d.getUint32(16), height: d.getUint32(20));
}

void main() {
  final dump = Platform.environment['STUDIO_DUMP'];

  setUpAll(() async {
    StudioEnv.isHeadless = true;
    await _loadFonts();
    final dir = Directory.systemTemp.createTempSync('studio_art');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => dir.path,
        );
  });

  for (final preset in [
    StudioPreset.iphone69,
    StudioPreset.ipad13,
    StudioPreset.android,
  ]) {
    for (final scene in StudioRegistry.scenes) {
      testWidgets('${scene.id} builds at ${preset.id}', (tester) async {
        final key = GlobalKey();
        await _pump(tester, scene, preset, key: key);
        expect(tester.takeException(), isNull);
        if (dump != null && dump.isNotEmpty) {
          final bytes = await tester.runAsync(() async {
            final box =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await box.toImage(pixelRatio: 1);
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            image.dispose();
            return data!.buffer.asUint8List();
          });
          File(
            '$dump/${StudioExporter.fileName(scene.id, preset.id)}',
          ).writeAsBytesSync(bytes!);
        }
      });
    }
  }

  testWidgets('export makes a PNG of the preset pixel size', (tester) async {
    const small = StudioPreset(
      id: 'small',
      label: 'Small',
      detail: '',
      size: Size(150, 300),
      pixelRatio: 2,
      insets: EdgeInsets.only(top: 20, bottom: 10),
    );
    final key = GlobalKey();
    await _pump(tester, StudioRegistry.scenes.first, small, key: key);
    // A 150 px wide frame is too small for a chat header: the layout
    // overflow is not what this test is about.
    while (tester.takeException() != null) {}
    final bytes = await tester.runAsync(
      () => StudioExporter.capturePng(
        key,
        small.pixelRatio,
        settle: const Duration(milliseconds: 50),
      ),
    );
    final size = _pngSize(bytes!);
    expect(size.width, 300);
    expect(size.height, 600);
  });

  test('file names carry scene and preset', () {
    expect(
      StudioExporter.fileName('chat_group', 'iphone69'),
      'chat_group_iphone69.png',
    );
  });

  test('presets give the store sizes', () {
    Size px(StudioPreset p) => p.size * p.pixelRatio;
    expect(px(StudioPreset.iphone69), const Size(1290, 2796));
    expect(px(StudioPreset.ipad13), const Size(2064, 2752));
    expect(px(StudioPreset.android).width.round(), 1079);
    expect(px(StudioPreset.android).height.round(), 1919);
  });
}
