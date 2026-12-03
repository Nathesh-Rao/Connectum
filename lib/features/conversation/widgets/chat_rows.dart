import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';

/// "Today", "Yesterday", a weekday or a date, centred between messages, as a
/// small translucent chip in the chat's accent.
class DayDivider extends StatelessWidget {
  const DayDivider({
    super.key,
    required this.label,
    this.style = AppText.caption,
    this.gapAbove,
  });

  final String label;
  final TextStyle style;

  /// The space above the chip, with none below (`ChatGaps`); null keeps the
  /// even space above and below.
  final double? gapAbove;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    return Padding(
      padding: _padOf(gapAbove),
      child: Center(
        child: DecoratedBox(
          key: const ValueKey('day-chip'),
          decoration: BoxDecoration(
            color: p.chipFill,
            borderRadius: AppRadius.pillAll,
            border: Border.all(color: p.incomingBorder),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xxs,
            ),
            child: Text(label, style: style.copyWith(color: p.onChip)),
          ),
        ),
      ),
    );
  }
}

EdgeInsets _padOf(double? gapAbove, [double even = AppSpacing.md]) =>
    gapAbove == null
    ? EdgeInsets.symmetric(vertical: even)
    : EdgeInsets.only(top: gapAbove);

/// "N new messages": a blue line with the count under it, placed at the
/// first unread message when the conversation opened.
class UnreadDivider extends StatelessWidget {
  const UnreadDivider({super.key, required this.label, this.gapAbove});

  final String label;

  /// The space above the line, with none below (`ChatGaps`); null keeps the
  /// even space above and below.
  final double? gapAbove;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    return Padding(
      padding: _padOf(gapAbove),
      child: Container(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.incomingBorder)),
        ),
        child: Text(label, style: AppText.caption.copyWith(color: p.accent)),
      ),
    );
  }
}

/// The top of the list: a spinner while older messages load.
class LoadingOlderRow extends StatelessWidget {
  const LoadingOlderRow({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
    child: Center(child: AppSpinner()),
  );
}

/// The top of the list once there is nothing older.
class StartRow extends StatelessWidget {
  const StartRow({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
    child: Center(
      child: Text('Beginning of conversation', style: AppText.caption),
    ),
  );
}

/// Older messages could not be loaded: the cached ones stay, this row retries.
class OlderErrorRow extends StatelessWidget {
  const OlderErrorRow({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    child: Column(
      children: [
        const Text("Couldn't load older messages", style: AppText.caption),
        AppButton.text(label: 'Retry', onPressed: onRetry),
      ],
    ),
  );
}

/// A small centred line of my own that is not a message: the answer of a `#`
/// command, or "Sent to @name" in the workspace (which opens that chat).
class SystemRow extends StatelessWidget {
  const SystemRow({
    super.key,
    required this.text,
    this.onTap,
    this.isProblem,
    this.style = AppText.caption,
    this.gapAbove,
  });

  final String text;
  final VoidCallback? onTap;
  final bool? isProblem;
  final TextStyle style;

  /// The space above the row, with none below (`ChatGaps`); null keeps the
  /// even space above and below.
  final double? gapAbove;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    return Padding(
      padding: _padOf(gapAbove, AppSpacing.xs),
      child: Center(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xxs,
            ),
            decoration: BoxDecoration(
              color: p.soft,
              borderRadius: AppRadius.controlAll,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    text,
                    textAlign: TextAlign.center,
                    style: style.copyWith(
                      color: isProblem == true ? AppColors.error : p.onSoft,
                    ),
                  ),
                ),
                if (onTap != null)
                  Icon(Icons.chevron_right, size: 14, color: p.onSoft),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
