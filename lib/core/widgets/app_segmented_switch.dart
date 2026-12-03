import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';

/// One choice of an [AppSegmentedSwitch]. [count] shows a small badge when
/// above zero; [icon] is shown before the label, and alone when the labels
/// do not fit. [key] goes on the segment's tap area.
class AppSegment<T> {
  const AppSegment({
    required this.value,
    required this.label,
    this.icon,
    this.count = 0,
    this.key,
  });

  final T value;
  final String label;
  final IconData? icon;
  final int count;
  final Key? key;
}

enum _Mode { labeled, icons }

/// A compact pill switch: a tonal track, a white thumb that slides to the
/// chosen segment (and follows a drag across the track), the chosen label
/// strong and the others muted. Two segments or five: the segments share the
/// width equally when they fit, show only their icons (with tooltips) when
/// the labels do not, and scroll sideways when even that is too wide. The
/// switch is as wide as its content, never stretched. [value] null (or one
/// no segment holds) shows no thumb.
class AppSegmentedSwitch<T> extends StatefulWidget {
  const AppSegmentedSwitch({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
  });

  final List<AppSegment<T>> segments;
  final T? value;
  final ValueChanged<T> onChanged;

  /// Spoken for the whole group.
  final String? semanticLabel;

  @override
  State<AppSegmentedSwitch<T>> createState() => _AppSegmentedSwitchState<T>();
}

class _AppSegmentedSwitchState<T> extends State<AppSegmentedSwitch<T>> {
  /// The segment under a drag in progress; the thumb shows it before the
  /// release chooses it.
  int? _dragIndex;

  static const _selectedWeight = FontWeight.w600;

  int get _selected {
    final v = widget.value;
    if (v == null) return -1;
    return widget.segments.indexWhere((s) => s.value == v);
  }

  TextStyle _style({required bool isSelected}) => AppText.readable.copyWith(
    height: 1.2,
    fontWeight: isSelected ? _selectedWeight : FontWeight.w500,
    color: isSelected ? AppColors.primaryStrong : AppInbox.tabMuted,
  );

  double _textWidth(BuildContext context, String text, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final w = tp.width;
    tp.dispose();
    return w;
  }

  double _badgeWidth(BuildContext context, int count) {
    if (count <= 0) return 0;
    final w = _textWidth(
      context,
      count > 99 ? '99+' : '$count',
      AppText.caption,
    );
    return (w + AppSpacing.xs).clamp(
      AppSpacing.segmentedBadge,
      double.infinity,
    );
  }

  /// The widest segment with its label (and icon, and badge).
  double _labeledWidth(BuildContext context) {
    final style = _style(isSelected: true);
    var widest = 0.0;
    for (final s in widget.segments) {
      var w = AppSpacing.sm * 2 + _textWidth(context, s.label, style);
      if (s.icon != null) w += AppSpacing.segmentedIcon + AppSpacing.xxs;
      final badge = _badgeWidth(context, s.count);
      if (badge > 0) w += AppSpacing.xxs + badge;
      if (w > widest) widest = w;
    }
    return widest;
  }

  double _iconsWidth(BuildContext context) {
    var widest = AppSpacing.minTapTarget;
    for (final s in widget.segments) {
      final badge = _badgeWidth(context, s.count);
      final w = AppSpacing.sm * 2 + AppSpacing.segmentedIcon + badge;
      if (w > widest) widest = w;
    }
    return widest;
  }

  void _commit(int i) {
    if (i < 0 || i >= widget.segments.length) return;
    if (i == _selected) return;
    widget.onChanged(widget.segments[i].value);
  }

