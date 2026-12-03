import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import '../../../data/e2e/e2e_texts.dart';

/// What a message that is only waiting for a key shows in its slim bubble: a
/// small hourglass centred on the text block, the line "Waiting for this
/// message. This may take a while." in a small italic, a "Learn more" link and
/// the time inline at the end ([trailing]). The bubble around it opens the
/// sheet on a tap too.
class UnreadablePlaceholder extends StatelessWidget {
  const UnreadablePlaceholder({
    super.key,
    required this.onLearnMore,
    this.trailing,
  });

  final VoidCallback? onLearnMore;

  /// The room for the time at the end of the last line.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    final base = AppText.chatMessage.copyWith(
      fontSize: AppText.sizeBody,
      color: p.waitingText,
      fontStyle: FontStyle.italic,
    );
    final end = trailing;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        ExcludeSemantics(
          child: Icon(
            key: const ValueKey('unreadable-icon'),
            Icons.hourglass_empty_rounded,
            size: AppSpacing.placeholderGlyphSmall,
            color: p.waitingText,
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text.rich(
            TextSpan(
              style: base,
              children: [
                const TextSpan(text: '${E2eTexts.waitingShort} '),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: Semantics(
                    link: true,
                    button: true,
                    label: E2eTexts.learnMore,
                    hint: E2eTexts.learnMoreHint,
                    onTap: onLearnMore,
                    excludeSemantics: true,
                    child: Text(
                      E2eTexts.learnMore,
                      key: const ValueKey('unreadable-learn-more'),
                      style: base.copyWith(
                        color: p.waitingLink,
                        fontStyle: FontStyle.normal,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                if (end != null)
                  WidgetSpan(
                    alignment: PlaceholderAlignment.bottom,
                    child: end,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
