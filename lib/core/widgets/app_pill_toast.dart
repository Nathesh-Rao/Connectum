import 'dart:async';

import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';

/// A very small, quiet line in a pill near the bottom of the screen. It fades
/// in, stays [hold], fades out. One at a time (a new one replaces the old), it
/// never takes a touch, and screen readers hear it.
class AppPillToast {
  AppPillToast._();

  static const hold = Duration(seconds: 2);
  static const fade = AppDurations.fab;

  static OverlayEntry? _entry;
  static Timer? _timer;
  static final _isShown = ValueNotifier(false);

  /// [bottomClearance] is what sits at the foot of the screen (the bottom
  /// bar or a composer, its safe area included); with 0 the pill keeps clear
  /// of the safe area itself.
  static void show(
    BuildContext context,
    String message, {
    double bottomClearance = 0,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    hide();
    final entry = OverlayEntry(
      builder: (context) {
        final media = MediaQuery.of(context);
        final base = bottomClearance > 0
            ? bottomClearance
            : media.viewPadding.bottom;
        return Positioned(
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          bottom: base + media.viewInsets.bottom + AppSpacing.sm,
          child: IgnorePointer(child: _Pill(message: message)),
        );
      },
    );
    _entry = entry;
    overlay.insert(entry);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_entry == entry) _isShown.value = true;
    });
    _timer = Timer(hold, () {
      _isShown.value = false;
      _timer = Timer(fade, hide);
    });
  }

  /// Takes it away at once.
  static void hide() {
    _timer?.cancel();
    _timer = null;
    _isShown.value = false;
    final entry = _entry;
    _entry = null;
    if (entry == null) return;
    entry.remove();
    entry.dispose();
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: AppPillToast._isShown,
    builder: (context, isShown, child) => AnimatedOpacity(
      opacity: isShown ? 1 : 0,
      duration: AppPillToast.fade,
      alwaysIncludeSemantics: true,
      child: child,
    ),
    child: Center(
      child: Semantics(
        container: true,
        liveRegion: true,
        label: message,
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.ink,
            borderRadius: AppRadius.pillAll,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: AppText.body.copyWith(
                color: AppColors.white,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
