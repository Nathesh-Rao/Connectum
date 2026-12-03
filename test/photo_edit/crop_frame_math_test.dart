import 'dart:ui';

import 'package:connectum/features/photo_edit/models/crop_frame_math.dart';
import 'package:connectum/features/photo_edit/models/photo_edit_tool.dart';
import 'package:flutter_test/flutter_test.dart';

const _bounds = Rect.fromLTRB(24, 24, 376, 576);

void main() {
  group('fit', () {
    test('the largest frame of a shape inside the room', () {
      expect(CropFrameMath.fitSize(_bounds, 1), const Size(352, 352));
      final wide = CropFrameMath.fitSize(_bounds, 16 / 9);
      expect(wide.width, 352);
      expect(wide.width / wide.height, closeTo(16 / 9, 1e-9));
      final tall = CropFrameMath.fitSize(_bounds, 9 / 16);
      expect(tall.height, closeTo(552 - 0, 1));
      expect(tall.width / tall.height, closeTo(9 / 16, 1e-9));
      expect(tall.height, lessThanOrEqualTo(_bounds.height));
    });

    test('every preset keeps its ratio and fits', () {
      for (final p in CropPreset.values.where((p) => p.ratio != null)) {
        final s = CropFrameMath.fitSize(_bounds, p.ratio!);
        expect(s.width / s.height, closeTo(p.ratio!, 1e-9), reason: p.label);
        expect(s.width, lessThanOrEqualTo(_bounds.width + 1e-9));
        expect(s.height, lessThanOrEqualTo(_bounds.height + 1e-9));
      }
    });

    test('a shape inside a frame is the largest that fits it', () {
      final s = CropFrameMath.insideSize(const Size(300, 200), 1);
      expect(s, const Size(200, 200));
      final t = CropFrameMath.insideSize(const Size(300, 200), 3);
      expect(t, const Size(300, 100));
    });

    test('presets turn: 4:3 and 3:4, 16:9 and 9:16', () {
      expect(CropPreset.fourThree.turned, CropPreset.threeFour);
      expect(CropPreset.sixteenNine.turned, CropPreset.nineSixteen);
      expect(CropPreset.nineSixteen.turned, CropPreset.sixteenNine);
      expect(CropPreset.square.turned, CropPreset.square);
      expect(CropPreset.free.turned, CropPreset.free);
    });
  });

  group('free handles', () {
    const start = Rect.fromLTRB(100, 100, 300, 400);

    test('a corner moves two edges, the opposite corner stays', () {
      final r = CropFrameMath.resize(
        start,
        FrameHandle.bottomRight,
        const Offset(-40, -60),
        bounds: _bounds,
      );
      expect(r, const Rect.fromLTRB(100, 100, 260, 340));
    });

    test('an edge moves one edge only', () {
      final r = CropFrameMath.resize(
        start,
        FrameHandle.left,
        const Offset(30, 99),
        bounds: _bounds,
      );
      expect(r, const Rect.fromLTRB(130, 100, 300, 400));
      final t = CropFrameMath.resize(
        start,
        FrameHandle.top,
        const Offset(99, -20),
        bounds: _bounds,
      );
      expect(t, const Rect.fromLTRB(100, 80, 300, 400));
    });

    test('never smaller than the minimum, never past the room', () {
      final small = CropFrameMath.resize(
        start,
        FrameHandle.bottomRight,
        const Offset(-500, -500),
        bounds: _bounds,
      );
      expect(small.width, CropFrameMath.minSide);
      expect(small.height, CropFrameMath.minSide);
      expect(small.topLeft, start.topLeft);
      final big = CropFrameMath.resize(
        start,
        FrameHandle.topLeft,
        const Offset(-500, -500),
        bounds: _bounds,
      );
      expect(big.topLeft, _bounds.topLeft);
      expect(big.bottomRight, start.bottomRight);
    });
  });

  group('locked handles', () {
    const start = Rect.fromLTRB(100, 100, 300, 300); // 1:1

    test('a corner keeps the shape and the opposite corner', () {
      final r = CropFrameMath.resize(
        start,
        FrameHandle.bottomRight,
        const Offset(40, 10),
        bounds: _bounds,
        aspect: 1,
      );
      expect(r.topLeft, start.topLeft);
      expect(r.width / r.height, closeTo(1, 1e-9));
      expect(r.width, 240);
    });

    test('an edge keeps the shape and grows about the middle', () {
      final r = CropFrameMath.resize(
        start,
        FrameHandle.right,
        const Offset(60, 0),
        bounds: _bounds,
        aspect: 1,
      );
      expect(r.left, 100);
      expect(r.width, 260);
      expect(r.width / r.height, closeTo(1, 1e-9));
      expect(r.center.dy, closeTo(start.center.dy, 1e-9));
    });

    test('a wide shape stays wide however it is pulled', () {
      const wide = Rect.fromLTRB(50, 100, 338, 262); // 16:9
      for (final h in FrameHandle.values) {
        for (final d in const [
          Offset(-200, -200),
          Offset(200, 200),
          Offset(-30, 80),
          Offset(500, -500),
        ]) {
          final r = CropFrameMath.resize(
            wide,
            h,
            d,
            bounds: _bounds,
            aspect: 16 / 9,
          );
          expect(r.width / r.height, closeTo(16 / 9, 1e-6), reason: '$h $d');
          expect(r.left, greaterThanOrEqualTo(_bounds.left - 1e-6));
          expect(r.right, lessThanOrEqualTo(_bounds.right + 1e-6));
          expect(r.top, greaterThanOrEqualTo(_bounds.top - 1e-6));
          expect(r.bottom, lessThanOrEqualTo(_bounds.bottom + 1e-6));
          expect(r.width, greaterThanOrEqualTo(CropFrameMath.minSide - 1e-6));
        }
      }
    });
  });
}
