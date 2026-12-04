import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';

/// An icon-only action on a tinted circle: 40 dp to see, 44 dp to tap, named
/// by its tooltip and for screen readers. [onPressed] null means not tappable,
/// [isBusy] swaps the icon for a progress ring, [isFloating] is the white,
/// raised circle used over a map, [isFilled] the solid circle of a main action.
class AppCircleIconButton extends StatelessWidget {
  const AppCircleIconButton({
    super.key,
    required this.icon,
    required this.label,
    this.onPressed,
    this.tone = AppTones.primary,
    this.isBusy = false,
    this.isFloating = false,
    this.isFilled = false,
  });

  static const double _disabledOpacity = 0.4;
  static const double _ring = 2;

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final AppTone tone;
  final bool isBusy;
  final bool isFloating;
  final bool isFilled;

  @override
  Widget build(BuildContext context) {
    final ink = isFilled ? AppColors.white : tone.strong;
    final tap = isBusy ? null : onPressed;
    final isDimmed = tap == null && !isBusy;
    final circle = Container(
      width: AppSpacing.circleButton,
      height: AppSpacing.circleButton,
      decoration: BoxDecoration(
        color: isFloating ? AppColors.white : null,
        shape: BoxShape.circle,
        boxShadow: isFloating ? AppShadows.soft : null,
      ),
      child: Material(
        color: isFloating
            ? Colors.transparent
            : isFilled
            ? tone.strong
            : tone.tint,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tap,
          excludeFromSemantics: true,
          child: Center(
            child: isBusy
                ? SizedBox.square(
                    dimension: AppSpacing.circleButtonIcon - _ring * 2,
                    child: CircularProgressIndicator(
                      strokeWidth: _ring,
                      color: ink,
                    ),
                  )
                : Icon(icon, size: AppSpacing.circleButtonIcon, color: ink),
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      button: true,
      enabled: tap != null,
      label: label,
      excludeSemantics: true,
      onTap: tap,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // A tap on a button that cannot be used must not reach what is
          // under it.
          onTap: tap ?? () {},
          child: SizedBox.square(
            dimension: AppSpacing.minTapTarget,
            child: Center(
              child: isDimmed
                  ? Opacity(opacity: _disabledOpacity, child: circle)
                  : circle,
            ),
          ),
        ),
      ),
    );
  }
}
