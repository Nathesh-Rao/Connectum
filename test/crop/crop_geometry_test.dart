import 'dart:math' as math;
import 'dart:ui';

import 'package:connectum/core/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

CropGeometry _geo({
  Size image = const Size(800, 400),
  CropShape shape = const CropShape.circle(coversBounds: true),
  Size shapeSize = const Size(300, 300),
  double sourceRatio = 1,
}) => CropGeometry(
  imageSize: image,
  shape: shape,
  shapeSize: shapeSize,
  sourceRatio: sourceRatio,
);

void main() {
  final shapes = <String, CropGeometry>{
    'wide, round window, square covered': _geo(),
    'wide, round window only': _geo(shape: const CropShape.circle()),
    'tall, rectangle': _geo(
      image: const Size(300, 900),
      shape: const CropShape.rect(aspect: 4 / 3),
      shapeSize: const Size(320, 240),
    ),
    'square': _geo(image: const Size(500, 500)),
  };

  group('the picture always covers the outline after a clamp', () {
    for (final e in shapes.entries) {
      test(e.key, () {
        final g = e.value;
        final rng = math.Random(7);
        for (var i = 0; i < 400; i++) {
          final t = CropTransform(
            translation: Offset(
              (rng.nextDouble() - 0.5) * 2000,
              (rng.nextDouble() - 0.5) * 2000,
            ),
            scale: rng.nextDouble() * 6 + 0.01,
            rotation: (rng.nextDouble() - 0.5) * 4 * math.pi,
          );
          final c = g.clamp(t);
          expect(g.covers(c), isTrue, reason: '$t -> $c');
          expect(c.scale, greaterThanOrEqualTo(g.minScale(c.rotation) - 1e-9));
          expect(c.scale, lessThanOrEqualTo(g.maxScale(c.rotation) + 1e-9));
        }
      });
    }

    test('at 45 degrees a wide picture needs a bigger scale than at 0', () {
      final g = _geo();
      final atZero = g.minScale(0);
      final at45 = g.minScale(math.pi / 4);
      expect(at45, greaterThan(atZero * 1.3));
      final t = g.clamp(CropTransform(scale: 0.1, rotation: math.pi / 4));
      expect(t.scale, closeTo(at45, 1e-9));
      expect(g.covers(t), isTrue);
      // Every corner of the outline is inside the picture.
      for (final p in g.sourceCorners(t)) {
        expect(p.dx, inInclusiveRange(-0.01, 800.01));
        expect(p.dy, inInclusiveRange(-0.01, 400.01));
      }
    });
  });

  test('the fit is the smallest covering scale, centred', () {
    final g = _geo();
    expect(g.fit.scale, closeTo(300 / 400, 1e-9));
    expect(g.covers(g.fit), isTrue);
    expect(g.covers(g.fit.copyWith(scale: g.fit.scale * 0.9)), isFalse);
  });

  group('the largest zoom', () {
    test('is about six times the fit for a big picture', () {
      final g = _geo(sourceRatio: 4);
      expect(g.maxScale(0), closeTo(g.minScale(0) * 6, 1e-9));
    });

    test('is lower when the picture has few pixels', () {
      final g = _geo(image: const Size(320, 320));
      expect(g.maxScale(0), lessThan(g.minScale(0) * 6));
      expect(g.maxScale(0), greaterThanOrEqualTo(g.minScale(0)));
    });
  });

  test('a pinch keeps the point under the fingers where it was', () {
    const start = CropTransform(
      translation: Offset(30, -20),
      scale: 1.2,
      rotation: 0.3,
    );
    const from = Offset(50, 40);
    const to = Offset(70, 10);
    final t = start.about(from: from, to: to, ratio: 1.8, turn: 0.5);
    // The picture point that was under [from] is now under [to].
    Offset toLocal(CropTransform c, Offset p) =>
        rotateOffset(p - c.translation, -c.rotation) / c.scale;
    final before = toLocal(start, from);
    final after = toLocal(t, to);
    expect(after.dx, closeTo(before.dx, 1e-9));
    expect(after.dy, closeTo(before.dy, 1e-9));
    expect(t.scale, closeTo(1.2 * 1.8, 1e-9));
    expect(t.rotation, closeTo(0.8, 1e-9));
  });

  group('rubber band', () {
    test('leaves a covered view alone', () {
      final g = _geo();
      final t = g.fit.aroundFocal(Offset.zero, 2);
      expect(g.rubberBand(t), t);
    });

    test('gives way past the edge but less than the finger went', () {
      final g = _geo();
      final base = g.clamp(g.fit.aroundFocal(Offset.zero, 2));
      final far = base.copyWith(
        translation: base.translation + const Offset(900, 0),
      );
      final shown = g.rubberBand(far);
      final limit = g.clamp(far);
      expect(shown.translation.dx, greaterThan(limit.translation.dx));
      expect(shown.translation.dx, lessThan(far.translation.dx));
    });

    test('shrinking below the fit is damped, not blocked', () {
      final g = _geo();
      final shown = g.rubberBand(g.fit.copyWith(scale: g.fit.scale * 0.5));
      expect(shown.scale, lessThan(g.fit.scale));
      expect(shown.scale, greaterThan(g.fit.scale * 0.5));
    });
  });

  test('moving to a new stage size keeps the view and the cover', () {
    final a = _geo();
    final b = _geo(shapeSize: const Size(200, 200));
    final t = a.clamp(a.fit.aroundFocal(const Offset(20, 10), 2.5));
    final moved = a.carryTo(b, t);
    expect(b.covers(moved), isTrue);
    expect(moved.scale, closeTo(t.scale * 200 / 300, 1e-9));
  });

  test('wrapAngle brings turns into half a circle either way', () {
    expect(wrapAngle(3 * math.pi / 2), closeTo(-math.pi / 2, 1e-9));
    expect(wrapAngle(-2 * math.pi), closeTo(0, 1e-9));
    expect(wrapAngle(math.pi), closeTo(math.pi, 1e-9));
  });

  test('a shape is sized into the stage with its inset', () {
    expect(
      const CropShape.circle().sizeIn(const Size(400, 600), 16),
      const Size(368, 368),
    );
    final r = const CropShape.rect(aspect: 2).sizeIn(const Size(400, 600), 0);
    expect(r, const Size(400, 200));
  });
}
