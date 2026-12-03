import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';

/// The two things a card left by an older version offers: review it in the
/// form, or discard it.
class LegacyFormActions extends StatelessWidget {
  const LegacyFormActions({
    super.key,
    required this.onReview,
    required this.onDiscard,
  });

  final VoidCallback onReview;
  final VoidCallback onDiscard;

  /// Asks before the answers go.
  static Future<bool> confirmDiscard(BuildContext context) async {
    final isSure = await AppBottomSheet.show<bool>(
      context,
      title: 'Discard this form?',
      child: Builder(
        builder: (sheet) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'It was never saved. What you filled in will be lost.',
              style: AppText.readable,
            ),
            const SizedBox(height: AppSpacing.lg),
            AppButton.primary(
              label: 'Discard',
              isCentered: true,
              onPressed: () => Navigator.of(sheet).pop(true),
            ),
            const SizedBox(height: AppSpacing.xs),
            AppButton.secondary(
              label: 'Cancel',
              onPressed: () => Navigator.of(sheet).pop(false),
            ),
          ],
        ),
      ),
    );
    return isSure == true;
  }

  @override
  Widget build(BuildContext context) {
    // A card with actions leaves its footer to them.
    final footer = AppFormCardScope.maybeOf(context)?.footer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppFormCardActionArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppFormCardActionArea.inset,
            ),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.md,
              children: [
                AppButton.text(label: 'Discard', onPressed: onDiscard),
                AppButton.text(
                  label: 'Review',
                  tone: AppTextButtonTone.accent,
                  onPressed: onReview,
                ),
              ],
            ),
          ),
        ),
        ?footer,
      ],
    );
  }
}
