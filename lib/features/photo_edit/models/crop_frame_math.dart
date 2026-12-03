import 'dart:math' as math;
import 'dart:ui';

import 'photo_edit_tool.dart';

/// The pure maths of the crop frame on the stage: where a grip drag takes the
/// frame, and the largest frame of a shape that fits. No widgets, no state.
class CropFrameMath {
  CropFrameMath._();

  /// The smallest the frame may be on either side, so two neighbouring grips
  /// (44 dp each) never overlap.
  static const minSide = 96.0;

  /// The room the frame may use: the stage with [inset] kept free all round,
  /// so the grips outside the frame stay on screen.
  static Rect boundsOf(Size stage, double inset) => Rect.fromLTRB(
    inset,
    inset,
    math.max(inset + 1, stage.width - inset),
    math.max(inset + 1, stage.height - inset),
  );

  /// The largest size of [aspect] (width over height) inside [bounds].
  static Size fitSize(Rect bounds, double aspect) {
    final width = math.min(bounds.width, bounds.height * aspect);
    return Size(width, width / aspect);
  }

  /// The largest size of [aspect] inside [outer].
  static Size insideSize(Size outer, double aspect) {
    final width = math.min(outer.width, outer.height * aspect);
    return Size(width, width / aspect);
  }

  /// [start] after [handle] has been dragged by [delta], kept inside
  /// [bounds] and at least [minSide] each way. With an [aspect] the frame
  /// keeps its shape: a corner follows the larger of the two moves with the
  /// opposite corner fixed, an edge resizes about the frame's middle.
  static Rect resize(
    Rect start,
    FrameHandle handle,
    Offset delta, {
    required Rect bounds,
    double? aspect,
    double minSide = CropFrameMath.minSide,
  }) {
    var l = start.left, t = start.top, r = start.right, b = start.bottom;
    if (handle.isLeft) l += delta.dx;
    if (handle.isRight) r += delta.dx;
    if (handle.isTop) t += delta.dy;
    if (handle.isBottom) b += delta.dy;
    if (aspect == null) {
      if (handle.isLeft) l = l.clamp(bounds.left, r - minSide);
      if (handle.isRight) r = r.clamp(l + minSide, bounds.right);
      if (handle.isTop) t = t.clamp(bounds.top, b - minSide);
      if (handle.isBottom) b = b.clamp(t + minSide, bounds.bottom);
      return Rect.fromLTRB(l, t, r, b);
    }
    return _resizeLocked(
      start,
      handle,
      Rect.fromLTRB(l, t, r, b),
      bounds,
      aspect,
      minSide,
    );
  }

  static Rect _resizeLocked(
    Rect start,
    FrameHandle handle,
    Rect moved,
    Rect bounds,
    double aspect,
    double minSide,
  ) {
    final smallest = math.max(minSide, minSide * aspect);
    if (handle.isCorner) {
      final ax = handle.isLeft ? start.right : start.left;
      final ay = handle.isTop ? start.bottom : start.top;
      final cx = handle.isLeft ? moved.left : moved.right;
      final cy = handle.isTop ? moved.top : moved.bottom;
      var w = (cx - ax).abs();
      final h = (cy - ay).abs();
      if (w / aspect < h) w = h * aspect;
      final room = math.min(
        handle.isLeft ? ax - bounds.left : bounds.right - ax,
        (handle.isTop ? ay - bounds.top : bounds.bottom - ay) * aspect,
      );
      w = math.max(math.min(w, room), math.min(smallest, room)).toDouble();
      final height = w / aspect;
      final x = handle.isLeft ? ax - w : ax;
      final y = handle.isTop ? ay - height : ay;
      return Rect.fromLTWH(x, y, w, height);
    }
    var w = handle.movesX ? moved.width : moved.height * aspect;
    final centre = start.center;
    final maxW = math.min(
      handle.movesX
          ? (handle.isLeft
                ? start.right - bounds.left
                : bounds.right - start.left)
          : bounds.width,
      handle.movesX
          ? bounds.height * aspect
          : (handle.isTop
                    ? start.bottom - bounds.top
                    : bounds.bottom - start.top) *
                aspect,
    );
    w = math.max(math.min(w, maxW), math.min(smallest, maxW)).toDouble();
    final h = w / aspect;
    if (handle.movesX) {
      final left = handle.isLeft ? start.right - w : start.left;
      final top = (centre.dy - h / 2)
          .clamp(bounds.top, math.max(bounds.top, bounds.bottom - h))
          .toDouble();
      return Rect.fromLTWH(left, top, w, h);
    }
    final top = handle.isTop ? start.bottom - h : start.top;
    final left = (centre.dx - w / 2)
        .clamp(bounds.left, math.max(bounds.left, bounds.right - w))
        .toDouble();
    return Rect.fromLTWH(left, top, w, h);
  }
}
