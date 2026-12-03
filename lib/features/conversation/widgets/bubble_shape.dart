import 'package:flutter/widgets.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import '../models/chat_item.dart';

/// Where the tail sits in a run of messages from one sender. ONE constant:
/// flip [isOnFirstOfRun] to put it on the last bubble of the run instead.
class BubbleTail {
  BubbleTail._();

  /// true: the first bubble of a run has the tail (like WhatsApp). false: the
  /// last one does.
  static const bool isOnFirstOfRun = true;

  static bool hasTail(ChatItem item) =>
      isOnFirstOfRun ? item.isFirstOfRun : item.isLastOfRun;
}

/// A chat bubble and its tail as ONE path: a rounded rectangle (radius
/// [kBubbleRadius]) plus a small curved projection on the top outer corner. The fill, the hairline border
/// and any shadow of a `ShapeDecoration` all follow this path.
///
/// Every bubble reserves the tail's gutter ([AppSpacing.bubbleTailWidth]) on
/// its tail side, with or without a tail, so a run lines up on one edge. The
/// body is the rectangle inside the gutter; the tail reaches into it.
class BubbleShape extends ShapeBorder {
  const BubbleShape({
    required this.hasTail,
    required this.isTailOnRight,
    this.radius = AppRadius.chatBubble,
    this.borderColor,
    this.borderWidth = 1,
    this.isTailFilled = false,
  });

  final bool hasTail;

  /// The tail is on the physical right (my bubble in LTR, theirs in RTL).
  final bool isTailOnRight;
  final double radius;

  /// A hairline drawn along the path; null draws none.
  final Color? borderColor;
  final double borderWidth;

  /// The tail is solid [borderColor] and not only outlined: for a card whose
  /// own fill would leave it looking empty. A header band drawn over the shape
  /// covers it.
  final bool isTailFilled;

  static const double _gutter = AppSpacing.bubbleTailWidth;
  static const double _tailHeight = AppSpacing.bubbleTailHeight;
  static const _maxCached = 96;
  static final _paths = <int, Path>{};

  /// The body rectangle of a bubble of [size]: the whole box less the gutter.
  Rect bodyOf(Size size) => isTailOnRight
      ? Rect.fromLTWH(0, 0, size.width - _gutter, size.height)
      : Rect.fromLTWH(_gutter, 0, size.width - _gutter, size.height);

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final key = Object.hash(
      rect.width,
      rect.height,
      hasTail,
      isTailOnRight,
      radius,
    );
    var path = _paths[key];
    if (path == null) {
      if (_paths.length >= _maxCached) _paths.remove(_paths.keys.first);
      path = _paths[key] = _build(rect.size);
    }
    return rect.topLeft == Offset.zero ? path : path.shift(rect.topLeft);
  }

  Path _build(Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= _gutter || h <= 0) return Path()..addRect(Offset.zero & size);
    // Built with the tail on the left, then mirrored.
    final left = _gutter;
    final bodyW = w - _gutter;
    final r = radius.clamp(0.0, (bodyW < h ? bodyW : h) / 2).toDouble();
    final path = Path();
    if (hasTail) {
      final tailH = _tailHeight < h - r ? _tailHeight : h - r;
      path
        ..moveTo(0, 0)
        ..lineTo(w - r, 0)
        ..arcToPoint(Offset(w, r), radius: Radius.circular(r))
        ..lineTo(w, h - r)
        ..arcToPoint(Offset(w - r, h), radius: Radius.circular(r))
        ..lineTo(left + r, h)
        ..arcToPoint(Offset(left, h - r), radius: Radius.circular(r))
        ..lineTo(left, tailH)
        ..cubicTo(left, tailH * 0.5, left * 0.55, tailH * 0.12, 0, 0)
        ..close();
    } else {
      path.addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, 0, bodyW, h),
          Radius.circular(r),
        ),
      );
    }
    if (!isTailOnRight) return path;
    return path.transform(
      Matrix4(-1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, w, 0, 0, 1).storage,
    );
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final color = borderColor;
    if (color == null) return;
    final path = getOuterPath(rect);
    if (hasTail && isTailFilled) {
      // The gutter, and on to the inner edge of the body's side stroke.
      final width = _gutter + borderWidth / 2;
      canvas
        ..save()
        ..clipRect(
          Rect.fromLTWH(
            isTailOnRight ? rect.right - width : rect.left,
            rect.top,
            width,
            _tailHeight,
          ),
        )
        ..drawPath(path, Paint()..color = color)
        ..restore();
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth
        ..color = color,
    );
  }

  @override
  ShapeBorder scale(double t) => this;

  @override
  bool operator ==(Object other) =>
      other is BubbleShape &&
      other.hasTail == hasTail &&
      other.isTailOnRight == isTailOnRight &&
      other.radius == radius &&
      other.borderColor == borderColor &&
      other.borderWidth == borderWidth &&
      other.isTailFilled == isTailFilled;

  @override
  int get hashCode => Object.hash(
    hasTail,
    isTailOnRight,
    radius,
    borderColor,
    borderWidth,
    isTailFilled,
  );
}

/// The frame of a record-kind card in a chat (a form card, a request): the
/// bubble path with its solid tail, a [kBubbleRecordBorderWidth] border in the
/// colour of the side, and the tail's gutter as padding.
class RecordBubbleFrame {
  RecordBubbleFrame._();

  /// The shape of a record bubble of this side.
  static BubbleShape shapeOf(
    ChatPalette palette, {
    required bool isMine,
    required bool hasTail,
    required bool isRtl,
  }) => BubbleShape(
    hasTail: hasTail,
    isTailOnRight: isMine != isRtl,
    borderColor: palette.recordBorderFor(isMine: isMine),
    borderWidth: kBubbleRecordBorderWidth,
    isTailFilled: true,
  );

  /// The gutter on the tail side, so the card's body lines up with a text
  /// bubble's.
  static EdgeInsetsDirectional gutterOf({required bool isMine}) =>
      EdgeInsetsDirectional.only(
        start: isMine ? 0 : AppSpacing.bubbleTailWidth,
        end: isMine ? AppSpacing.bubbleTailWidth : 0,
      );
}
