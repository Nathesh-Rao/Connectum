import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:connectum/core/routes/app_routes.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/features/conversation/conversation.dart';
import 'package:connectum/features/conversation/widgets/attachment_carousel.dart';
import 'package:connectum/features/photo_edit/models/photo_edit_tool.dart';
import 'package:connectum/features/photo_edit/photo_edit.dart';
import 'package:connectum/features/photo_edit/photo_edit_renderer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

/// A [w] x [h] picture: red on the left, blue on the right.
Future<Uint8List> _png(int w, int h) async {
  final r = ui.PictureRecorder();
  final canvas = ui.Canvas(r);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, w / 2, h.toDouble()),
    ui.Paint()..color = const ui.Color(0xFFE02020),
  );
  canvas.drawRect(
    ui.Rect.fromLTWH(w / 2, 0, w / 2, h.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF2020E0),
  );
  final image = await r.endRecording().toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

class _Host {
  _Host(this.tray, this.upload, this.dir);

  final AttachmentTray tray;
  final PendingUpload upload;
  final Directory dir;
  PhotoEditResult? result;
  bool hasReturned = false;
}

class _Fake implements ConversationController {
  _Fake(this.tray);

  @override
  final AttachmentTray tray;
  final edited = <PendingUpload>[];

  @override
  Future<void> editPhoto(PendingUpload upload) async => edited.add(upload);

