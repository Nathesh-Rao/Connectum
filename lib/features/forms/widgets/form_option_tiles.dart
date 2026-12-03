import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';

/// A form's icon on a rounded square of its colour.
class FormBadge extends StatelessWidget {
  const FormBadge(
    this.picture, {
    super.key,
    this.size = AppSpacing.formsTile,
    this.iconSize = AppSpacing.formsTileIcon,
    this.radius = AppRadius.mdAll,
  });

  /// The small one of a Recent chip.
  const FormBadge.small(this.picture, {super.key})
    : size = AppSpacing.formsChipTile,
      iconSize = AppSpacing.formsChipIcon,
      radius = AppRadius.controlAll;

  final FormPicture picture;
  final double size;
  final double iconSize;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: picture.tone.tint,
      borderRadius: radius,
      border: Border.all(color: picture.tone.tintStrong),
    ),
    child: Icon(picture.icon, size: iconSize, color: picture.tone.strong),
  );
}

/// The tappable surface of a card or chip: a ripple and a faint tint, nothing
/// lifts. With no [onTap] it is faded and inert.
class _Surface extends StatelessWidget {
  const _Surface({
    required this.color,
    required this.radius,
    required this.semanticsLabel,
    required this.child,
    this.onTap,
  });

  static const double _inertOpacity = 0.5;

  final Color color;
  final BorderRadius radius;
  final String semanticsLabel;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final surface = Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        splashColor: AppColors.primaryTint,
        highlightColor: AppColors.primarySoft,
        child: child,
      ),
    );
    return Semantics(
      container: true,
      button: onTap != null,
      enabled: onTap != null,
      label: semanticsLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: onTap == null
          ? Opacity(opacity: _inertOpacity, child: surface)
          : surface,
    );
  }
}

/// One form of the list: its badge, its name and a chevron.
class FormListCard extends StatelessWidget {
  const FormListCard({
    super.key,
    required this.label,
    required this.picture,
    this.onTap,
    this.semanticsLabel,
  });

  final String label;
  final FormPicture picture;
  final VoidCallback? onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) => _Surface(
    color: AppColors.white,
    radius: AppRadius.lgAll,
    semanticsLabel: semanticsLabel ?? label,
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.formsRow),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          children: [
            FormBadge(picture),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.formsRow,
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: AppSpacing.xs),
              const Icon(
                Icons.chevron_right_rounded,
                size: AppSpacing.formsChevron,
                color: AppColors.muted,
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// A form used lately, as a chip.
class FormRecentChip extends StatelessWidget {
  const FormRecentChip({
    super.key,
    required this.label,
    required this.picture,
    required this.semanticsLabel,
    required this.onTap,
  });

  final String label;
  final FormPicture picture;
  final String semanticsLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Surface(
    color: AppColors.surfaceSubtle,
    radius: AppRadius.cardAll,
    semanticsLabel: semanticsLabel,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.xs,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FormBadge.small(picture),
          const SizedBox(width: AppSpacing.xs),
          ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSpacing.formsChipTextMax,
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.formsChip,
            ),
          ),
        ],
      ),
    ),
  );
}
