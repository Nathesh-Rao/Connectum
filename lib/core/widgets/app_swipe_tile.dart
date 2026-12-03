import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import 'package:connectum/core/theme/theme.dart';
import 'app_popup_menu.dart';

/// One action behind an [AppSwipeTile]. A destructive one is drawn red; its
/// confirmation belongs to [onTap].
class AppSwipeAction {
  const AppSwipeAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tone = AppTones.slate,
    this.isDestructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final AppTone tone;
  final bool isDestructive;

  AppTone get shownTone => isDestructive ? AppTones.red : tone;
}

/// The list's owner of its swipe tiles: at most one is out of place at a
/// time. Nothing here rebuilds the list; only the tile that moves does.
class AppSwipeController {
  final _tiles = <Object, _AppSwipeTileState>{};
  _AppSwipeTileState? _active;

  /// The id of the tile that is open (or opening), null when all are closed.
  Object? get openId {
    final tile = _active;
    return tile != null && tile._target != 0 ? tile.widget.id : null;
  }

  void closeAll() => _active?._close();

  /// Shows one side of the tile [id] at once, without a gesture.
  void open(Object id, {required bool isStart}) =>
      _tiles[id]?._openNow(isStart);

  /// Slides the tile [id] open a little and back, to show that it moves. It
  /// runs no action; with reduced motion nothing moves.
  void nudge(Object id) => _tiles[id]?._nudge();

  void _claim(_AppSwipeTileState tile) {
    if (_active != tile) _active?._close();
    _active = tile;
  }

  void _release(_AppSwipeTileState tile) {
    if (_active == tile) _active = null;
  }
}

/// A list row that slides sideways over its actions. Swiping towards the end
/// of the line shows [startActions], towards the start [endActions] (mirrored
/// in right-to-left). It only snaps open or closed: a long swipe never runs an
/// action. A side without actions does not move.
class AppSwipeTile extends StatefulWidget {
  const AppSwipeTile({
    super.key,
    required this.id,
    required this.controller,
    required this.child,
    this.startActions = const [],
    this.endActions = const [],
    this.inset = 0,
    this.anchorKey,
  });

  /// More actions than this on a side put the rest under [moreLabel].
  static const maxButtons = 3;
  static const moreLabel = 'More';

  final Object id;
  final AppSwipeController controller;
  final Widget child;
  final List<AppSwipeAction> startActions;
  final List<AppSwipeAction> endActions;

  /// The side padding of the row. The tile itself spans the list, so the
  /// actions sit at its edges; the divider stays inside the padding.
  final double inset;

  /// Put on a box the size of the padded row that never slides.
  final Key? anchorKey;

  static int buttonCount(List<AppSwipeAction> actions) =>
      math.min(actions.length, maxButtons);

  @override
  State<AppSwipeTile> createState() => _AppSwipeTileState();
}

