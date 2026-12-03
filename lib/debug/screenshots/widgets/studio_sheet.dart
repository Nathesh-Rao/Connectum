import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';

/// A bottom sheet drawn inside the frame (a sheet route is a separate layer
/// that the capture cannot see): the backdrop, then the real sheet body on the
/// white sheet card.
class StudioSheet extends StatelessWidget {
  const StudioSheet({
    super.key,
    required this.title,
    required this.child,
    this.maxHeightFraction = 0.9,
    this.hasClose = true,
  });

  final String title;
  final Widget child;
  final double maxHeightFraction;
  final bool hasClose;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * maxHeightFraction;
    return Stack(
      children: [
        const Positioned.fill(
          child: ColoredBox(color: AppColors.sheetBackdrop),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AppSpacing.contentMaxWidth,
              maxHeight: height,
            ),
            child: Material(
              color: AppColors.white,
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadius.sheetTop,
              ),
              clipBehavior: Clip.antiAlias,
              child: AppSheetBody(
                title: title,
                hasClose: hasClose,
                child: child,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
