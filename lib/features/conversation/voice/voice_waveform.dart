import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';

/// Rounded bars with a played and an unplayed part that meet exactly at the
/// playhead. With [onSeek] it is a slider: tap, or drag the thumb (the bars
/// swell under the finger, [onScrub] reports the place, the seek happens on
/// release), and a screen reader steps through it. While [isPlaying] the bars
/// round the playhead move.
class VoiceWaveform extends StatefulWidget {
  const VoiceWaveform({
    super.key,
    required this.shape,
    required this.progress,
    required this.played,
    required this.unplayed,
    this.height = AppSpacing.voiceWaveHeight,
    this.isPlaying = false,
    this.onSeek,
    this.onScrub,
  });

  static const step = 0.1;

  /// Readings from 0 to 1, fitted to as many bars as the width takes.
  final List<double> shape;
  final double progress;
  final Color played;
  final Color unplayed;
  final double height;
  final bool isPlaying;
  final ValueChanged<double>? onSeek;

  /// The place under the dragging finger; null when it lifts.
  final ValueChanged<double?>? onScrub;

  /// [shape] as [count] bars: the loudest of each part, or stretched.
  static List<double> fit(List<double> shape, int count) {
    if (count <= 0) return const [];
    if (shape.isEmpty) return List.filled(count, 0);
    final n = shape.length;
    return [
      for (var i = 0; i < count; i++)
        if (n >= count)
          shape
              .sublist(i * n ~/ count, math.max((i + 1) * n ~/ count, 1))
              .fold(0.0, math.max)
        else
          () {
            final at = count == 1 ? 0.0 : i * (n - 1) / (count - 1);
            final low = at.floor();
            final high = math.min(n - 1, low + 1);
            return shape[low] + (shape[high] - shape[low]) * (at - low);
          }(),
    ];
  }

  @override
  State<VoiceWaveform> createState() => _VoiceWaveformState();
}

class _VoiceWaveformState extends State<VoiceWaveform>
    with SingleTickerProviderStateMixin {
  static const _glide = Duration(milliseconds: 220);

  late final _wave = AnimationController(
    vsync: this,
    duration: AppDurations.spin,
  );
  double? _drag;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(VoiceWaveform old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final isMoving =
        widget.isPlaying && !MediaQuery.disableAnimationsOf(context);
    if (isMoving) {
      if (!_wave.isAnimating) _wave.repeat();
    } else if (_wave.isAnimating) {
      _wave
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  void _scrub(double? at) {
    setState(() => _drag = at);
    widget.onScrub?.call(at);
  }

  static String _percent(double v) => '${(v * 100).round()}%';

  @override
  Widget build(BuildContext context) {
    final seek = widget.onSeek;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final isStill = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        double placeOf(Offset local) {
          final width = box.maxWidth;
          if (width <= 0) return 0;
          final x = (local.dx / width).clamp(0.0, 1.0);
          return isRtl ? 1 - x : x;
        }

        final bars = SizedBox(
          height: widget.height,
          width: double.infinity,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: _drag ?? widget.progress),
            duration: isStill || _drag != null ? Duration.zero : _glide,
            builder: (context, progress, _) => CustomPaint(
              painter: _Bars(
                shape: widget.shape,
                progress: progress,
                played: widget.played,
                unplayed: widget.unplayed,
                isRtl: isRtl,
                hasThumb: seek != null,
                isDragging: _drag != null,
                wave: _wave,
                isWaving: widget.isPlaying && !isStill,
              ),
            ),
          ),
        );
        if (seek == null) return ExcludeSemantics(child: bars);
        final progress = widget.progress;
        const step = VoiceWaveform.step;
        return Semantics(
          container: true,
          slider: true,
          label: VoiceTexts.position,
          value: _percent(progress),
          increasedValue: _percent(math.min(1, progress + step)),
          decreasedValue: _percent(math.max(0, progress - step)),
          onIncrease: () => seek(math.min(1, progress + step)),
          onDecrease: () => seek(math.max(0, progress - step)),
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => seek(placeOf(d.localPosition)),
            onHorizontalDragStart: (d) {
              fireAndLog('voice_wave', HapticFeedback.selectionClick);
              _scrub(placeOf(d.localPosition));
            },
            onHorizontalDragUpdate: (d) => _scrub(placeOf(d.localPosition)),
            onHorizontalDragEnd: (_) {
              final at = _drag;
              _scrub(null);
              if (at != null) seek(at);
            },
            onHorizontalDragCancel: () => _scrub(null),
            child: bars,
          ),
        );
      },
    );
  }
}

class _Bars extends CustomPainter {
  _Bars({
    required this.shape,
    required this.progress,
    required this.played,
    required this.unplayed,
    required this.isRtl,
    required this.hasThumb,
    required this.isDragging,
    required this.wave,
    required this.isWaving,
  }) : super(repaint: wave);

  static const _reach = 5;
  static const _swell = 0.45;

