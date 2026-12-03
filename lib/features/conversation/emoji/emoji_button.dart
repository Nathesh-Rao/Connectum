import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'composer_emoji.dart';
import 'emoji_panel.dart';

/// Strings of the emoji button.
class ComposerEmojiTexts {
  ComposerEmojiTexts._();

  static const longPressHint = 'Long press for all emoji';
}

/// The emoji button on the left of the composer field. It shows the smiley;
/// the keyboard icon while the panel is open; and the best suggestion for the
/// word being typed, which cross-fades in with a gentle scale (instantly with
/// reduced motion). A tap runs [ComposerEmoji.onButton] (inserts the suggestion after the
/// word); a long press while a suggestion shows opens the full panel.
class ComposerEmojiButton extends StatelessWidget {
  const ComposerEmojiButton({super.key, required this.emoji});

  final ComposerEmoji emoji;

  static const _scaleFrom = 0.7;

  @override
  Widget build(BuildContext context) {
    final palette = ChatPalette.of(context);
    final isReduced = MediaQuery.disableAnimationsOf(context);
    return TextFieldTapRegion(
      child: Obx(() {
        final isOpen = emoji.isPanelOpen.value;
        final best = emoji.suggestion.value?.best;
        final String label;
        final String? hint;
        final Widget face;
        if (isOpen) {
          label = 'Keyboard';
          hint = null;
          face = Icon(
            Icons.keyboard_outlined,
            key: const ValueKey('emoji-keyboard'),
            size: 24,
            color: palette.accent,
          );
        } else if (best != null) {
          final shown = emoji.shown(best);
          label = 'Insert ${best.label}';
          hint = ComposerEmojiTexts.longPressHint;
          face = Text(
            shown,
            key: ValueKey('emoji-suggest-$shown'),
            textScaler: TextScaler.noScaling,
            style: const TextStyle(fontSize: EmojiMetrics.glyph, height: 1.2),
          );
        } else {
          label = 'Emoji';
          hint = null;
          face = Icon(
            Icons.emoji_emotions_outlined,
            key: const ValueKey('emoji-smiley'),
            size: 24,
            color: palette.onSoft,
          );
        }
        return Semantics(
          button: true,
          label: label,
          hint: hint,
          onTap: emoji.onButton,
          onLongPress: best != null && !isOpen ? emoji.onButtonLongPress : null,
          excludeSemantics: true,
          child: Tooltip(
            message: hint == null ? label : '$label. $hint',
            excludeFromSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: emoji.onButton,
              onLongPress: emoji.onButtonLongPress,
              child: SizedBox(
                width: AppSpacing.composerButton,
                height: AppSpacing.composerButton,
                child: Center(
                  child: isReduced
                      ? face
                      : AnimatedSwitcher(
                          duration: AppDurations.fast,
                          switchInCurve: AppCurves.out,
                          switchOutCurve: AppCurves.out,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: ScaleTransition(
                                  scale: Tween<double>(
                                    begin: _scaleFrom,
                                    end: 1,
                                  ).animate(animation),
                                  child: child,
                                ),
                              ),
                          child: face,
                        ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}
