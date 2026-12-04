import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import '../../../data/voice/voice_player_service.dart';
import 'voice_recorder.dart';
import 'voice_waveform.dart';

/// The microphone that stands where Send does while there is nothing to send.
/// Hold to record; slide toward the start edge to cancel, up to lock; release
/// to send. A screen reader's activate starts a locked recording.
class VoiceMicButton extends StatelessWidget {
  const VoiceMicButton({super.key, required this.recorder});

  final VoiceRecorder recorder;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    return Semantics(
      container: true,
      button: true,
      label: VoiceTexts.record,
      excludeSemantics: true,
      onTap: () => fireAndLog('voice_mic', recorder.startLocked),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => _Hold.start(
          recorder,
          e,
          isRtl: Directionality.of(context) == TextDirection.rtl,
        ),
        // The raw pointer does the work; the button only draws, and the
        // tooltip does not compete for the long press.
        child: IgnorePointer(
          child: AppCircleIconButton(
            icon: Icons.mic_rounded,
            label: VoiceTexts.record,
            tone: AppTone(p.accent, p.strong),
            onPressed: () {},
          ),
        ),
      ),
    );
  }
}

/// One held finger, followed by its pointer wherever it goes: the composer it
/// started on gives way to the recording panel while it is still down.
class _Hold {
  _Hold._(this.recorder, this.pointer, this.from, this.isRtl);

  static final _held = <int, _Hold>{};

  final VoiceRecorder recorder;
  final int pointer;
  final Offset from;
  final bool isRtl;

  static void start(
    VoiceRecorder recorder,
    PointerDownEvent e, {
    required bool isRtl,
  }) {
    if (_held.values.any((h) => h.recorder == recorder)) return;
    final hold = _Hold._(recorder, e.pointer, e.position, isRtl);
    _held[e.pointer] = hold;
    GestureBinding.instance.pointerRouter.addRoute(e.pointer, hold._on);
    fireAndLog('voice_mic', recorder.press);
  }

  void _on(PointerEvent e) {
    if (e is PointerMoveEvent) {
      final delta = e.position - from;
      recorder.drag(
        toStart: math.max(0, isRtl ? delta.dx : -delta.dx),
        up: math.max(0, -delta.dy),
      );
    } else if (e is PointerUpEvent) {
      _end();
      fireAndLog('voice_mic', recorder.release);
    } else if (e is PointerCancelEvent) {
      // A cancelled pointer (a system gesture) must not send.
      _end();
      fireAndLog('voice_mic', recorder.interrupted);
    }
  }

  void _end() {
    _held.remove(pointer);
    GestureBinding.instance.pointerRouter.removeRoute(pointer, _on);
  }
}

/// Wraps the composer: while there is a take, a roomy panel of its own stands
/// in its place (the composer stays alive underneath, so the keyboard and the
/// text are as they were).
class VoiceComposerArea extends StatelessWidget {
  const VoiceComposerArea({
    super.key,
    required this.recorder,
    required this.child,
  });

  final VoiceRecorder recorder;

  /// The ordinary composer.
  final Widget child;

  @override
  Widget build(BuildContext context) => Obx(() {
    final phase = recorder.phase.value;
    final panel = switch (phase) {
      VoiceRecPhase.idle => null,
      VoiceRecPhase.holding => _Panel(
        key: const ValueKey('voice-holding'),
        child: _HoldingBody(recorder: recorder),
      ),
      VoiceRecPhase.locked => _Panel(
        key: const ValueKey('voice-locked'),
        child: _LockedBody(recorder: recorder),
      ),
      VoiceRecPhase.preview || VoiceRecPhase.sending => _Panel(
        key: const ValueKey('voice-preview'),
        child: _PreviewBody(recorder: recorder),
      ),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Visibility(
          visible: phase == VoiceRecPhase.idle,
          maintainState: true,
          child: child,
        ),
        _Reveal(child: panel),
      ],
    );
  });
}

