import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import '../../widgets/location_texts.dart';

/// A small page being read: a soft band sweeps down it and back, each line of
/// text lights as the band passes, and a point twinkles at the bottom turn.
/// It says nothing about how far the reading is.
///
/// The loop runs only while [isRunning], on screen, with tickers on (a covered
/// route stops it) and with motion allowed; otherwise one still frame shows.
class DocumentScanAnimation extends StatefulWidget {
  const DocumentScanAnimation({
    super.key,
    this.size = AppSpacing.documentScanCompact,
    this.isRunning = true,
    this.frozenAt,
  });

  /// The side of the square it is drawn in: [AppSpacing.documentScanCompact]
  /// in a card's tile, [AppSpacing.documentScanMedium] on its own.
  final double size;

  /// False once there is nothing being read.
  final bool isRunning;

  /// A fixed point of the loop (0 to 1) instead of motion.
  final double? frozenAt;

  /// The point of the still frame: the band in the middle of the page.
  static const stillAt = 0.25;

  @override
  State<DocumentScanAnimation> createState() => DocumentScanAnimationState();
}

@visibleForTesting
class DocumentScanAnimationState extends State<DocumentScanAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController loop = AnimationController(
    vsync: this,
    duration: AppDurations.documentScan,
  );
  late final _painter = DocumentScanPainter(loop);
  ScrollPosition? _scroll;
  bool _isStill = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isStill =
        MediaQuery.disableAnimationsOf(context) ||
        View.of(context).platformDispatcher.accessibilityFeatures.reduceMotion;
    final position = Scrollable.maybeOf(context)?.position;
    if (!identical(position, _scroll)) {
      _scroll?.removeListener(_sync);
      _scroll = position?..addListener(_sync);
    }
    _sync();
  }

  @override
  void didUpdateWidget(DocumentScanAnimation old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// Starts or stops the loop for what is true now.
  void _sync() {
    final held =
        widget.frozenAt ?? (_isStill ? DocumentScanAnimation.stillAt : null);
    if (held != null) {
      loop.stop();
      loop.value = held;
      return;
    }
    if (widget.isRunning && _isOnScreen()) {
      if (!loop.isAnimating) loop.repeat();
    } else {
      loop.stop();
    }
  }

  /// False only when it is known to be scrolled out of its list.
  bool _isOnScreen() {
    if (_scroll == null) return true;
    final box = context.findRenderObject();
    final view = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (box is! RenderBox || view is! RenderBox) return true;
    if (!box.attached || !box.hasSize || !view.hasSize) return true;
    final at = box.localToGlobal(Offset.zero, ancestor: view);
    return (at & box.size).overlaps(Offset.zero & view.size);
  }

  @override
  void dispose() {
    _scroll?.removeListener(_sync);
    loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: OcrTexts.reading,
    // Said once as it appears; the words never change.
    liveRegion: true,
    excludeSemantics: true,
    child: RepaintBoundary(
      child: CustomPaint(size: Size.square(widget.size), painter: _painter),
    ),
  );
}

/// Draws one frame from the loop's value. Repaints follow the animation; what
/// depends only on the size is made once.
@visibleForTesting
class DocumentScanPainter extends CustomPainter {
  DocumentScanPainter(this.loop) : super(repaint: loop);

  final Animation<double> loop;

  static const _tone = AppTones.primary;

  /// The length of each line of text, as a part of the widest.
  static const lines = [0.62, 1.0, 0.84, 0.94, 0.5];

  final _fill = Paint();
  final _edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;
  final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _band = Paint();
  final _spark = Paint();

  Size? _made;
  late Rect _page;
  late Path _outline;
  late Path _fold;
  late Path _star;
  late double _bandHeight;

