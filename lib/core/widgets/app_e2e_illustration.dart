import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';

/// Which story the header picture of an encryption sheet tells.
enum AppE2eScene {
  /// A message waits for a key: the bubble reaches the lock and a key appears.
  waiting,

  /// A chat is protected: the bubble passes the lock and a check appears.
  secured,
}

/// Two phones with a lock between them and a message bubble travelling from
/// one to the other, drawn in code on a transparent background. It loops
/// gently ([cycle]) and sits still when the system asks for no animation.
class AppE2eIllustration extends StatefulWidget {
  const AppE2eIllustration({
    super.key,
    this.scene = AppE2eScene.waiting,
    this.height = AppSpacing.e2eIllustrationHeight,
  });

  static const cycle = Duration(milliseconds: 3600);

  final AppE2eScene scene;
  final double height;

  @override
  State<AppE2eIllustration> createState() => _AppE2eIllustrationState();
}

class _AppE2eIllustrationState extends State<AppE2eIllustration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: AppE2eIllustration.cycle,
  );
  bool _isStill = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isStill = MediaQuery.disableAnimationsOf(context);
    if (isStill == _isStill && (_clock.isAnimating || isStill)) return;
    _isStill = isStill;
    if (isStill) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: CustomPaint(
            key: const ValueKey('e2e-illustration'),
            painter: E2eIllustrationPainter(
              clock: _clock,
              scene: widget.scene,
              isStill: _isStill,
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints one frame of the picture from the clock (0 to 1); [isStill] paints
/// the resting frame instead (the bubble on the first phone, the badge shown).
class E2eIllustrationPainter extends CustomPainter {
  E2eIllustrationPainter({
    required this.clock,
    required this.scene,
    required this.isStill,
  }) : super(repaint: clock);

  final Animation<double> clock;
  final AppE2eScene scene;
  final bool isStill;

  static double _span(double t, double from, double to) =>
      ((t - from) / (to - from)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = clock.value;
    final phoneH = size.height * 0.8;
    final phoneW = math.min(phoneH * 0.54, size.width * 0.22);
    final reach = math.min(size.width * 0.3, phoneW * 2.1);
    final cx = size.width / 2;
    final cy = size.height / 2;
    final left = Offset(cx - reach, cy);
    final right = Offset(cx + reach, cy);

    _phone(canvas, left, phoneW, phoneH);
    _phone(canvas, right, phoneW, phoneH);
    _dots(canvas, left, right, phoneW);

    final bubbleSize = phoneW * 0.52;
    if (isStill) {
      _bubble(canvas, left, bubbleSize, 1);
    } else {
      final p = Curves.easeInOut.transform(_span(t, 0.08, 0.62));
      final arc = -math.sin(math.pi * p) * size.height * 0.1;
      final at = Offset.lerp(left, right, p)! + Offset(0, arc);
      final fadeOut = 1 - _span(t, 0.56, 0.68);
      final fadeIn = _span(t, 0.0, 0.08);
      _bubble(canvas, at, bubbleSize * (0.7 + 0.3 * fadeOut), fadeOut * fadeIn);
    }

    final pulse = isStill ? 0.0 : _span(t, 0.3, 0.55);
    _lock(canvas, Offset(cx, cy), phoneW * 0.78, pulse);

    final badge = isStill
        ? 1.0
        : Curves.easeOutBack.transform(_span(t, 0.66, 0.78)) *
              (1 - _span(t, 0.92, 1.0));
    if (badge > 0) {
      _badge(
        canvas,
        right + Offset(phoneW * 0.34, -phoneH * 0.36),
        phoneW * 0.34 * badge,
        math.min(1.0, badge),
      );
    }
  }

  void _phone(Canvas canvas, Offset c, double w, double h) {
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: c, width: w, height: h),
      Radius.circular(w * 0.2),
    );
    canvas.drawRRect(body, Paint()..color = AppColors.primaryTint);
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.primaryBorder,
    );
    final screen = RRect.fromRectAndRadius(
      Rect.fromCenter(center: c, width: w * 0.8, height: h * 0.8),
      Radius.circular(w * 0.1),
    );
    canvas.drawRRect(screen, Paint()..color = AppColors.white);
    final line = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3
      ..color = AppColors.primaryTintStrong;
    for (var i = 0; i < 2; i++) {
      final y = c.dy + h * (0.12 + 0.12 * i);
      canvas.drawLine(
        Offset(c.dx - w * 0.28, y),
        Offset(c.dx + w * (i == 0 ? 0.28 : 0.1), y),
        line,
      );
    }
  }

  void _dots(Canvas canvas, Offset a, Offset b, double phoneW) {
    final paint = Paint()..color = AppColors.primaryBorder;
    const n = 7;
    for (var i = 1; i < n; i++) {
      final at = Offset.lerp(a, b, i / n)!;
      if ((at.dx - (a.dx + b.dx) / 2).abs() < phoneW * 0.5) continue;
      canvas.drawCircle(at, 2, paint);
    }
  }

  void _bubble(Canvas canvas, Offset c, double size, double opacity) {
    if (opacity <= 0) return;
    final rect = Rect.fromCenter(center: c, width: size, height: size * 0.72);
    final r = RRect.fromRectAndRadius(rect, Radius.circular(size * 0.22));
    final path = Path()
      ..addRRect(r)
      ..moveTo(rect.left + size * 0.12, rect.bottom - 1)
      ..lineTo(rect.left + size * 0.04, rect.bottom + size * 0.18)
      ..lineTo(rect.left + size * 0.3, rect.bottom - 1)
      ..close();
    canvas.drawPath(
      path,
      Paint()..color = AppColors.primaryBright.withValues(alpha: opacity),
    );
    final dot = Paint()..color = AppColors.white.withValues(alpha: opacity);
    for (var i = -1; i <= 1; i++) {
      canvas.drawCircle(c + Offset(i * size * 0.2, 0), size * 0.06, dot);
    }
  }

  void _lock(Canvas canvas, Offset c, double size, double pulse) {
    if (pulse > 0 && pulse < 1) {
      canvas.drawCircle(
        c,
        size * (0.7 + 0.5 * pulse),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = AppColors.yesDot.withValues(alpha: 0.45 * (1 - pulse)),
      );
    }
    canvas.drawCircle(c, size * 0.62, Paint()..color = AppColors.white);
    canvas.drawCircle(
      c,
      size * 0.62,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.yesFill,
    );
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: c + Offset(0, size * 0.1),
        width: size * 0.56,
        height: size * 0.42,
      ),
      Radius.circular(size * 0.08),
    );
    final shackle = Rect.fromCenter(
      center: c + Offset(0, -size * 0.1),
      width: size * 0.34,
      height: size * 0.4,
    );
    canvas.drawArc(
      shackle,
      math.pi,
      math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size * 0.07
        ..strokeCap = StrokeCap.round
        ..color = AppColors.yesText,
    );
    canvas.drawLine(
      shackle.centerLeft,
      shackle.centerLeft + Offset(0, size * 0.1),
      Paint()
        ..strokeWidth = size * 0.07
        ..strokeCap = StrokeCap.round
        ..color = AppColors.yesText,
    );
    canvas.drawLine(
      shackle.centerRight,
      shackle.centerRight + Offset(0, size * 0.1),
      Paint()
        ..strokeWidth = size * 0.07
        ..strokeCap = StrokeCap.round
        ..color = AppColors.yesText,
    );
    canvas.drawRRect(body, Paint()..color = AppColors.yesText);
    canvas.drawCircle(
      c + Offset(0, size * 0.1),
      size * 0.05,
      Paint()..color = AppColors.white,
    );
  }

  void _badge(Canvas canvas, Offset c, double radius, double opacity) {
    final isKey = scene == AppE2eScene.waiting;
    canvas.drawCircle(
      c,
      radius,
      Paint()
        ..color = (isKey ? AppTones.amber.solid : AppColors.yesDot).withValues(
          alpha: opacity,
        ),
    );
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = math.max(1.5, radius * 0.16)
      ..color = AppColors.white.withValues(alpha: opacity);
    if (isKey) {
      final head = c + Offset(-radius * 0.35, 0);
      canvas.drawCircle(head, radius * 0.24, ink);
      canvas.drawLine(
        head + Offset(radius * 0.24, 0),
        c + Offset(radius * 0.55, 0),
        ink,
      );
      canvas.drawLine(
        c + Offset(radius * 0.35, 0),
        c + Offset(radius * 0.35, radius * 0.22),
        ink,
      );
    } else {
      final path = Path()
        ..moveTo(c.dx - radius * 0.38, c.dy)
        ..lineTo(c.dx - radius * 0.08, c.dy + radius * 0.3)
        ..lineTo(c.dx + radius * 0.4, c.dy - radius * 0.28);
      canvas.drawPath(path, ink);
    }
  }

  @override
  bool shouldRepaint(E2eIllustrationPainter old) =>
      old.scene != scene || old.isStill != isStill || old.clock != clock;
}
