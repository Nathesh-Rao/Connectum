import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';

/// A fake status bar for screenshots: 9:41, full signal, wifi, full battery.
/// It is drawn over the top inset of the frame; the real status bar is never
/// part of the capture.
class MockStatusBar extends StatelessWidget {
  const MockStatusBar({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final isTall = height > 30;
    return SizedBox(
      height: height,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          isTall ? AppSpacing.xl : AppSpacing.md,
          isTall ? AppSpacing.sm : 0,
          isTall ? AppSpacing.xl : AppSpacing.md,
          0,
        ),
        child: Row(
          children: [
            Text(
              '9:41',
              style: AppText.bodyStrong.copyWith(color: AppColors.ink),
            ),
            const Spacer(),
            const Icon(
              Icons.signal_cellular_alt,
              size: 18,
              color: AppColors.ink,
            ),
            const SizedBox(width: AppSpacing.xxs),
            const Icon(Icons.wifi, size: 18, color: AppColors.ink),
            const SizedBox(width: AppSpacing.xxs),
            const Icon(Icons.battery_full, size: 20, color: AppColors.ink),
          ],
        ),
      ),
    );
  }
}