  void _make(Size size) {
    if (_made == size) return;
    _made = size;
    final s = size.shortestSide;
    _page = Rect.fromLTWH(s * 0.17, s * 0.07, s * 0.66, s * 0.86);
    final r = s * 0.09;
    final f = s * 0.2;
    _outline = Path()
      ..moveTo(_page.left + r, _page.top)
      ..lineTo(_page.right - f, _page.top)
      ..lineTo(_page.right, _page.top + f)
      ..lineTo(_page.right, _page.bottom - r)
      ..quadraticBezierTo(
        _page.right,
        _page.bottom,
        _page.right - r,
        _page.bottom,
      )
      ..lineTo(_page.left + r, _page.bottom)
      ..quadraticBezierTo(
        _page.left,
        _page.bottom,
        _page.left,
        _page.bottom - r,
      )
      ..lineTo(_page.left, _page.top + r)
      ..quadraticBezierTo(_page.left, _page.top, _page.left + r, _page.top)
      ..close();
    _fold = Path()
      ..moveTo(_page.right - f, _page.top)
      ..lineTo(_page.right - f, _page.top + f - r / 2)
      ..quadraticBezierTo(
        _page.right - f,
        _page.top + f,
        _page.right - f + r / 2,
        _page.top + f,
      )
      ..lineTo(_page.right, _page.top + f);
    final ray = s * 0.11;
    final waist = ray * 0.28;
    _star = Path()
      ..moveTo(0, -ray)
      ..quadraticBezierTo(waist, -waist, ray, 0)
      ..quadraticBezierTo(waist, waist, 0, ray)
      ..quadraticBezierTo(-waist, waist, -ray, 0)
      ..quadraticBezierTo(-waist, -waist, 0, -ray)
      ..close();
    _bandHeight = s * 0.3;
    final clear = _tone.solid.withValues(alpha: 0);
    _band.shader =
        LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [clear, _tone.solid.withValues(alpha: 0.34), clear],
        ).createShader(
          Rect.fromLTWH(_page.left, -_bandHeight / 2, _page.width, _bandHeight),
        );
    _edge
      ..color = _tone.solid.withValues(alpha: 0.65)
      ..strokeWidth = math.max(1, s * 0.035);
    _fill.color = _tone.tint;
  }

  /// Where the band is, 0 at the top of the page and 1 at the bottom: down in
  /// the first half of the loop and up in the second, easing at each end.
  static double bandAt(double t) =>
      Curves.easeInOut.transform(t <= 0.5 ? t * 2 : (1 - t) * 2);

  @override
  void paint(Canvas canvas, Size size) {
    _make(size);
    final s = size.shortestSide;
    final t = loop.value;
    final bandY = _page.top + bandAt(t) * _page.height;
    canvas.drawPath(_outline, _fill);

    final left = _page.left + s * 0.1;
    final widest = _page.width - s * 0.2;
    final first = _page.top + s * 0.27;
    final gap = (_page.bottom - s * 0.13 - first) / (lines.length - 1);
    for (var i = 0; i < lines.length; i++) {
      final y = first + gap * i;
      // How near the band is: the line lights, thickens, then relaxes.
      final lit = math.max(0.0, 1 - (y - bandY).abs() / (gap * 1.2));
      _line
        ..color = _tone.solid.withValues(alpha: 0.28 + 0.72 * lit)
        ..strokeWidth = s * (0.045 + 0.022 * lit);
      canvas.drawLine(
        Offset(left, y),
        Offset(left + widest * lines[i], y),
        _line,
      );
    }

    canvas
      ..save()
      ..clipPath(_outline)
      ..translate(0, bandY)
      ..drawRect(
        Rect.fromLTWH(_page.left, -_bandHeight / 2, _page.width, _bandHeight),
        _band,
      )
      ..restore()
      ..drawPath(_outline, _edge)
      ..drawPath(_fold, _edge);

    // The twinkle at the bottom turn, once a loop.
    final spark = math.max(0.0, 1 - (t - 0.5).abs() / 0.13);
    if (spark <= 0) return;
    _spark.color = _tone.solid.withValues(alpha: spark);
    canvas
      ..save()
      ..translate(_page.right, _page.bottom - s * 0.03)
      ..scale(0.4 + 0.6 * spark)
      ..drawPath(_star, _spark)
      ..restore();
  }

  @override
  bool shouldRepaint(DocumentScanPainter old) => old.loop != loop;
}
