import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import '../../../data/e2e/e2e_texts.dart';

/// "Learn more" behind a message that is waiting for a key: why it cannot be
/// opened yet and what can be done, with the one real flow when there is one.
class UnreadableMessageSheet extends StatelessWidget {
  const UnreadableMessageSheet({
    super.key,
    required this.reason,
    required this.hasRecovery,
    this.onOpenDevices,
  });

  final UnreadableReason reason;

  /// Recovery is on for the account and this phone can use the code.
  final bool hasRecovery;

  /// Opens the screen where this phone's devices are shown (the existing
  /// approve-this-device flow); null hides the button.
  final VoidCallback? onOpenDevices;

  static Future<void> show(
    BuildContext context, {
    required String? code,
    required bool hasRecovery,
    VoidCallback? onOpenDevices,
  }) {
    final reason = UnreadableReason.of(code);
    if (reason == null) return Future.value();
    return AppBottomSheet.show<void>(
      context,
      title: E2eTexts.waitingTitle2,
      hasHeader: false,
      child: UnreadableMessageSheet(
        reason: reason,
        hasRecovery: hasRecovery,
        onOpenDevices: onOpenDevices,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final steps = E2eTexts.waitingStepsFor(reason, hasRecovery: hasRecovery);
    final isDevices =
        reason == UnreadableReason.notForThisDevice && onOpenDevices != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppE2eIllustration(),
        const SizedBox(height: AppSpacing.sm),
        Semantics(
          header: true,
          child: const Text(E2eTexts.waitingTitle2, style: AppText.title),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(E2eTexts.waitingBodyFor(reason), style: AppText.readable),
        const SizedBox(height: AppSpacing.md),
        Semantics(
          header: true,
          child: const Text(
            E2eTexts.waitingWhatToDo,
            style: AppText.readableStrong,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        for (var i = 0; i < steps.length; i++)
          _Step(number: i + 1, text: steps[i]),
        if (reason == UnreadableReason.notForThisDevice) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            E2eTexts.waitingLater,
            style: AppText.readable.copyWith(color: AppColors.muted),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        if (isDevices) ...[
          AppButton.primary(
            label: E2eTexts.waitingSeeDevices,
            isCentered: true,
            onPressed: () {
              Navigator.of(context).pop();
              onOpenDevices!();
            },
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        AppButton.secondary(
          label: E2eTexts.waitingGotIt,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// "Your messages are end-to-end encrypted": what the lock covers and who can
/// read, opened from the notice at the top of an encrypted chat.
class E2eNoticeSheet extends StatelessWidget {
  const E2eNoticeSheet({super.key});

  static Future<void> show(BuildContext context) => AppBottomSheet.show<void>(
    context,
    title: E2eTexts.noticeTitle,
    hasHeader: false,
    child: const E2eNoticeSheet(),
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppE2eIllustration(scene: AppE2eScene.secured),
        const SizedBox(height: AppSpacing.sm),
        Semantics(
          header: true,
          child: const Text(E2eTexts.noticeTitle, style: AppText.title),
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final text in const [
          E2eTexts.noticeBody1,
          E2eTexts.noticeBody2,
          E2eTexts.noticeBody3,
          E2eTexts.noticeBody4,
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Text(text, style: AppText.readable),
          ),
        const SizedBox(height: AppSpacing.md),
        AppButton.secondary(
          label: E2eTexts.waitingGotIt,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Container(
              width: AppSpacing.stepBadge,
              height: AppSpacing.stepBadge,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppColors.primaryTint,
                shape: BoxShape.circle,
              ),
              child: Text(
                '$number',
                style: AppText.label.copyWith(color: AppColors.primaryStrong),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Semantics(
              label: 'Step $number. $text',
              excludeSemantics: true,
              child: Text(text, style: AppText.readable),
            ),
          ),
        ],
      ),
    );
  }
}
