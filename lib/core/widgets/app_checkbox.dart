import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';

/// A labelled checkbox with an optional helper line. The whole row is the
/// tap target (at least [AppSpacing.iconButton] high) and reads as one
/// checkbox to a screen reader.
class AppCheckbox extends StatelessWidget {
  const AppCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.helper,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    final isReduced = MediaQuery.disableAnimationsOf(context);
    final change = onChanged;
    return Semantics(
      container: true,
      checked: value,
      enabled: change != null,
      label: helper == null ? label : '$label. $helper',
      excludeSemantics: true,
      onTap: change == null ? null : () => change(!value),
      child: InkWell(
        borderRadius: AppRadius.controlAll,
        onTap: change == null ? null : () => change(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.iconButton),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xxs),
                  child: AnimatedContainer(
                    duration: isReduced ? Duration.zero : AppDurations.fast,
                    width: AppSpacing.checkBox,
                    height: AppSpacing.checkBox,
                    decoration: BoxDecoration(
                      color: value ? AppColors.primary : AppColors.white,
                      borderRadius: BorderRadius.circular(AppRadius.segment),
                      border: Border.all(
                        color: value ? AppColors.primary : AppColors.muted,
                        width: AppSpacing.checkBorder,
                      ),
                    ),
                    child: value
                        ? const Icon(
                            Icons.check,
                            size: AppSpacing.checkIcon,
                            color: AppColors.white,
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: AppText.bodyStrong),
                      if (helper != null) Text(helper!, style: AppText.caption),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