  final List<double> shape;
  final double progress;
  final Color played;
  final Color unplayed;
  final bool isRtl;
  final bool hasThumb;
  final bool isDragging;
  final Animation<double> wave;
  final bool isWaving;

  @override
  void paint(Canvas canvas, Size size) {
    const width = AppSpacing.voiceBarWidth;
    const gap = AppSpacing.voiceBarGap;
    final count = ((size.width + gap) / (width + gap)).floor();
    if (count <= 0) return;
    final slot = size.width / count;
    final heights = VoiceWaveform.fit(shape, count);
    final head = progress.clamp(0.0, 1.0);
    final at = head * count;
    if (isRtl) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    final bars = Path();
    for (var i = 0; i < count; i++) {
      var height = heights[i] * size.height;
      final near = math.max(0.0, 1 - (i + 0.5 - at).abs() / _reach);
      if (isDragging) {
        height *= 1 + _swell * near;
      } else if (isWaving && near > 0) {
        height *= 1 + _swell * near * math.sin(wave.value * math.pi * 2 + i);
      }
      height = height.clamp(width, size.height);
      bars.addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            i * slot + (slot - width) / 2,
            (size.height - height) / 2,
            width,
            height,
          ),
          const Radius.circular(width / 2),
        ),
      );
    }
    canvas.drawPath(bars, Paint()..color = unplayed);
    final x = head * size.width;
    if (head > 0) {
      canvas
        ..save()
        ..clipRect(Rect.fromLTWH(0, 0, x, size.height))
        ..drawPath(bars, Paint()..color = played)
        ..restore();
    }
    if (!hasThumb || (head <= 0 && !isDragging)) return;
    final radius = AppSpacing.voiceThumb * (isDragging ? 1.5 : 1);
    final centre = Offset(
      x.clamp(radius, math.max(radius, size.width - radius)),
      size.height / 2,
    );
    canvas
      ..drawCircle(
        centre,
        radius * (isDragging ? 2 : 1.5),
        Paint()..color = played.withValues(alpha: 0.2),
      )
      ..drawCircle(centre, radius, Paint()..color = played);
  }

  @override
  bool shouldRepaint(_Bars old) =>
      old.progress != progress ||
      old.played != played ||
      old.unplayed != unplayed ||
      old.isRtl != isRtl ||
      old.hasThumb != hasThumb ||
      old.isDragging != isDragging ||
      old.isWaving != isWaving ||
      old.shape != shape;
}

/// The live microphone level: capsules that flow from the end toward the
/// start, fading as they age, the newest growing in.
class VoiceLevelMeter extends StatefulWidget {
  const VoiceLevelMeter({
    super.key,
    required this.levels,
    required this.color,
    this.height = AppSpacing.voiceLiveHeight,
  });

  /// Microphone levels from 0 to 1, oldest first.
  final List<double> levels;
  final Color color;
  final double height;

  @override
  State<VoiceLevelMeter> createState() => _VoiceLevelMeterState();
}

class _VoiceLevelMeterState extends State<VoiceLevelMeter>
    with SingleTickerProviderStateMixin {
  late final _flow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 100),
    value: 1,
  );

  @override
  void didUpdateWidget(VoiceLevelMeter old) {
    super.didUpdateWidget(old);
    final isNew =
        widget.levels.isNotEmpty &&
        (old.levels.length != widget.levels.length ||
            old.levels.last != widget.levels.last);
    if (isNew && !MediaQuery.disableAnimationsOf(context)) {
      _flow.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: widget.height,
      width: double.infinity,
      child: ClipRect(
        child: CustomPaint(
          painter: _Live(
            levels: widget.levels,
            color: widget.color,
            flow: _flow,
            isRtl: Directionality.of(context) == TextDirection.rtl,
          ),
        ),
      ),
    ),
  );
}

class _Live extends CustomPainter {
  _Live({
    required this.levels,
    required this.color,
    required this.flow,
    required this.isRtl,
  }) : super(repaint: flow);

  final List<double> levels;
  final Color color;
  final Animation<double> flow;
  final bool isRtl;

  @override
  void paint(Canvas canvas, Size size) {
    const width = AppSpacing.voiceBarWidth;
    const slot = width + AppSpacing.voiceBarGap;
    final count = (size.width / slot).ceil() + 1;
    if (isRtl) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    final t = flow.value;
    for (var age = 0; age < count; age++) {
      final index = levels.length - 1 - age;
      final level = index < 0 ? 0.0 : levels[index];
      final grow = age == 0 ? t : 1.0;
      final height = math.max(width, level * size.height * grow);
      final x = size.width - slot * (age + t) + AppSpacing.voiceBarGap;
      if (x < -width) break;
      final fade = (x / size.width).clamp(0.0, 1.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, (size.height - height) / 2, width, height),
          const Radius.circular(width / 2),
        ),
        Paint()
          ..color = color.withValues(
            alpha: (index < 0 ? 0.18 : 0.25 + 0.75 * fade),
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_Live old) =>
      old.levels != levels || old.color != color || old.isRtl != isRtl;
}
