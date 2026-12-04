import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import '../../../data/voice/voice_player_service.dart';
import '../widgets/bubble_shell.dart';
import 'voice_waveform.dart';

/// A voice message inside the chat bubble: play or pause and the waveform to
/// seek on; once it plays, the round speed button slides in before them. The
/// last line (a mic, then the time elapsed, under a dragging finger, or the
/// length) is the bubble's time line: its end is left free for it. Playback
/// state comes from the one [VoicePlayerService].
class VoiceBubble extends StatefulWidget {
  const VoiceBubble({
    super.key,
    required this.player,
    required this.item,
    required this.isMine,
    this.sender = '',
  });

  final VoicePlayerService player;
  final VoiceItem item;
  final bool isMine;

  /// Who sent it, for the screen reader.
  final String sender;

  @override
  State<VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<VoiceBubble> {
  /// Where the dragging finger is on the waveform, or null.
  final _scrub = ValueNotifier<double?>(null);
  late List<double> _shape = VoiceNote.shapeOf(widget.item.key);

  VoicePlayerService get player => widget.player;
  VoiceItem get item => widget.item;
  bool get isMine => widget.isMine;
  String get sender => widget.sender;

  @override
  void didUpdateWidget(VoiceBubble old) {
    super.didUpdateWidget(old);
    if (old.item.key != item.key) _shape = VoiceNote.shapeOf(item.key);
  }

  @override
  void dispose() {
    _scrub.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    final ink = p.textFor(isMine: isMine);
    final meta = p.metaFor(isMine: isMine);
    final tone = isMine
        ? AppTone(p.outgoing, p.outgoing)
        : AppTone(p.accent, p.strong);
    // Theirs: solid circles with white on them, to stand out on the soft tint.
    final isFilled = !isMine;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppSpacing.attachmentWidth),
      child: Obx(() {
        final view = player.viewOf(item);
        final phase = view.phase;
        final isLoading = phase == VoicePhase.loading;
        final isPlaying = phase == VoicePhase.playing;
        final isFailed = phase == VoicePhase.failed;
        final isStarted = isPlaying || phase == VoicePhase.paused;
        // Gone again once it has finished (paused back at the start).
        final hasSpeed =
            isPlaying ||
            (phase == VoicePhase.paused && view.position > Duration.zero);
        final seconds = isStarted
            ? view.position.inSeconds
            : view.duration.inSeconds;
        final time = isStarted || view.duration > Duration.zero
            ? VoiceNote.clock(seconds)
            : '--:--';
        final (icon, label) = switch (phase) {
          VoicePhase.playing => (Icons.pause_rounded, VoiceTexts.pause),
          VoicePhase.loading => (
            Icons.close_rounded,
            VoiceTexts.cancelDownload,
          ),
          VoicePhase.failed => (Icons.refresh_rounded, VoiceTexts.retry),
          _ => (Icons.play_arrow_rounded, VoiceTexts.play),
        };
        final length = view.duration > Duration.zero
            ? view.duration.inSeconds
            : item.seconds;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SpeedSlot(
                  isShown: hasSpeed,
                  speed: player.speed.value,
                  tone: tone,
                  isFilled: isFilled,
                  onTap: player.cycleSpeed,
                ),
                Semantics(
                  container: true,
                  button: true,
                  label:
                      '${VoiceTexts.bubbleSemantics(length, sender)}, button to ${isPlaying
                          ? 'pause'
                          : isFailed
                          ? 'try again'
                          : isLoading
                          ? 'cancel'
                          : 'play'}',
                  excludeSemantics: true,
                  onTap: isFailed && !view.canRetry ? null : _toggle,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      AppCircleIconButton(
                        icon: icon,
                        label: label,
                        tone: tone,
                        isFilled: isFilled,
                        onPressed: isFailed && !view.canRetry ? null : _toggle,
                      ),
                      if (isLoading)
                        IgnorePointer(
                          child: SizedBox.square(
                            dimension: AppSpacing.circleButton,
                            child: CircularProgressIndicator(
                              strokeWidth: AppSpacing.voiceRing,
                              value: view.download > 0 ? view.download : null,
                              color: isMine ? p.onOutgoingAccent : p.onAccent,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.xxs),
                Expanded(
                  child: VoiceWaveform(
                    shape: _shape,
                    progress: view.progress,
                    isPlaying: isPlaying,
                    onScrub: (at) => _scrub.value = at,
                    played: isMine ? p.onOutgoing : p.strong,
                    unplayed: isMine
                        ? p.onOutgoing.withValues(alpha: 0.4)
                        : p.accent.withValues(alpha: 0.28),
                    onSeek: isLoading || (isFailed && !view.canRetry)
                        ? null
                        : (at) => fireAndLog(
                            'voice_bubble',
                            () => player.seek(item, at),
                          ),
                  ),
                ),
              ],
            ),
            if (isFailed)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xxs),
                child: Text(
                  view.error ?? VoiceTexts.cantPlay,
                  style: AppText.error.copyWith(color: isMine ? ink : null),
                ),
              ),
            // Last: the bubble's time sits at the end of this line.
            ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.voiceMetaHeight,
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: AppSpacing.xxs,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Icon(
                      Icons.mic_rounded,
                      size: AppSpacing.voiceBadgeIcon,
                      color: meta,
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                    ExcludeSemantics(
                      child: ValueListenableBuilder<double?>(
                        valueListenable: _scrub,
                        builder: (context, at, _) => Text(
                          at == null || view.duration <= Duration.zero
                              ? time
                              : VoiceNote.clock((view.duration * at).inSeconds),
                          maxLines: 1,
                          softWrap: false,
                          style: BubbleFooter.styleOf(context, meta),
                        ),
                      ),
                    ),
                    if (player.isUnplayed(item)) ...[
                      const SizedBox(width: AppSpacing.xxs),
                      Semantics(
                        label: VoiceTexts.notPlayed,
                        child: Padding(
                          padding: const EdgeInsets.only(
                            bottom: AppSpacing.xxs,
                          ),
                          child: DecoratedBox(
                            key: const ValueKey('voice-unplayed'),
                            decoration: BoxDecoration(
                              color: p.accent,
                              shape: BoxShape.circle,
                            ),
                            child: const SizedBox.square(
                              dimension: AppSpacing.voiceDot,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      }),
    );
  }

  void _toggle() => fireAndLog('voice_bubble', () => player.toggle(item));
}

/// Room for the speed button before the play button. It opens with a spin and
/// a small overshoot while the waveform makes way, and folds away again.
class _SpeedSlot extends StatefulWidget {
  const _SpeedSlot({
    required this.isShown,
    required this.speed,
    required this.tone,
    required this.isFilled,
    required this.onTap,
  });

  final bool isShown;
  final double speed;
  final AppTone tone;
  final bool isFilled;
  final VoidCallback onTap;

  @override
  State<_SpeedSlot> createState() => _SpeedSlotState();
}

class _SpeedSlotState extends State<_SpeedSlot>
    with SingleTickerProviderStateMixin {
  static const _turns = -0.4;

  late final _open = AnimationController(
    vsync: this,
    duration: AppDurations.slow,
    reverseDuration: AppDurations.base,
    value: widget.isShown ? 1 : 0,
  );

  @override
  void didUpdateWidget(_SpeedSlot old) {
    super.didUpdateWidget(old);
    if (old.isShown == widget.isShown) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _open.value = widget.isShown ? 1 : 0;
    } else if (widget.isShown) {
      _open.forward();
    } else {
      _open.reverse();
    }
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _open,
    builder: (context, _) {
      final t = _open.value;
      if (t == 0 && !widget.isShown) return const SizedBox.shrink();
      final isClosing = !widget.isShown;
      final width = AppCurves.out.transform(t);
      final scale = isClosing
          ? AppCurves.easeIn.transform(t)
          : AppCurves.softOvershoot.transform(t);
      return IgnorePointer(
        ignoring: isClosing,
        child: ExcludeSemantics(
          excluding: isClosing,
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            widthFactor: width,
            heightFactor: 1,
            child: Opacity(
              opacity: width.clamp(0.0, 1.0),
              child: Transform.rotate(
                angle: (1 - width) * _turns * math.pi * 2,
                child: Transform.scale(
                  scale: scale,
                  child: VoiceSpeedButton(
                    speed: widget.speed,
                    tone: widget.tone,
                    isFilled: widget.isFilled,
                    onTap: widget.onTap,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// 1×, 1.5×, 2× in a circle like the play button's. On a tap the circle dips,
/// a ring runs out from it and the new number rolls up into place.
class VoiceSpeedButton extends StatefulWidget {
  const VoiceSpeedButton({
    super.key,
    required this.speed,
    required this.tone,
    required this.onTap,
    this.isFilled = false,
  });

  final double speed;
  final AppTone tone;
  final VoidCallback onTap;

  /// A solid circle with a white number, like a filled play button.
  final bool isFilled;

  @override
  State<VoiceSpeedButton> createState() => _VoiceSpeedButtonState();
}

class _VoiceSpeedButtonState extends State<VoiceSpeedButton>
    with SingleTickerProviderStateMixin {
  static const _dip = 0.18;
  static const _ring = 0.45;
  static const _roll = Offset(0, 0.9);

  late final _pop = AnimationController(
    vsync: this,
    duration: AppDurations.slow,
    value: 1,
  );

  @override
  void didUpdateWidget(VoiceSpeedButton old) {
    super.didUpdateWidget(old);
    if (old.speed != widget.speed && !MediaQuery.disableAnimationsOf(context)) {
      _pop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  void _next() {
    fireAndLog('voice_speed', HapticFeedback.selectionClick);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final tone = widget.tone;
    final fill = widget.isFilled ? tone.strong : tone.tint;
    final ink = widget.isFilled ? AppColors.white : tone.strong;
    final label = VoiceTexts.speed(widget.speed);
    final isStill = MediaQuery.disableAnimationsOf(context);
    final number = ValueKey(widget.speed);
    return Semantics(
      container: true,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: _next,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _next,
          child: SizedBox.square(
            dimension: AppSpacing.minTapTarget,
            child: Center(
              child: AnimatedBuilder(
                animation: _pop,
                builder: (context, child) {
                  final t = _pop.value;
                  return Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      // Always a child, so the circle after it keeps its
                      // state while the ring comes and goes.
                      Visibility(
                        visible: t < 1,
                        child: Transform.scale(
                          scale: 1 + _ring * AppCurves.out.transform(t),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: fill.withValues(alpha: 1 - t),
                                width: AppSpacing.voiceRing,
                              ),
                            ),
                            child: const SizedBox.square(
                              dimension: AppSpacing.circleButton,
                            ),
                          ),
                        ),
                      ),
                      Transform.scale(
                        scale: 1 - _dip * math.sin(t * math.pi),
                        child: child,
                      ),
                    ],
                  );
                },
                child: Container(
                  width: AppSpacing.circleButton,
                  height: AppSpacing.circleButton,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: fill,
                    shape: BoxShape.circle,
                  ),
                  child: AnimatedSwitcher(
                    duration: isStill ? Duration.zero : AppDurations.base,
                    switchInCurve: AppCurves.out,
                    switchOutCurve: AppCurves.out,
                    // The new number comes from below as the old one leaves
                    // through the top.
                    transitionBuilder: (child, animation) => SlideTransition(
                      position: Tween<Offset>(
                        begin: child.key == number ? _roll : -_roll,
                        end: Offset.zero,
                      ).animate(animation),
                      child: FadeTransition(opacity: animation, child: child),
                    ),
                    child: SizedBox.expand(
                      key: number,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.xxs),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              VoiceNote.speedText(widget.speed),
                              maxLines: 1,
                              softWrap: false,
                              style: AppText.label.copyWith(color: ink),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