class _AppSwipeTileState extends State<AppSwipeTile>
    with SingleTickerProviderStateMixin {
  /// Positive shows the start actions, negative the end ones, whatever the
  /// text direction.
  late final AnimationController _offset = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );

  double _target = 0;
  double _from = 0;
  double _raw = 0;
  bool _isDragging = false;
  Timer? _nudgeHold;

  bool get _isRtl => Directionality.of(context) == TextDirection.rtl;
  bool get _isReduced => MediaQuery.disableAnimationsOf(context);

  double _widthOf(List<AppSwipeAction> actions) =>
      AppSwipeTile.buttonCount(actions) * AppSpacing.swipeAction;

  double get _startWidth => _widthOf(widget.startActions);
  double get _endWidth => _widthOf(widget.endActions);

  /// Where the row is drawn. A spring that settles never crosses over to the
  /// other side's actions.
  double get _shown {
    final v = _offset.value;
    if (_isDragging) return v;
    if (_from > 0) return math.max(0, v);
    if (_from < 0) return math.min(0, v);
    return v;
  }

  @override
  void initState() {
    super.initState();
    widget.controller._tiles[widget.id] = this;
  }

  @override
  void didUpdateWidget(AppSwipeTile old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id || old.controller != widget.controller) {
      _detach(old);
      widget.controller._tiles[widget.id] = this;
      _reset();
    } else if (_target != 0) {
      final width = _target > 0 ? _startWidth : _endWidth;
      if (width == _target.abs()) return;
      _target = _target.sign * width;
      _from = _target;
      _offset.value = _target;
      if (width == 0) widget.controller._release(this);
    }
  }

  void _detach(AppSwipeTile tile) {
    if (tile.controller._tiles[tile.id] == this) {
      tile.controller._tiles.remove(tile.id);
    }
    tile.controller._release(this);
  }

  void _reset() {
    _nudgeHold?.cancel();
    _offset.stop();
    _offset.value = 0;
    _target = 0;
    _from = 0;
    _isDragging = false;
  }

  @override
  void dispose() {
    _nudgeHold?.cancel();
    _detach(widget);
    _offset.dispose();
    super.dispose();
  }

  void _dragStart(DragStartDetails _) {
    _nudgeHold?.cancel();
    _offset.stop();
    widget.controller._claim(this);
    _raw = _shown;
    _isDragging = true;
    _offset.value = _raw;
  }

  void _dragUpdate(DragUpdateDetails d) {
    if (!_isDragging) return;
    final delta = d.primaryDelta ?? 0;
    _raw += _isRtl ? -delta : delta;
    const reach = AppDistances.swipeOverdrag / AppDistances.swipeResistance;
    final max = _startWidth == 0 ? 0.0 : _startWidth + reach;
    final min = _endWidth == 0 ? 0.0 : -(_endWidth + reach);
    _raw = _raw.clamp(min, max);
    _offset.value = _resisted(_raw);
  }

  double _resisted(double raw) {
    final width = raw > 0 ? _startWidth : _endWidth;
    final over = raw.abs() - width;
    if (over <= 0) return raw;
    return raw.sign * (width + over * AppDistances.swipeResistance);
  }

  void _dragEnd(DragEndDetails d) {
    if (!_isDragging) return;
    final v = d.primaryVelocity ?? 0;
    final velocity = _isRtl ? -v : v;
    _settle(_snap(_offset.value, velocity), velocity);
  }

  void _dragCancel() {
    if (!_isDragging) return;
    _settle(_snap(_offset.value, 0), 0);
  }

  /// A flick decides by its direction; a slow release by whether more than
  /// half of the actions show.
  double _snap(double offset, double velocity) {
    if (offset == 0) return 0;
    final side = offset.sign;
    final width = side > 0 ? _startWidth : _endWidth;
    final towards = velocity * side;
    if (towards > AppDistances.swipeFling) return side * width;
    if (towards < -AppDistances.swipeFling) return 0;
    return offset.abs() >= width / 2 ? side * width : 0;
  }

  void _settle(double target, double velocity) {
    final isOpening = target != 0 && target != _target;
    _from = _offset.value;
    _isDragging = false;
    _target = target;
    if (isOpening) HapticFeedback.lightImpact();
    if (target == 0) widget.controller._release(this);
    _spring(target, velocity);
  }

  TickerFuture? _spring(double target, double velocity) {
    if (_isReduced) {
      _offset.stop();
      _offset.value = target;
      return null;
    }
    final run = _offset.animateWith(
      SpringSimulation(
        AppSpring.swipe,
        _offset.value,
        target,
        velocity,
        tolerance: const Tolerance(distance: 0.5, velocity: 10),
      ),
    );
    run.then((_) => _offset.value = target);
    return run;
  }

  void _close() {
    _nudgeHold?.cancel();
    if (!mounted) return;
    if (_target == 0 && _offset.value == 0 && !_isDragging) {
      widget.controller._release(this);
      return;
    }
    _settle(0, 0);
  }

  void _openNow(bool isStart) {
    final width = isStart ? _startWidth : -_endWidth;
    if (!mounted || width == 0) return;
    widget.controller._claim(this);
    _nudgeHold?.cancel();
    _offset.stop();
    _isDragging = false;
    _target = width;
    _from = width;
    _offset.value = width;
  }

  void _nudge() {
    if (!mounted || _isReduced || _isDragging || _offset.value != 0) return;
    final side = widget.endActions.isNotEmpty
        ? -1.0
        : widget.startActions.isNotEmpty
        ? 1.0
        : 0.0;
    if (side == 0) return;
    widget.controller._claim(this);
    _from = 0;
    _spring(side * AppSpacing.swipeAction, 0)?.then((_) {
      _nudgeHold = Timer(AppDurations.swipeNudgeHold, _close);
    });
  }

  void _run(AppSwipeAction action) {
    _close();
    action.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final all = [...widget.startActions, ...widget.endActions];
    Widget row = widget.inset == 0
        ? widget.child
        : Padding(
            padding: EdgeInsets.symmetric(horizontal: widget.inset),
            child: widget.child,
          );
    if (all.isNotEmpty) {
      row = MergeSemantics(
        child: Semantics(
          customSemanticsActions: {
            for (final a in all)
              CustomSemanticsAction(label: a.label): () => _run(a),
          },
          child: row,
        ),
      );
    }
    final front = RepaintBoundary(child: row);
    final start = _Actions(
      actions: widget.startActions,
      isStart: true,
      run: _run,
    );
    final end = _Actions(actions: widget.endActions, isStart: false, run: _run);
    final body = ClipRect(
      child: AnimatedBuilder(
        animation: _offset,
        child: front,
        builder: (context, child) {
          final shown = _shown;
          final isOut = shown != 0;
          return Stack(
            children: [
              Positioned.fill(
                bottom: AppSpacing.divider,
                child: !isOut
                    ? const SizedBox.shrink()
                    : Align(
                        alignment: shown > 0
                            ? AlignmentDirectional.centerStart
                            : AlignmentDirectional.centerEnd,
                        child: SizedBox(
                          width: math.max(
                            shown > 0 ? _startWidth : _endWidth,
                            shown.abs(),
                          ),
                          height: double.infinity,
                          child: shown > 0 ? start : end,
                        ),
                      ),
              ),
              Transform.translate(
                offset: Offset(_isRtl ? -shown : shown, 0),
                child: Stack(
                  children: [
                    ColoredBox(
                      color: isOut ? AppColors.white : Colors.transparent,
                      child: child,
                    ),
                    if (isOut)
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          excludeFromSemantics: true,
                          onTap: _close,
                          onLongPress: () {},
                        ),
                      ),
                  ],
                ),
              ),
              Positioned(
                left: widget.inset,
                right: widget.inset,
                bottom: 0,
                height: AppSpacing.divider,
                child: const IgnorePointer(
                  child: ColoredBox(color: AppColors.line),
                ),
              ),
              if (widget.anchorKey != null)
                Positioned.fill(
                  left: widget.inset,
                  right: widget.inset,
                  child: IgnorePointer(
                    child: SizedBox.expand(key: widget.anchorKey),
                  ),
                ),
            ],
          );
        },
      ),
    );
    if (all.isEmpty) return body;
    final edges = MediaQuery.systemGestureInsetsOf(context);
    final screen = MediaQuery.sizeOf(context).width;
    final settings = MediaQuery.maybeGestureSettingsOf(context);
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      gestures: {
        _SwipeRecognizer:
            GestureRecognizerFactoryWithHandlers<_SwipeRecognizer>(
              () => _SwipeRecognizer(debugOwner: this),
              (r) => r
                ..isAllowedAt = ((p) =>
                    p.dx >= edges.left && p.dx <= screen - edges.right)
                ..gestureSettings = settings
                ..onStart = _dragStart
                ..onUpdate = _dragUpdate
                ..onEnd = _dragEnd
                ..onCancel = _dragCancel,
            ),
      },
      child: body,
    );
  }
}

