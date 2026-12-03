import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';

/// The one rounded surface of a composer. From the top: the context card
/// (reply or edit), the attachment carousel, then the input row. A section
/// that is null is closed; opening and closing animate the size with a soft
/// fade and slide, and the corners ease from the pill to a card shape while
/// anything extra is open. It grows upward and stops at 45% of the screen:
/// the extras scroll then, and the input row (whose text scrolls itself)
/// keeps its room. With reduced motion every change is instant.
class ComposerSurface extends StatelessWidget {
  const ComposerSurface({
    super.key,
    required this.input,
    this.contextCard,
    this.carousel,
  });

  final Widget input;
  final Widget? contextCard;
  final Widget? carousel;

  @override
  Widget build(BuildContext context) {
    final isReduced = MediaQuery.disableAnimationsOf(context);
    final duration = isReduced ? Duration.zero : AppDurations.smartControls;
    final hasExtras = contextCard != null || carousel != null;
    final maxHeight =
        MediaQuery.sizeOf(context).height * AppSpacing.composerMaxHeightFactor;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sm,
        AppSpacing.xs,
        AppSpacing.sm,
        AppSpacing.xs,
      ),
      child: AnimatedContainer(
        duration: duration,
        curve: AppCurves.out,
        constraints: BoxConstraints(maxHeight: maxHeight),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: ChatPalette.of(context).incomingBorder),
          borderRadius: BorderRadius.all(
            Radius.circular(
              hasExtras ? AppRadius.composerCard : AppRadius.composerPill,
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ComposerReveal(duration: duration, child: contextCard),
                    ComposerReveal(duration: duration, child: carousel),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.composerPad),
              child: input,
            ),
          ],
        ),
      ),
    );
  }
}

/// A section that opens and closes: the size animates and the content fades
/// and slides. A null [child] is closed; the last content stays drawn while
/// it fades out.
class ComposerReveal extends StatelessWidget {
  const ComposerReveal({
    super.key,
    required this.duration,
    required this.child,
  });

  final Duration duration;
  final Widget? child;

  static const _slide = Offset(0, 0.12);

  @override
  Widget build(BuildContext context) {
    // Reduced motion: no animation widget at all (a zero-length size
    // animation finishes inside layout, which Flutter does not allow).
    if (duration == Duration.zero) {
      return child ?? const SizedBox(width: double.infinity);
    }
    return _animated();
  }

  Widget _animated() => AnimatedSize(
    duration: duration,
    curve: AppCurves.out,
    alignment: Alignment.topCenter,
    child: AnimatedSwitcher(
      duration: duration,
      switchInCurve: AppCurves.out,
      switchOutCurve: AppCurves.out,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: _slide,
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [
          for (final old in previous)
            Positioned(top: 0, left: 0, right: 0, child: old),
          ?current,
        ],
      ),
      child: child == null
          ? const SizedBox(key: ValueKey('closed'), width: double.infinity)
          : KeyedSubtree(key: const ValueKey('open'), child: child!),
    ),
  );
}
