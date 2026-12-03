import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';

/// A dashed rounded outline drawn over [child].
class AppDashedBorder extends StatelessWidget {
  const AppDashedBorder({
    super.key,
    required this.child,
    this.color = AppColors.inputBorder,
    this.width = 1,
    this.radius = AppRadius.card,
  });

  final Widget child;
  final Color color;
  final double width;
  final double radius;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: AppDashedBorderPainter(
      color: color,
      width: width,
      radius: radius,
    ),
    child: child,
  );
}

class AppDashedBorderPainter extends CustomPainter {
  const AppDashedBorderPainter({
    required this.color,
    required this.width,
    required this.radius,
  });

  final Color color;
  final double width;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(width / 2),
          Radius.circular(radius),
        ),
      );
    for (final metric in path.computeMetrics()) {
      for (
        var at = 0.0;
        at < metric.length;
        at += AppSpacing.formDash + AppSpacing.formDashGap
      ) {
        canvas.drawPath(
          metric.extractPath(at, at + AppSpacing.formDash),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(AppDashedBorderPainter old) =>
      old.color != color || old.width != width || old.radius != radius;
}