/// Leaves a drag that starts on a screen edge to the system's back gesture.
class _SwipeRecognizer extends HorizontalDragGestureRecognizer {
  _SwipeRecognizer({super.debugOwner});

  bool Function(Offset position)? isAllowedAt;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      (isAllowedAt?.call(event.position) ?? true) &&
      super.isPointerAllowed(event);
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.actions,
    required this.isStart,
    required this.run,
  });

  final List<AppSwipeAction> actions;
  final bool isStart;
  final void Function(AppSwipeAction action) run;

  @override
  Widget build(BuildContext context) {
    final hasMore = actions.length > AppSwipeTile.maxButtons;
    final shown = hasMore
        ? actions.sublist(0, AppSwipeTile.maxButtons - 1)
        : actions;
    final rest = actions.sublist(shown.length);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final a in shown)
          Expanded(
            child: _Button(
              icon: a.icon,
              label: a.label,
              tone: a.shownTone,
              onTap: (_) => run(a),
            ),
          ),
        if (hasMore)
          Expanded(
            child: _Button(
              icon: Icons.more_horiz,
              label: AppSwipeTile.moreLabel,
              tone: AppTones.slate,
              onTap: (anchor) => AppPopupMenuCard.showBeside(
                anchor,
                [
                  for (final a in rest)
                    AppMenuItem(
                      icon: a.icon,
                      label: a.label,
                      isDanger: a.isDestructive,
                      onTap: () => run(a),
                    ),
                ],
                isLeft:
                    isStart == (Directionality.of(anchor) == TextDirection.ltr),
              ),
            ),
          ),
      ],
    );
  }
}

class _Button extends StatelessWidget {
  const _Button({
    required this.icon,
    required this.label,
    required this.tone,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final AppTone tone;
  final void Function(BuildContext anchor) onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.swipeActionGap / 2,
      ),
      child: Builder(
        builder: (anchor) => Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: Semantics(
            button: true,
            label: label,
            excludeSemantics: true,
            onTap: () => onTap(anchor),
            child: Material(
              color: tone.solidOnWhite,
              borderRadius: AppRadius.controlAll,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onTap(anchor),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          icon,
                          size: AppSpacing.swipeActionIcon,
                          color: AppColors.white,
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          label,
                          maxLines: 1,
                          style: AppText.label.copyWith(color: AppColors.white),
                        ),
                      ],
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