  int _indexAt(double dx, double segW, double total) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final x = (isRtl ? total - dx : dx) - AppSpacing.segmentedPad;
    return (x / segW).floor().clamp(0, widget.segments.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.segments.length;
    if (n == 0) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, box) {
        const pad = AppSpacing.segmentedPad * 2;
        final room = box.maxWidth;
        final labeled = _labeledWidth(context);
        final icons = _iconsWidth(context);
        final hasAllIcons = widget.segments.every((s) => s.icon != null);
        var mode = _Mode.labeled;
        var segW = labeled;
        if (labeled * n + pad > room && hasAllIcons) {
          mode = _Mode.icons;
          segW = icons;
        }
        final total = segW * n + pad;
        final isScrolling = total > room;
        final track = _buildTrack(context, mode, segW, total, isScrolling);
        if (!isScrolling) return track;
        return SizedBox(
          width: room,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: track,
          ),
        );
      },
    );
  }

  Widget _buildTrack(
    BuildContext context,
    _Mode mode,
    double segW,
    double total,
    bool isScrolling,
  ) {
    final isReduced = MediaQuery.disableAnimationsOf(context);
    final duration = isReduced ? Duration.zero : AppDurations.smartControls;
    final shown = _dragIndex ?? _selected;
    final n = widget.segments.length;
    final stack = SizedBox(
      width: total,
      height: AppSpacing.minTapTarget,
      child: Stack(
        children: [
          Center(
            child: SizedBox(
              height: AppSpacing.segmentedHeight,
              width: total,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: AppInbox.trackFill,
                  borderRadius: AppRadius.pillAll,
                ),
                child: Stack(
                  children: [
                    if (shown >= 0)
                      AnimatedPositionedDirectional(
                        key: const ValueKey('segmented-thumb'),
                        duration: duration,
                        curve: AppCurves.out,
                        start: AppSpacing.segmentedPad + shown * segW,
                        top: AppSpacing.segmentedPad,
                        bottom: AppSpacing.segmentedPad,
                        width: segW,
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppInbox.thumbFill,
                            borderRadius: AppRadius.pillAll,
                            boxShadow: AppInbox.thumbShadow,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.segmentedPad,
            ),
            child: Row(
              children: [
                for (var i = 0; i < n; i++)
                  SizedBox(
                    width: segW,
                    height: AppSpacing.minTapTarget,
                    child: _SegmentButton<T>(
                      key: widget.segments[i].key,
                      segment: widget.segments[i],
                      isSelected: i == _selected,
                      isIconOnly: mode == _Mode.icons,
                      duration: duration,
                      selectedStyle: _style(isSelected: true),
                      idleStyle: _style(isSelected: false),
                      badgeWidth: _badgeWidth(
                        context,
                        widget.segments[i].count,
                      ),
                      onTap: () => _commit(i),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    final group = Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.semanticLabel,
      child: stack,
    );
    if (isScrolling) return group;
    return GestureDetector(
      behavior: HitTestBehavior.deferToChild,
      onHorizontalDragStart: (d) => setState(
        () => _dragIndex = _indexAt(d.localPosition.dx, segW, total),
      ),
      onHorizontalDragUpdate: (d) {
        final i = _indexAt(d.localPosition.dx, segW, total);
        if (i != _dragIndex) setState(() => _dragIndex = i);
      },
      onHorizontalDragEnd: (_) => _endDrag(),
      onHorizontalDragCancel: _endDrag,
      child: group,
    );
  }

  void _endDrag() {
    final i = _dragIndex;
    if (i == null) return;
    setState(() => _dragIndex = null);
    _commit(i);
  }
}

class _SegmentButton<T> extends StatelessWidget {
  const _SegmentButton({
    super.key,
    required this.segment,
    required this.isSelected,
    required this.isIconOnly,
    required this.duration,
    required this.selectedStyle,
    required this.idleStyle,
    required this.badgeWidth,
    required this.onTap,
  });

  final AppSegment<T> segment;
  final bool isSelected;
  final bool isIconOnly;
  final Duration duration;
  final TextStyle selectedStyle;
  final TextStyle idleStyle;
  final double badgeWidth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = isSelected ? AppColors.primaryStrong : AppInbox.tabMuted;
    final icon = segment.icon;
    final spoken = segment.count > 0
        ? '${segment.label}, ${segment.count}'
        : segment.label;
    Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null)
          TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: ink),
            duration: duration,
            builder: (context, color, _) =>
                Icon(icon, size: AppSpacing.segmentedIcon, color: color),
          ),
        if (!isIconOnly) ...[
          if (icon != null) const SizedBox(width: AppSpacing.xxs),
          Flexible(
            child: AnimatedDefaultTextStyle(
              duration: duration,
              style: isSelected ? selectedStyle : idleStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              child: Text(segment.label),
            ),
          ),
        ],
        if (segment.count > 0) ...[
          const SizedBox(width: AppSpacing.xxs),
          Container(
            constraints: BoxConstraints(minWidth: badgeWidth),
            height: AppSpacing.segmentedBadge,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isSelected ? AppColors.primaryTint : AppColors.white,
              borderRadius: AppRadius.pillAll,
            ),
            child: Text(
              segment.count > 99 ? '99+' : '${segment.count}',
              style: AppText.caption.copyWith(
                color: ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ],
    );
    content = Center(child: content);
    if (isIconOnly) {
      content = Tooltip(message: segment.label, child: content);
    }
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      checked: isSelected,
      selected: isSelected,
      label: spoken,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: content,
      ),
    );
  }
}