/// Opens, swaps and closes the panel: it grows from the bottom while the new
/// content fades and rises. Instant with reduced motion.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.child});

  static const _rise = Offset(0, 0.16);

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    const empty = SizedBox(
      key: ValueKey('voice-closed'),
      width: double.infinity,
    );
    if (MediaQuery.disableAnimationsOf(context)) return child ?? empty;
    return AnimatedSize(
      duration: AppDurations.base,
      curve: AppCurves.out,
      alignment: Alignment.bottomCenter,
      child: AnimatedSwitcher(
        duration: AppDurations.base,
        switchInCurve: AppCurves.out,
        switchOutCurve: AppCurves.easeIn,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: _rise,
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.bottomCenter,
          children: [
            for (final old in previous)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(child: ExcludeSemantics(child: old)),
              ),
            ?current,
          ],
        ),
        child: child ?? empty,
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.sm,
      AppSpacing.xs,
      AppSpacing.sm,
      AppSpacing.xs,
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: ChatPalette.of(context).incomingBorder),
        borderRadius: BorderRadius.circular(AppRadius.composerCard),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: child,
      ),
    ),
  );
}

/// The pulsing red dot and the running time.
class _Clock extends StatelessWidget {
  const _Clock({required this.recorder});

  final VoiceRecorder recorder;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const _Looping(builder: _dot),
      const SizedBox(width: AppSpacing.xs),
      Obx(() {
        final text = VoiceNote.clock(recorder.elapsed.value.inSeconds);
        return Semantics(
          label: '${VoiceTexts.recording} $text',
          excludeSemantics: true,
          child: Text(
            text,
            maxLines: 1,
            softWrap: false,
            style: AppText.readableStrong,
          ),
        );
      }),
    ],
  );

  static Widget _dot(BuildContext context, double t) => Opacity(
    opacity: 1 - 0.65 * math.sin(t * math.pi),
    child: const DecoratedBox(
      decoration: BoxDecoration(color: AppColors.error, shape: BoxShape.circle),
      child: SizedBox.square(dimension: AppSpacing.voiceDot),
    ),
  );
}

/// Rebuilds with a value running 0 to 1 over and over; still (at 0) with
/// reduced motion.
class _Looping extends StatefulWidget {
  const _Looping({required this.builder});

  final Widget Function(BuildContext context, double t) builder;

  @override
  State<_Looping> createState() => _LoopingState();
}

class _LoopingState extends State<_Looping>
    with SingleTickerProviderStateMixin {
  late final _run = AnimationController(
    vsync: this,
    duration: AppDurations.tourHint,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _run
        ..stop()
        ..value = 0;
    } else if (!_run.isAnimating) {
      _run.repeat();
    }
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _run,
    builder: (context, _) => widget.builder(context, _run.value),
  );
}

class _Live extends StatelessWidget {
  const _Live({required this.recorder});

  final VoiceRecorder recorder;

  @override
  Widget build(BuildContext context) => Obx(
    () => VoiceLevelMeter(
      levels: List.of(recorder.levels),
      color: ChatPalette.of(context).accent,
    ),
  );
}

/// While the finger is down: the time, the live waveform and "slide to cancel"
/// beside the lock track and the large microphone.
class _HoldingBody extends StatelessWidget {
  const _HoldingBody({required this.recorder});

  final VoiceRecorder recorder;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _Clock(recorder: recorder),
                const SizedBox(width: AppSpacing.xs),
                const Expanded(
                  child: Text(
                    VoiceTexts.slideToLock,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: AppText.caption,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            _Live(recorder: recorder),
            const SizedBox(height: AppSpacing.md),
            _SlideHint(recorder: recorder),
          ],
        ),
      ),
      const SizedBox(width: AppSpacing.sm),
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _LockTrack(recorder: recorder),
          const SizedBox(height: AppSpacing.xs),
          _HeldMic(recorder: recorder),
        ],
      ),
    ],
  );
}

/// "Slide to cancel": chevrons ripple toward the start edge, the line follows
/// the finger and turns into "Release to cancel".
class _SlideHint extends StatelessWidget {
  const _SlideHint({required this.recorder});

  static const _nudge = 6.0;

  final VoiceRecorder recorder;

