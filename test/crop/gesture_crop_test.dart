import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:connectum/core/theme/app_theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ui.Image> _image(int w, int h) async {
  final r = ui.PictureRecorder();
  ui.Canvas(r).drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF3366CC),
  );
  return r.endRecording().toImage(w, h);
}

const _stage = Size(400, 500);

class _Rig {
  _Rig(this.controller, this.image, this.ticks);
  final GestureCropController controller;
  final ui.Image image;
  final List<int> ticks;
  CropTransform get t => controller.transform;
  CropGeometry get g => controller.geometry!;
}

Future<_Rig> _pump(
  WidgetTester tester, {
  CropShape shape = const CropShape.circle(coversBounds: true),
  int w = 800,
  int h = 400,
}) async {
  final image = (await tester.runAsync(() => _image(w, h)))!;
  final ticks = <int>[];
  final c = GestureCropController(
    imageSize: Size(w.toDouble(), h.toDouble()),
    shape: shape,
    sourceRatio: 3,
    onSnapTick: () => ticks.add(ticks.length),
  );
  addTearDown(c.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Center(
        child: SizedBox.fromSize(
          size: _stage,
          child: GestureCropView(controller: c, image: image),
        ),
      ),
    ),
  );
  return _Rig(c, image, ticks);
}

Offset _centre(WidgetTester tester) =>
    tester.getCenter(find.byType(GestureCropView));

Future<void> _drag(WidgetTester tester, Offset from, Offset by) async {
  final g = await tester.startGesture(from);
  for (var i = 1; i <= 12; i++) {
    await g.moveBy(by / 12);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await g.up();
  await tester.pump();
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 3));
}