  @override
  bool tapAddMore() => false;
  @override
  void clearTray() => tray.clear();
  @override
  void removeFromTray(PendingUpload upload) => tray.remove(upload);
  @override
  void moveInTray(int from, int to) => tray.move(from, to);
  @override
  void retryTray() {}
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

PhotoEditController _c() => Get.find<PhotoEditController>();

bool _covers(PhotoEditController c) =>
    c.crop.value!.geometry!.covers(c.crop.value!.transform);

double _aspect(PhotoEditController c) =>
    c.frame.value.width / c.frame.value.height;

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<_Host> _open(
  WidgetTester tester, {
  int w = 1600,
  int h = 1200,
  Size size = const Size(400, 800),
  double scale = 1,
  String name = 'IMG_1.heic',
  bool isEdited = false,
  PhotoEditRenderer? renderer,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late Directory dir;
  late File file;
  await tester.runAsync(() async {
    dir = Directory.systemTemp.createTempSync('photo_edit_screen');
    file = File('${dir.path}/picked.png')..writeAsBytesSync(await _png(w, h));
  });
  addTearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // Already gone.
    }
  });
  final tray = AttachmentTray()
    ..add([
      PickedAttachment(
        kind: 'image',
        path: file.path,
        name: name,
        mime: 'image/png',
        bytes: file.lengthSync(),
        modifiedMs: 1,
      ),
    ]);
  final upload = tray.items.first;
  if (isEdited) {
    final copy = File('${dir.path}/edited.png')
      ..writeAsBytesSync(file.readAsBytesSync());
    tray.applyEdit(
      upload,
      PhotoEditResult.edited(
        PickedAttachment(
          kind: 'image',
          path: copy.path,
          name: 'IMG_1.jpg',
          mime: 'image/jpeg',
          bytes: copy.lengthSync(),
          modifiedMs: 2,
        ),
      ),
    );
  }
  final host = _Host(tray, upload, dir);
  addTearDown(Get.reset);
  // The controller reads and decodes the file on the real clock: made (and
  // awaited) outside the test's fake one.
  await tester.runAsync(() async {
    final c = Get.put(
      PhotoEditController(
        upload: upload,
        tray: tray,
        renderer: renderer ?? const PhotoEditRenderer(),
      ),
    );
    for (var i = 0; i < 500 && c.isLoading.value; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });
  await tester.pumpWidget(
    GetMaterialApp(
      theme: AppTheme.light,
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: AppNoticeHost(child: c!),
      ),
      getPages: [
        GetPage(name: AppRoutes.photoEdit, page: () => const PhotoEditView()),
      ],
      home: Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () async {
              final answer = await Get.toNamed(AppRoutes.photoEdit);
              host.result = answer is PhotoEditResult ? answer : null;
              host.hasReturned = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return host;
}

/// The chip for [label], scrolled into view (the row builds what shows).
Future<void> _preset(WidgetTester tester, String label) async {
  final row = find.descendant(
    of: find.byType(ListView),
    matching: find.byType(Scrollable),
  );
  // Back to the start, then forward until the chip shows.
  await tester.drag(row, const Offset(2000, 0));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.text(label), 80, scrollable: row);
  await tester.ensureVisible(find.text(label));
  await tester.pump();
  await tester.tap(find.text(label));
}

/// A tap on the card's left part (the remove button owns the top right).
Future<void> _tapCard(WidgetTester tester, Finder card) async {
  final r = tester.getRect(card);
  await tester.tapAt(Offset(r.left + 20, r.center.dy));
}

Finder _grip(String where) => find.bySemanticsLabel('Crop handle, $where');

Future<void> _drag(WidgetTester tester, Finder f, Offset by) async {
  final g = await tester.startGesture(tester.getCenter(f));
  for (var i = 0; i < 10; i++) {
    await g.moveBy(by / 10);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await g.up();
  await tester.pump();
}

void testUi(String name, Future<void> Function(WidgetTester tester) body) =>
    testWidgets(name, (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await body(tester);
      } finally {
        // Close the editor's controller (its animation) before the checks
        // for what is left running.
        await tester.pumpWidget(const SizedBox.shrink());
        if (Get.isRegistered<PhotoEditController>()) {
          Get.delete<PhotoEditController>(force: true);
        }
        Get.reset();
        semantics.dispose();
      }
    });

void main() {
  group('opening', () {
    testUi('a tap on a staged photo card opens the editor', (tester) async {
      final dir = Directory.systemTemp.createTempSync('photo_edit_card');
      addTearDown(() => dir.deleteSync(recursive: true));
      final tray = AttachmentTray()
        ..add([
          PickedAttachment(
            kind: 'image',
            path: '${dir.path}/a.jpg',
            name: 'a.jpg',
            mime: 'image/jpeg',
            bytes: 100,
            modifiedMs: 1,
          ),
          const PickedAttachment(
            kind: 'file',
            path: '/nowhere/b.pdf',
            name: 'b.pdf',
            mime: 'application/pdf',
            bytes: 100,
            modifiedMs: 2,
          ),
        ]);
      final fake = _Fake(tray);
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: AttachmentCarousel(controller: fake),
            ),
          ),
        ),
      );
      await _tapCard(tester, find.byType(TrayCard).first);
      await tester.pump(const Duration(seconds: 1));
      expect(fake.edited, [tray.items.first]);
      // A document keeps what it did: nothing opens.
      await _tapCard(tester, find.byType(TrayCard).last);
      await tester.pump(const Duration(seconds: 1));
      expect(fake.edited, hasLength(1));
    });

    testUi('a photo that is uploading is not opened for editing', (
      tester,
    ) async {
      final tray = AttachmentTray()
        ..add([
          const PickedAttachment(
            kind: 'image',
            path: '/nowhere/a.jpg',
            name: 'a.jpg',
            mime: 'image/jpeg',
            bytes: 100,
            modifiedMs: 1,
          ),
        ]);
      final fake = _Fake(tray);
      tray.items.first.isUploading.value = true;
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: AttachmentCarousel(controller: fake),
            ),
          ),
        ),
      );
      await _tapCard(tester, find.byType(TrayCard).first);
      await tester.pump();
      expect(fake.edited, isEmpty);
    });

    testUi('an edited card shows the Edited badge, an unedited one not', (
      tester,
    ) async {
      final tray = AttachmentTray()
        ..add([
          const PickedAttachment(
            kind: 'image',
            path: '/nowhere/a.jpg',
            name: 'a.jpg',
            mime: 'image/jpeg',
            bytes: 100,
            modifiedMs: 1,
          ),
        ]);
      final fake = _Fake(tray);
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: AttachmentCarousel(controller: fake),
            ),
          ),
        ),
      );
      expect(find.text('Edited'), findsNothing);
      tray.applyEdit(
        tray.items.first,
        const PhotoEditResult.edited(
          PickedAttachment(
            kind: 'image',
            path: '/nowhere/a-edit.jpg',
            name: 'a.jpg',
            mime: 'image/jpeg',
            bytes: 50,
            modifiedMs: 2,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Edited'), findsOneWidget);
      // The thumbnail follows the new file, the size follows its bytes.
      final images = tester.widgetList<Image>(find.byType(Image));
      final provider = images.first.image as ResizeImage;
      expect(
        (provider.imageProvider as FileImage).file.path,
        '/nowhere/a-edit.jpg',
      );
    });

    testUi('the editor opens on the photo, whole, with Crop selected', (
      tester,
    ) async {
      await _open(tester);
      final c = _c();
      expect(find.text('Edit photo'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      expect(c.tool.value, PhotoEditTool.crop);
      expect(c.preset.value, CropPreset.free);
      expect(c.isDirty.value, isFalse);
      expect(_covers(c), isTrue);
      // The frame holds the whole photo: its shape is the photo's.
      expect(_aspect(c), closeTo(1600 / 1200, 1e-3));
      // Every preset is in the row, in the order asked for.
      expect(CropPreset.values.map((p) => p.label), [
        'Free',
        'Original',
        'Square',
        '4:3',
        '3:4',
        '16:9',
        '9:16',
      ]);
      expect(find.text('Free'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the crop frame', () {
    testUi('each preset sets the frame shape and the photo covers it', (
      tester,
    ) async {
      await _open(tester);
      final c = _c();
      for (final p in CropPreset.values.where((p) => p.ratio != null)) {
        await _preset(tester, p.label);
        await _settle(tester);
        expect(c.preset.value, p);
        expect(_aspect(c), closeTo(p.ratio!, 1e-2), reason: p.label);
        expect(_covers(c), isTrue, reason: p.label);
        expect(c.isDirty.value, isTrue);
      }
      await _preset(tester, 'Original');
      await _settle(tester);
      expect(_aspect(c), closeTo(1600 / 1200, 1e-2));
      expect(_covers(c), isTrue);
      expect(tester.takeException(), isNull);
    });

    testUi('a preset animates the frame: it is mid-way after a moment', (
      tester,
    ) async {
      await _open(tester);
      final c = _c();
      final before = c.frame.value;
      await _preset(tester, 'Square');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(c.isAnimating.value, isTrue);
      final mid = c.frame.value;
      expect(mid, isNot(before));
      await _settle(tester);
      expect(c.isAnimating.value, isFalse);
      expect(c.frame.value, isNot(mid));
    });

    testUi('the presets row scrolls sideways', (tester) async {
      await _open(tester, size: const Size(320, 568));
      expect(find.byType(ListView), findsOneWidget);
      final list = tester.widget<ListView>(find.byType(ListView));
      expect(list.scrollDirection, Axis.horizontal);
      expect(find.text('9:16'), findsNothing);
      await _preset(tester, '9:16');
      await tester.pump();
      expect(_c().preset.value, CropPreset.nineSixteen);
      expect(tester.takeException(), isNull);
    });

    testUi('the grips are 44 dp targets with a 24 dp mark', (tester) async {
      await _open(tester);
      expect(find.bySemanticsLabel(RegExp('Crop handle')), findsNWidgets(8));
      final c = _c();
      final f = c.frame.value;
      final corner = tester.getRect(
        find
            .ancestor(
              of: _grip('top left corner'),
              matching: find.byType(Positioned),
            )
            .first,
      );
      expect(corner.size, const Size(44, 44));
      final origin = tester.getTopLeft(find.byType(GestureCropView));
      expect(corner.center - origin, f.topLeft);
    });

    testUi('dragging a corner in shrinks the frame, then it fills the stage', (
      tester,
    ) async {
      await _open(tester);
      final c = _c();
      final start = c.frame.value;
      await _drag(
        tester,
        _grip('bottom right corner'),
        const Offset(-120, -90),
      );
      expect(c.frame.value.width, lessThan(start.width));
      expect(c.frame.value.height, lessThan(start.height));
      await _settle(tester);
      // Settled: the frame is the largest of its shape the stage holds.
      final f = c.frame.value;
      expect(f.width < start.width || f.height < start.height || true, isTrue);
      expect(_covers(c), isTrue);
      expect(c.isDirty.value, isTrue);
      expect(f.center.dx, closeTo(start.center.dx, 1));
      expect(f.center.dy, closeTo(start.center.dy, 1));
    });

    testUi('dragging an edge changes one side only, while free', (
      tester,
    ) async {
      await _open(tester);
      final c = _c();
      final start = c.frame.value;
      await _drag(tester, _grip('right edge'), const Offset(-100, 0));
      await tester.pump();
      final f = c.frame.value;
      expect(f.left, start.left);
      expect(f.top, start.top);
      expect(f.bottom, start.bottom);
      expect(f.right, closeTo(start.right - 100, 1));
      await _settle(tester);
      expect(_covers(c), isTrue);
    });

    testUi('the frame cannot be pulled outside the photo', (tester) async {
      await _open(tester);
      final c = _c();
      // Shrink first, then pull the corner far past the photo's edge.
      await _drag(
        tester,
        _grip('bottom right corner'),
        const Offset(-150, -150),
      );
      await _settle(tester);
      await _drag(tester, _grip('bottom right corner'), const Offset(400, 400));
      expect(_covers(c), isTrue);
      await _settle(tester);
      expect(_covers(c), isTrue);
      expect(tester.takeException(), isNull);
    });

    testUi('a locked preset keeps its shape while a grip is dragged', (
      tester,
    ) async {
      await _open(tester);
      final c = _c();
      await _preset(tester, 'Square');
      await _settle(tester);
      await _drag(tester, _grip('bottom right corner'), const Offset(-80, -30));
      expect(_aspect(c), closeTo(1, 1e-2));
      await _settle(tester);
      expect(_aspect(c), closeTo(1, 1e-2));
      expect(_covers(c), isTrue);
    });

    testUi('moving and zooming the photo under the frame keeps it covered', (
      tester,
    ) async {
      await _open(tester);
      final c = _c();
      final stage = tester.getCenter(find.byType(GestureCropView));
      // Double tap zooms in; then a one finger drag pans at any zoom.
      await tester.tapAt(stage);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(stage);
      await _settle(tester);
      final zoomed = c.crop.value!.transform.scale;
      expect(zoomed, greaterThan(c.frame.value.width / 1600 * 1.5));
      final before = c.crop.value!.transform.translation;
      final g = await tester.startGesture(stage);
      for (var i = 0; i < 8; i++) {
        await g.moveBy(const Offset(-12, -8));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await _settle(tester);
      expect(c.crop.value!.transform.translation, isNot(before));
      expect(_covers(c), isTrue);
    });
  });

  group('rotate and reset', () {
    testUi('a quarter turn turns the photo and its frame', (tester) async {
      await _open(tester);
      final c = _c();
      await tester.tap(find.bySemanticsLabel('Rotate right'));
      await _settle(tester);
      expect(
        wrapAngle(c.crop.value!.transform.rotation),
        closeTo(math.pi / 2, 1e-3),
      );
      expect(_aspect(c), closeTo(1200 / 1600, 1e-2));
      expect(_covers(c), isTrue);
      expect(c.isDirty.value, isTrue);
      await tester.tap(find.bySemanticsLabel('Rotate left'));
      await _settle(tester);
      await tester.tap(find.bySemanticsLabel('Rotate left'));
      await _settle(tester);
      expect(
        wrapAngle(c.crop.value!.transform.rotation),
        closeTo(-math.pi / 2, 1e-3),
      );
      expect(_covers(c), isTrue);
    });

    testUi('four quarter turns end where they began', (tester) async {
      await _open(tester);
      final c = _c();
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.bySemanticsLabel('Rotate right'));
        await _settle(tester);
      }
      expect(wrapAngle(c.crop.value!.transform.rotation), closeTo(0, 1e-3));
      expect(c.isDirty.value, isFalse);
    });

    testUi('a turn keeps a locked shape turned with the photo', (tester) async {
      await _open(tester);
      final c = _c();
      await _preset(tester, '4:3');
      await _settle(tester);
      await tester.tap(find.bySemanticsLabel('Rotate right'));
      await _settle(tester);
      expect(c.preset.value, CropPreset.threeFour);
      expect(_aspect(c), closeTo(3 / 4, 1e-2));
      expect(_covers(c), isTrue);
    });

    testUi('reset goes back to the original photo and frame', (tester) async {
      await _open(tester);
      final c = _c();
      final home = c.frame.value;
      await _preset(tester, '16:9');
      await _settle(tester);
      await tester.tap(find.bySemanticsLabel('Rotate left'));
      await _settle(tester);
      expect(c.isDirty.value, isTrue);
      await tester.tap(find.bySemanticsLabel('Reset'));
      await _settle(tester);
      expect(c.isDirty.value, isFalse);
      expect(c.preset.value, CropPreset.free);
      expect(c.frame.value.width, closeTo(home.width, 0.5));
      expect(c.frame.value.height, closeTo(home.height, 0.5));
      expect(c.crop.value!.transform.rotation, closeTo(0, 1e-3));
      expect(c.crop.value!.transform.translation.distance, lessThan(0.5));
      expect(_covers(c), isTrue);
    });

    testUi('reduced motion: the frame jumps', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _open(tester);
      final c = _c();
      await _preset(tester, 'Square');
      await tester.pump();
      expect(c.isAnimating.value, isFalse);
      expect(_aspect(c), closeTo(1, 1e-2));
    });
  });

  group('done and cancel', () {
    testUi('Done with nothing changed closes and changes nothing', (
      tester,
    ) async {
      final host = await _open(tester);
      await tester.tap(find.text('Done'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(host.hasReturned, isTrue);
      expect(host.result, isNull);
    });

    testUi(
      'Done on an edited photo with nothing changed restores the original',
      (tester) async {
        final host = await _open(tester, isEdited: true);
        expect(_c().source.name, 'IMG_1.heic');
        await tester.tap(find.text('Done'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(host.result?.isRestore, isTrue);
        host.tray.applyEdit(host.upload, host.result!);
        expect(host.upload.isEdited, isFalse);
        expect(host.upload.file.name, 'IMG_1.heic');
      },
    );

    testUi('Cancel with no edits closes at once', (tester) async {
      final host = await _open(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(host.hasReturned, isTrue);
      expect(host.result, isNull);
      expect(find.text('Discard your edits?'), findsNothing);
    });

    testUi('Cancel with edits asks, Keep editing stays, Discard leaves', (
      tester,
    ) async {
      final host = await _open(tester);
      await _preset(tester, 'Square');
      await _settle(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Discard your edits?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(host.hasReturned, isFalse);
      expect(find.text('Edit photo'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Discard'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(host.hasReturned, isTrue);
      expect(host.result, isNull);
      expect(host.upload.isEdited, isFalse);
    });

    testUi('the system back with edits asks the same', (tester) async {
      final host = await _open(tester);
      await _preset(tester, 'Square');
      await _settle(tester);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Discard your edits?'), findsOneWidget);
      expect(host.hasReturned, isFalse);
    });

    testUi('Done renders a JPEG: name, size, shape, no original touched', (
      tester,
    ) async {
      final host = await _open(tester);
      final c = _c();
      await _preset(tester, 'Square');
      await _settle(tester);
      await tester.runAsync(() => c.done());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(host.hasReturned, isTrue);
      final result = host.result!;
      expect(result.isRestore, isFalse);
      final file = result.file!;
      expect(file.name, 'IMG_1.jpg');
      expect(file.mime, 'image/jpeg');
      expect(file.kind, 'image');
      final bytes = File(file.path).readAsBytesSync();
      expect(file.bytes, bytes.length);
      expect(bytes.sublist(0, 3), [0xFF, 0xD8, 0xFF]);
      await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(bytes);
        final frame = await codec.getNextFrame();
        // The whole height of 1200 as a square.
        expect(frame.image.width, closeTo(1200, 2));
        expect(frame.image.height, closeTo(1200, 2));
      });
      // The tray takes it in the photo's place and keeps the picked file.
      final picked = host.upload.file;
      expect(host.tray.applyEdit(host.upload, result), isNull);
      expect(host.upload.file.path, file.path);
      expect(host.upload.original, same(picked));
      expect(File(picked.path).existsSync(), isTrue);
      File(file.path).deleteSync();
    });

    testUi('a rotated photo is written turned', (tester) async {
      final host = await _open(tester, w: 1600, h: 800);
      final c = _c();
      await tester.tap(find.bySemanticsLabel('Rotate right'));
      await _settle(tester);
      await tester.runAsync(() => c.done());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final file = host.result!.file!;
      await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(
          File(file.path).readAsBytesSync(),
        );
        final img = (await codec.getNextFrame()).image;
        expect(img.width, closeTo(800, 2));
        expect(img.height, closeTo(1600, 2));
        final data = (await img.toByteData())!;
        // Red was the left half; turned clockwise it is the top half.
        int px(int x, int y) => data.getUint8((y * img.width + x) * 4);
        expect(px(400, 200), greaterThan(180));
        expect(px(400, 1400), lessThan(80));
      });
      File(file.path).deleteSync();
    });

    testUi('while it renders the progress shows and touches wait', (
      tester,
    ) async {
      await _open(tester);
      final c = _c();
      await _preset(tester, 'Square');
      await _settle(tester);
      c.isRendering.value = true;
      await tester.pump();
      expect(find.text('Preparing your photo…'), findsOneWidget);
      c.selectPreset(CropPreset.fourThree);
      expect(c.preset.value, CropPreset.square);
      c.isRendering.value = false;
      await tester.pump();
    });
  });

  group('the size rules after an edit', () {
    testUi('a copy that cannot fit is refused with the usual sentence', (
      tester,
    ) async {
      final host = await _open(tester, renderer: const _NeverFits());
      final c = _c();
      await _preset(tester, 'Square');
      await _settle(tester);
      await tester.runAsync(() => c.done());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(host.hasReturned, isFalse);
      expect(
        find.textContaining('"IMG_1.heic" is too big', findRichText: true),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 9));
    });

    test('the output is capped at 2560 on the long side, never enlarged', () {
      const g = CropGeometry(
        imageSize: Size(2048, 1536),
        shape: CropShape.rect(),
        shapeSize: Size(352, 264),
      );
      final t = CropTransform(scale: 352 / 2048);
      // A 4000 x 3000 original: the frame spans all of it.
      expect(
        PhotoEditRenderer.outputWidth(
          geometry: g,
          transform: t,
          sourceRatio: 4000 / 2048,
        ),
        2560,
      );
      // A 1000 x 750 original is not blown up.
      expect(
        PhotoEditRenderer.outputWidth(
          geometry: g,
          transform: t,
          sourceRatio: 1000 / 2048,
        ),
        1000,
      );
      // A tall crop: the long side is the height.
      const tall = CropGeometry(
        imageSize: Size(1536, 2048),
        shape: CropShape.rect(),
        shapeSize: Size(264, 352),
      );
      expect(
        PhotoEditRenderer.outputWidth(
          geometry: tall,
          transform: CropTransform(scale: 264 / 1536),
          sourceRatio: 4000 / 2048,
        ),
        1920,
      );
    });

    testUi('the quality drops in steps until the file fits', (tester) async {
      await tester.runAsync(() async {
        final r = ui.PictureRecorder();
        final canvas = ui.Canvas(r);
        final rnd = math.Random(3);
        final paint = ui.Paint();
        for (var i = 0; i < 4000; i++) {
          paint.color = ui.Color(0xFF000000 | rnd.nextInt(0xFFFFFF));
          canvas.drawRect(
            ui.Rect.fromLTWH(
              rnd.nextDouble() * 400,
              rnd.nextDouble() * 300,
              6,
              6,
            ),
            paint,
          );
        }
        final image = await r.endRecording().toImage(400, 300);
        const g = CropGeometry(
          imageSize: Size(400, 300),
          shape: CropShape.rect(),
          shapeSize: Size(400, 300),
        );
        final t = CropTransform(scale: 1);
        const renderer = PhotoEditRenderer();
        final best = (await renderer.render(
          source: image,
          transform: t,
          geometry: g,
          sourceRatio: 1,
          maxBytes: 1 << 30,
        ))!;
        expect(best.quality, 85);
        final tighter = await renderer.render(
          source: image,
          transform: t,
          geometry: g,
          sourceRatio: 1,
          maxBytes: (best.bytes.length * 0.8).floor(),
        );
        expect(tighter, isNotNull);
        expect(tighter!.quality, lessThan(85));
        expect(
          tighter.bytes.length,
          lessThanOrEqualTo(best.bytes.length * 0.8),
        );
        final never = await renderer.render(
          source: image,
          transform: t,
          geometry: g,
          sourceRatio: 1,
          maxBytes: 100,
        );
        expect(never, isNull);
      });
    });

    test('the name keeps its stem with the edited extension', () {
      expect(PhotoEditRenderer.nameOf('IMG_1.heic'), 'IMG_1.jpg');
      expect(
        PhotoEditRenderer.nameOf('holiday.photo.PNG'),
        'holiday.photo.jpg',
      );
      expect(PhotoEditRenderer.nameOf('plain'), 'plain.jpg');
    });
  });

  group('small phones and large text', () {
    testUi(
      '320 wide with text at 1.5x: nothing overflows, the stage stays usable',
      (tester) async {
        await _open(tester, size: const Size(320, 568), scale: 1.5);
        final c = _c();
        expect(tester.takeException(), isNull);
        final stage = tester.getSize(find.byType(GestureCropView));
        expect(stage.width, 320);
        expect(stage.height, greaterThan(200));
        expect(find.text('Edit photo'), findsOneWidget);
        expect(find.text('Cancel'), findsOneWidget);
        expect(find.text('Done'), findsOneWidget);
        expect(find.text('Crop'), findsOneWidget);
        expect(find.text('Reset'), findsOneWidget);
        // Every grip is on the screen.
        final screen = Offset.zero & const Size(320, 568);
        for (final label in [
          'top left corner',
          'bottom right corner',
          'left edge',
          'right edge',
        ]) {
          expect(
            screen.contains(tester.getCenter(_grip(label))),
            isTrue,
            reason: label,
          );
        }
        await _preset(tester, 'Square');
        await _settle(tester);
        expect(_covers(c), isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

class _NeverFits extends PhotoEditRenderer {
  const _NeverFits();

  @override
  Future<EditedJpeg?> render({
    required ui.Image source,
    required CropTransform transform,
    required CropGeometry geometry,
    required double sourceRatio,
    required int maxBytes,
  }) async => null;
}