  @override
  Widget build(BuildContext context) {
    final towardStart = Directionality.of(context) == TextDirection.rtl
        ? 1.0
        : -1.0;
    return _Looping(
      builder: (context, t) => Obx(() {
        final drag = recorder.cancelDrag.value;
        final isClose = drag > 0.6;
        return Transform.translate(
          offset: Offset(
            towardStart *
                (math.sin(t * math.pi * 2).abs() * _nudge +
                    drag * AppSpacing.md),
            0,
          ),
          child: Opacity(
            opacity: 1 - drag * 0.3,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isClose
                        ? Icons.delete_outline_rounded
                        : Icons.keyboard_double_arrow_left_rounded,
                    size: AppSpacing.circleButtonIcon,
                    color: isClose ? AppColors.error : AppColors.muted,
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  Text(
                    isClose
                        ? VoiceTexts.releaseToCancel
                        : VoiceTexts.slideToCancel,
                    maxLines: 1,
                    style: isClose ? AppText.error : AppText.caption,
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }
}

/// The track above the microphone: it fills as the finger climbs, arrows
/// drift up it and the lock closes at the top.
class _LockTrack extends StatelessWidget {
  const _LockTrack({required this.recorder});

  final VoiceRecorder recorder;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    return Semantics(
      label: VoiceTexts.slideToLock,
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: AppRadius.pillAll,
        child: SizedBox(
          width: AppSpacing.voiceLockWidth,
          height: AppSpacing.voiceLockHeight,
          child: ColoredBox(
            color: p.soft,
            child: _Looping(
              builder: (context, t) => Obx(() {
                final drag = recorder.lockDrag.value;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: AppSpacing.voiceLockHeight * drag,
                      child: ColoredBox(color: p.softStrong),
                    ),
                    Positioned(
                      top: AppSpacing.xs - drag * AppSpacing.xxs,
                      child: AnimatedScale(
                        scale: 1 + drag * 0.3,
                        duration: AppDurations.fast,
                        child: Icon(
                          drag > 0.6
                              ? Icons.lock_rounded
                              : Icons.lock_open_rounded,
                          size: AppSpacing.circleButtonIcon,
                          color: p.strong,
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: AppSpacing.xxs + t * AppSpacing.md,
                      child: Opacity(
                        opacity:
                            math.sin(t * math.pi).clamp(0.0, 1.0) * 0.8 + 0.2,
                        child: Icon(
                          Icons.keyboard_double_arrow_up_rounded,
                          size: AppSpacing.circleButtonIcon,
                          color: p.accent,
                        ),
                      ),
                    ),
                  ],
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

/// The large microphone under the finger: a ring swells with the voice, and it
/// leans the way the finger slides.
class _HeldMic extends StatelessWidget {
  const _HeldMic({required this.recorder});

  final VoiceRecorder recorder;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    final towardStart = Directionality.of(context) == TextDirection.rtl
        ? 1.0
        : -1.0;
    return ExcludeSemantics(
      child: Obx(() {
        final drag = recorder.cancelDrag.value;
        final up = recorder.lockDrag.value;
        final level = recorder.levels.isEmpty ? 0.0 : recorder.levels.last;
        final isClose = drag > 0.6;
        final color = isClose ? AppColors.error : p.strong;
        return Transform.translate(
          offset: Offset(
            towardStart * drag * AppSpacing.lg,
            -up * AppSpacing.sm,
          ),
          child: SizedBox.square(
            dimension: AppSpacing.voiceMicLarge,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: AnimatedScale(
                    scale:
                        1 +
                        level *
                            (AppSpacing.voiceHalo *
                                2 /
                                AppSpacing.voiceMicLarge),
                    duration: AppDurations.fast,
                    curve: AppCurves.out,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: color.withValues(alpha: 0.2),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: _Looping(
                    builder: (context, t) => Transform.scale(
                      scale: 1 + t * 0.35,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: color.withValues(alpha: 0.35 * (1 - t)),
                            width: AppSpacing.voiceRing,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: AnimatedContainer(
                    duration: AppDurations.fast,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color,
                      boxShadow: AppShadows.fab,
                    ),
                    child: Icon(
                      isClose
                          ? Icons.delete_outline_rounded
                          : Icons.mic_rounded,
                      size: AppSpacing.voiceMicLarge * 0.45,
                      color: AppColors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}

/// A small pill that names the panel's state.
class _Tag extends StatelessWidget {
  const _Tag({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: p.soft, borderRadius: AppRadius.pillAll),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.xxs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: AppSpacing.voiceBadgeIcon, color: p.strong),
            const SizedBox(width: AppSpacing.xxs),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.label.copyWith(color: p.strong),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hands-free: the time, the live waveform, then delete, stop and send.
class _LockedBody extends StatelessWidget {
  const _LockedBody({required this.recorder});

  final VoiceRecorder recorder;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    final tone = AppTone(p.accent, p.strong);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _Clock(recorder: recorder),
            const SizedBox(width: AppSpacing.xs),
            const Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: _Tag(
                  icon: Icons.lock_rounded,
                  text: VoiceTexts.handsFree,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _Live(recorder: recorder),
        const SizedBox(height: AppSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            AppCircleIconButton(
              icon: Icons.delete_outline_rounded,
              label: VoiceTexts.delete,
              tone: AppTones.red,
              onPressed: () => fireAndLog('voice_panel', recorder.delete),
            ),
            AppCircleIconButton(
              icon: Icons.stop_rounded,
              label: VoiceTexts.stop,
              tone: tone,
              onPressed: () =>
                  fireAndLog('voice_panel', recorder.stopToPreview),
            ),
            AppCircleIconButton(
              icon: Icons.arrow_upward_rounded,
              label: VoiceTexts.send,
              tone: tone,
              isFilled: true,
              onPressed: () => fireAndLog('voice_panel', recorder.sendNow),
            ),
          ],
        ),
      ],
    );
  }
}

/// A stopped take: listen and seek, then delete or send. While sending, the
/// upload's progress.
class _PreviewBody extends StatelessWidget {
  const _PreviewBody({required this.recorder});

  final VoiceRecorder recorder;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    final tone = AppTone(p.accent, p.strong);
    return Obx(() {
      final isSending = recorder.phase.value == VoiceRecPhase.sending;
      final take = recorder.take;
      final item = recorder.previewItem;
      final player = recorder.player;
      final view = item == null || player == null ? null : player.viewOf(item);
      final isPlaying = view?.phase == VoicePhase.playing;
      final isStarted = isPlaying || view?.phase == VoicePhase.paused;
      final progress = recorder.upload.value?.progress.value ?? 0;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _Tag(
                    icon: isSending
                        ? Icons.upload_rounded
                        : Icons.headphones_rounded,
                    text: isSending
                        ? VoiceTexts.sendingShort
                        : VoiceTexts.preview,
                  ),
                ),
              ),
              Text(
                VoiceNote.clock(
                  isStarted ? view!.position.inSeconds : take?.seconds ?? 0,
                ),
                maxLines: 1,
                softWrap: false,
                style: AppText.readableStrong,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          DecoratedBox(
            decoration: BoxDecoration(
              color: p.soft,
              borderRadius: AppRadius.lgAll,
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xs),
              child: Row(
                children: [
                  if (player != null)
                    AppCircleIconButton(
                      icon: isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      label: isPlaying ? VoiceTexts.pause : VoiceTexts.play,
                      tone: tone,
                      isFilled: true,
                      onPressed: isSending || item == null
                          ? null
                          : () => fireAndLog(
                              'voice_panel',
                              () => player.toggle(item),
                            ),
                    ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: isSending
                        ? SizedBox(
                            height: AppSpacing.voiceLiveHeight,
                            child: Center(
                              child: Semantics(
                                label: VoiceTexts.sending,
                                child: AppProgressBar(value: progress),
                              ),
                            ),
                          )
                        : VoiceWaveform(
                            shape: [
                              for (final peak in take?.peaks ?? const <int>[])
                                peak / 100,
                            ],
                            height: AppSpacing.voiceLiveHeight,
                            progress: view?.progress ?? 0,
                            isPlaying: isPlaying,
                            played: p.strong,
                            unplayed: p.accent.withValues(alpha: 0.32),
                            onSeek: player == null || item == null
                                ? null
                                : (at) => unawaited(player.seek(item, at)),
                          ),
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              AppCircleIconButton(
                icon: Icons.delete_outline_rounded,
                label: VoiceTexts.delete,
                tone: AppTones.red,
                onPressed: () => fireAndLog('voice_panel', recorder.delete),
              ),
              AppCircleIconButton(
                icon: Icons.arrow_upward_rounded,
                label: VoiceTexts.send,
                tone: tone,
                isFilled: true,
                isBusy: isSending,
                onPressed: () => fireAndLog('voice_panel', recorder.sendNow),
              ),
            ],
          ),
        ],
      );
    });
  }
}

/// Shown above the composer while the microphone is refused.
class VoiceMicOffBar extends StatelessWidget {
  const VoiceMicOffBar({
    super.key,
    required this.recorder,
    required this.onOpenSettings,
  });

  final VoiceRecorder recorder;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) => Obx(
    () => !recorder.isMicOff.value
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xxs,
              AppSpacing.xxs,
              0,
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(VoiceTexts.micOff, style: AppText.error),
                ),
                AppCircleIconButton(
                  icon: Icons.settings_outlined,
                  label: VoiceTexts.openSettings,
                  onPressed: onOpenSettings,
                ),
                AppCircleIconButton(
                  icon: Icons.close_rounded,
                  label: VoiceTexts.dismiss,
                  onPressed: recorder.dismissMicOff,
                ),
              ],
            ),
          ),
  );
}