void main() {
  testWidgets('one finger moves the picture while it is zoomed in', (
    tester,
  ) async {
    final rig = await _pump(tester);
    rig.controller.zoomBy(3);
    await _settle(tester);
    expect(rig.zoomed, isTrue);
    final before = rig.t.translation;
    await _drag(tester, _centre(tester), const Offset(-40, 0));
    expect(rig.t.translation.dx, lessThan(before.dx - 20));
    final mid = rig.t.translation;
    await _drag(tester, _centre(tester), const Offset(0, 40));
    expect(rig.t.translation.dy, greaterThan(mid.dy + 5));
    await _settle(tester);
    expect(rig.g.covers(rig.t), isTrue);
  });

  testWidgets('one finger follows the finger from the first pixel', (
    tester,
  ) async {
    final rig = await _pump(tester);
    rig.controller.zoomBy(3);
    await _settle(tester);
    final before = rig.t.translation;
    final g = await tester.startGesture(_centre(tester));
    await g.moveBy(const Offset(-30, 0));
    await tester.pump();
    await g.moveBy(const Offset(-10, 0));
    await tester.pump();
    // The slop before the drag counts: nothing is lost at the start.
    expect(before.dx - rig.t.translation.dx, closeTo(40, 1));
    await g.up();
    await _settle(tester);
  });

  testWidgets('two fingers pinch around their centre', (tester) async {
    final rig = await _pump(tester);
    final c = _centre(tester);
    final focal = c + const Offset(30, 0);
    final a = await tester.startGesture(focal + const Offset(-20, 0));
    final b = await tester.startGesture(focal + const Offset(20, 0));
    for (var i = 1; i <= 10; i++) {
      await a.moveBy(const Offset(-6, 0));
      await b.moveBy(const Offset(6, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // The fingers went from 40 to 160 apart: x4.
    expect(rig.t.scale / rig.g.fit.scale, closeTo(4, 0.05));
    expect(rig.controller.isTwisting, isTrue);
    await a.up();
    await b.up();
    await _settle(tester);
    expect(rig.g.covers(rig.t), isTrue);
    expect(rig.controller.isTwisting, isFalse);
  });

  testWidgets('a twist turns the picture, snaps near a quarter, ticks once', (
    tester,
  ) async {
    final rig = await _pump(tester);
    final c = _centre(tester);
    final a = await tester.startGesture(c + const Offset(-60, 0));
    final b = await tester.startGesture(c + const Offset(60, 0));
    // Turn the right finger around the centre in small steps.
    Future<void> turnTo(double degrees) async {
      final r = degrees * math.pi / 180;
      await b.moveTo(c + Offset(60 * math.cos(r), 60 * math.sin(r)));
      await a.moveTo(c - Offset(60 * math.cos(r), 60 * math.sin(r)));
      await tester.pump(const Duration(milliseconds: 16));
    }

    for (var d = 2.0; d <= 20; d += 2) {
      await turnTo(d);
    }
    expect(rig.controller.degrees, closeTo(20, 0.5));
    expect(rig.ticks, isEmpty); // not near a quarter

    await turnTo(87.5); // within 3 degrees of 90
    expect(rig.controller.degrees, closeTo(90, 1e-6));
    expect(rig.ticks, hasLength(1));
    await turnTo(88.5);
    expect(rig.controller.degrees, closeTo(90, 1e-6));
    expect(rig.ticks, hasLength(1)); // still the same snap

    await turnTo(100); // moving away: follows the fingers, no pull back
    expect(rig.controller.degrees, closeTo(100, 0.5));
    expect(rig.ticks, hasLength(1));
    await a.up();
    await b.up();
    await _settle(tester);
    expect(rig.g.covers(rig.t), isTrue);
  });

  testWidgets('the badge shows the angle while twisting', (tester) async {
    final rig = await _pump(tester);
    final c = _centre(tester);
    final a = await tester.startGesture(c + const Offset(-60, 0));
    final b = await tester.startGesture(c + const Offset(60, 0));
    for (var d = 3.0; d <= 12; d += 3) {
      final r = d * math.pi / 180;
      await b.moveTo(c + Offset(60 * math.cos(r), 60 * math.sin(r)));
      await a.moveTo(c - Offset(60 * math.cos(r), 60 * math.sin(r)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('12°'), findsOneWidget);
    await a.up();
    await b.up();
    await _settle(tester);
    expect(rig.controller.isTwisting, isFalse);
  });

  testWidgets('double tap zooms in around the tap and back to fit', (
    tester,
  ) async {
    final rig = await _pump(tester);
    final tapAt = _centre(tester) + const Offset(60, 20);
    final fit = rig.g.fit.scale;
    await tester.tapAt(tapAt);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(tapAt);
    await _settle(tester);
    expect(rig.t.scale / fit, closeTo(2.5, 0.01));
    expect(rig.g.covers(rig.t), isTrue);

    await tester.tapAt(tapAt);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(tapAt);
    await _settle(tester);
    expect(rig.t.scale / fit, closeTo(1, 0.01));
    expect(rig.t.translation.distance, lessThan(0.5));
  });

  testWidgets('two slow taps far apart in time do not zoom', (tester) async {
    final rig = await _pump(tester);
    final at = _centre(tester);
    final p = TestPointer(1);
    Future<void> tap(int ms) async {
      await tester.sendEventToBinding(
        p.down(at, timeStamp: Duration(milliseconds: ms)),
      );
      await tester.sendEventToBinding(
        p.up(timeStamp: Duration(milliseconds: ms + 40)),
      );
    }

    await tap(0);
    await tap(600);
    await _settle(tester);
    expect(rig.t.scale, closeTo(rig.g.fit.scale, 1e-9));
  });

  testWidgets('a fling glides on and stops at the limit', (tester) async {
    final rig = await _pump(tester);
    rig.controller.zoomBy(3);
    await _settle(tester);
    final start = rig.t.translation;
    await tester.fling(
      find.byType(GestureCropView),
      const Offset(-120, 0),
      4000,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final early = rig.t.translation.dx;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final end = rig.t;
    expect(early, lessThan(start.dx - 100)); // gliding well past the drag
    // At the limit: pushing further changes nothing.
    final limit = rig.g.clamp(
      end.copyWith(translation: end.translation + const Offset(-5000, 0)),
    );
    expect(end.translation.dx, closeTo(limit.translation.dx, 1e-6));
    expect(rig.g.covers(end), isTrue);
    expect(rig.controller.isMoving, isFalse);
  });

  testWidgets('past the limit the picture gives way and settles back', (
    tester,
  ) async {
    final rig = await _pump(tester);
    final g = await tester.startGesture(_centre(tester));
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(30, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // Held past the limit: shown uncovered but moved less than the fingers.
    expect(rig.g.covers(rig.t), isFalse);
    expect(rig.t.translation.dx, lessThan(360));
    await g.up();
    await _settle(tester);
    expect(rig.g.covers(rig.t), isTrue);
  });

  testWidgets('rotate buttons turn by 90 degrees and keep the cover', (
    tester,
  ) async {
    final rig = await _pump(tester);
    rig.controller.rotateQuarter(1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(rig.g.covers(rig.t), isTrue); // covered mid-turn too
    await _settle(tester);
    expect(rig.controller.degrees, closeTo(90, 1e-6));
    rig.controller.rotateQuarter(-1);
    rig.controller.rotateQuarter(-1);
    await _settle(tester);
    expect(rig.controller.degrees, closeTo(-90, 1e-6));
    expect(rig.g.covers(rig.t), isTrue);
    for (var i = 0; i < 1; i++) {
      rig.controller.rotateQuarter(1);
      await _settle(tester);
    }
    expect(rig.controller.degrees, closeTo(0, 1e-6));
  });

  testWidgets('reset returns to the first view', (tester) async {
    final rig = await _pump(tester);
    expect(rig.controller.canReset, isFalse);
    rig.controller.zoomBy(2.5);
    rig.controller.nudge(const Offset(1, 0));
    await _settle(tester);
    rig.controller.rotateQuarter(1);
    await _settle(tester);
    expect(rig.controller.canReset, isTrue);
    rig.controller.reset();
    await _settle(tester);
    expect(rig.controller.canReset, isFalse);
    expect(rig.t.rotation, closeTo(0, 1e-9));
    expect(rig.t.scale, closeTo(rig.g.fit.scale, 1e-9));
    expect(rig.t.translation.distance, lessThan(1e-6));
  });

  testWidgets('the stage offers zoom and move as accessibility actions', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final rig = await _pump(tester);
    final node = tester.getSemantics(
      find.bySemanticsLabel(RegExp('Drag to move')),
    );
    expect(node.label, contains('Drag to move'));
    final data = node.getSemanticsData();
    expect(data.hasAction(SemanticsAction.increase), isTrue);
    expect(data.hasAction(SemanticsAction.decrease), isTrue);
    expect(data.hasAction(SemanticsAction.customAction), isTrue);

    final before = rig.t.scale;
    tester.semantics.performAction(
      find.semantics.byLabel(RegExp('Drag to move')),
      SemanticsAction.increase,
    );
    await _settle(tester);
    expect(rig.t.scale, greaterThan(before));
    tester.semantics.performAction(
      find.semantics.byLabel(RegExp('Drag to move')),
      SemanticsAction.decrease,
    );
    await _settle(tester);
    expect(rig.t.scale, closeTo(before, 1e-6));
    handle.dispose();
  });

  testWidgets('a rectangle outline is covered too, turned or not', (
    tester,
  ) async {
    final rig = await _pump(tester, shape: const CropShape.rect(aspect: 4 / 3));
    rig.controller.rotateQuarter(1);
    await _settle(tester);
    rig.controller.zoomBy(2);
    rig.controller.nudge(const Offset(-1, 1));
    await _settle(tester);
    expect(rig.g.covers(rig.t), isTrue);
  });
}

extension on _Rig {
  bool get zoomed => controller.zoom > 2.5;
}
