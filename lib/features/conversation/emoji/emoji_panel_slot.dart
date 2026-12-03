import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'composer_emoji.dart';
import 'emoji_panel.dart';

/// Remembers the tallest keyboard seen, so the panel can take its room.
class KeyboardMemory {
  KeyboardMemory._();

  static double height = 0;
}

/// The strip under a composer where the emoji panel stands in for the
/// keyboard. It is as tall as the keyboard was (the last one seen) minus what
/// is already covered (the keyboard still sliding away, or the system bar),
/// so the composer does not move when the panel and the keyboard swap. The
/// panel itself keeps one fixed size inside and is only clipped while the
/// room changes, so the grid is not laid out again on every frame.
class EmojiPanelSlot extends StatefulWidget {
  const EmojiPanelSlot({super.key, required this.emoji});

  final ComposerEmoji emoji;

  @override
  State<EmojiPanelSlot> createState() => _EmojiPanelSlotState();
}

class _EmojiPanelSlotState extends State<EmojiPanelSlot>
    with WidgetsBindingObserver {
  ComposerEmoji get _emoji => widget.emoji;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The screen's Scaffold takes the keyboard out of the MediaQuery its body
  // sees, so the window's own insets are read, and read again as they move.
  @override
  void didChangeMetrics() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final view = View.of(context);
    final ratio = view.devicePixelRatio;
    final inset = view.viewInsets.bottom / ratio;
    final safe = view.viewPadding.bottom / ratio;
    final screenHeight = view.physicalSize.height / ratio;
    return Obx(() {
      final isOpen = _emoji.isPanelOpen.value;
      final isHolding = _emoji.isHolding.value;
      final isSearching = _emoji.isSearching.value;
      if (!isOpen && !isHolding) {
        // The keyboard is the one in charge: learn its height.
        if (inset > KeyboardMemory.height) KeyboardMemory.height = inset;
        return const SizedBox(width: double.infinity);
      }
      final kb = KeyboardMemory.height > 100
          ? KeyboardMemory.height
          : EmojiMetrics.fallbackKeyboard(screenHeight);
      if (isHolding && inset >= kb - 1) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _emoji.releaseHold(),
        );
      }
      final isCompact = isOpen && isSearching;
      final room = isCompact
          ? EmojiMetrics.compactHeight
          : (kb - (inset > safe ? inset : safe)).clamp(0.0, kb);
      final full = isCompact ? EmojiMetrics.compactHeight : kb;
      return ClipRect(
        child: SizedBox(
          height: room,
          width: double.infinity,
          child: OverflowBox(
            alignment: Alignment.topCenter,
            minHeight: full,
            maxHeight: full,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.line)),
              ),
              child: SizedBox(
                height: full,
                child: isOpen
                    ? EmojiPanel(
                        recents: _emoji.recents,
                        isCompact: isCompact,
                        onPick: _emoji.insert,
                        onBackspace: _emoji.backspace,
                        onSearchFocus: (v) => _emoji.isSearching.value = v,
                      )
                    : null,
              ),
            ),
          ),
        ),
      );
    });
  }
}

/// The system back gesture closes an open emoji panel before it leaves the
/// screen.
class EmojiBackGuard extends StatelessWidget {
  const EmojiBackGuard({super.key, required this.emoji, required this.child});

  final ComposerEmoji emoji;
  final Widget child;

  @override
  Widget build(BuildContext context) => Obx(
    () => PopScope(
      canPop: !emoji.isPanelOpen.value,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) emoji.closePanel();
      },
      child: child,
    ),
  );
}
