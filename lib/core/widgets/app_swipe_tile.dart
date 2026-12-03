import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import 'package:connectum/core/theme/theme.dart';
import 'app_popup_menu.dart';

/// One action behind an [AppSwipeTile]. A destructive one is drawn red and
/// goes last; its confirmation belongs to [onTap].
class AppSwipeAction {
  const AppSwipeAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isDestructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isDestructive;

  /// The panel's soft tint, its deeper pressed tint and the ink on both.
  AppTone get tone => isDestructive ? AppTones.red : AppTones.slate;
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

  /// Shows the actions of the tile [id] at once, without a gesture.
  void open(Object id) => _tiles[id]?._openNow();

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

/// A list row that slides towards the start of the line (left, mirrored in
/// right-to-left) over its [actions]. It only snaps open or closed: a long
/// swipe never runs an action. A drag the other way, or a row without actions,
/// does not move.
class AppSwipeTile extends StatefulWidget {
  const AppSwipeTile({
    super.key,
    required this.id,
    required this.controller,
    required this.child,
    this.actions = const [],
    this.inset = 0,
    this.anchorKey,
  });

  /// More actions than this put the rest under [moreLabel].
  static const maxButtons = 3;
  static const moreLabel = 'More';

  final Object id;
  final AppSwipeController controller;
  final Widget child;

  /// From the row outwards; the destructive ones are moved to the end.
  final List<AppSwipeAction> actions;

  /// The side padding of the row. The tile itself spans the list, so the
  /// actions sit at its edge; the divider stays inside the padding.
  final double inset;

  /// Put on a box the size of the padded row that never slides.
  final Key? anchorKey;

  /// The width of the open panel: its buttons and the hairlines between them.
  static double panelWidth(int actionCount) {
    final buttons = math.min(actionCount, maxButtons);
    if (buttons == 0) return 0;
    return buttons * AppSpacing.swipeAction +
        (buttons - 1) * AppSpacing.divider;
  }

  @override
  State<AppSwipeTile> createState() => _AppSwipeTileState();
}

class _AppSwipeTileState extends State<AppSwipeTile>
    with SingleTickerProviderStateMixin {
  /// How much of the actions shows, whatever the text direction.
  late final AnimationController _offset = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );

  double _target = 0;
  double _raw = 0;
  bool _isDragging = false;
  Timer? _nudgeHold;

  bool get _isRtl => Directionality.of(context) == TextDirection.rtl;
  bool get _isReduced => MediaQuery.disableAnimationsOf(context);
  double get _width => AppSwipeTile.panelWidth(widget.actions.length);

  /// Where the row is drawn. A spring that settles never crosses its rest.
  double get _shown => math.max(0, _offset.value);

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
      if (_width == _target) return;
      _target = _width;
      _offset.value = _target;
      if (_target == 0) widget.controller._release(this);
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
    _isDragging = false;
  }

  @override
  void dispose() {
    _nudgeHold?.cancel();
    _detach(widget);
    _offset.dispose();
    super.dispose();
  }

  /// A drag may start when it pulls the actions out, or when they already
  /// show.
  bool _isWanted(double dx) => _shown > 0 || (_isRtl ? dx > 0 : dx < 0);

  void _dragStart(DragStartDetails _) {
    _nudgeHold?.cancel();
    _offset.stop();
    _raw = _shown;
    _isDragging = true;
    _offset.value = _raw;
    if (_raw > 0) widget.controller._claim(this);
  }

  void _dragUpdate(DragUpdateDetails d) {
    if (!_isDragging) return;
    final delta = d.primaryDelta ?? 0;
    _raw += _isRtl ? delta : -delta;
    const reach = AppDistances.swipeOverdrag / AppDistances.swipeResistance;
    _raw = _raw.clamp(0.0, _width + reach);
    if (_raw > 0) widget.controller._claim(this);
    _offset.value = _resisted(_raw);
  }

  double _resisted(double raw) {
    final over = raw - _width;
    if (over <= 0) return raw;
    return _width + over * AppDistances.swipeResistance;
  }

  void _dragEnd(DragEndDetails d) {
    if (!_isDragging) return;
    final v = d.primaryVelocity ?? 0;
    final velocity = _isRtl ? v : -v;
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
    if (velocity > AppDistances.swipeFling) return _width;
    if (velocity < -AppDistances.swipeFling) return 0;
    return offset >= _width / 2 ? _width : 0;
  }

  void _settle(double target, double velocity) {
    final isOpening = target != 0 && target != _target;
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

  void _openNow() {
    if (!mounted || _width == 0) return;
    widget.controller._claim(this);
    _nudgeHold?.cancel();
    _offset.stop();
    _isDragging = false;
    _target = _width;
    _offset.value = _width;
  }

  void _nudge() {
    if (!mounted || _isReduced || _isDragging || _offset.value != 0) return;
    if (_width == 0) return;
    widget.controller._claim(this);
    _spring(AppSpacing.swipeAction, 0)?.then((_) {
      _nudgeHold = Timer(AppDurations.swipeNudgeHold, _close);
    });
  }

  void _run(AppSwipeAction action) {
    _close();
    action.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final actions = [
      ...widget.actions.where((a) => !a.isDestructive),
      ...widget.actions.where((a) => a.isDestructive),
    ];
    Widget row = widget.inset == 0
        ? widget.child
        : Padding(
            padding: EdgeInsets.symmetric(horizontal: widget.inset),
            child: widget.child,
          );
    if (actions.isNotEmpty) {
      row = MergeSemantics(
        child: Semantics(
          customSemanticsActions: {
            for (final a in actions)
              CustomSemanticsAction(label: a.label): () => _run(a),
          },
          child: row,
        ),
      );
    }
    final front = RepaintBoundary(child: row);
    final panel = _Actions(actions: actions, run: _run);
    final body = ClipRect(
      child: AnimatedBuilder(
        animation: _offset,
        child: front,
        builder: (context, child) {
          final shown = _shown;
          final isOut = shown != 0;
          return Stack(
            children: [
              if (isOut)
                PositionedDirectional(
                  top: 0,
                  bottom: 0,
                  end: 0,
                  width: math.max(_width, shown),
                  child: panel,
                ),
              Transform.translate(
                offset: Offset(_isRtl ? shown : -shown, 0),
                child: Stack(
                  children: [
                    ColoredBox(
                      color: isOut ? AppColors.surface : Colors.transparent,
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
              // The line stays where it is and stops at the panel.
              PositionedDirectional(
                start: widget.inset,
                end: math.max(widget.inset, shown),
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
    if (actions.isEmpty) return body;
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
                ..isWanted = _isWanted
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

/// Leaves a drag that starts on a screen edge to the system's back gesture,
/// and never claims one in the direction the row does not move.
class _SwipeRecognizer extends HorizontalDragGestureRecognizer {
  _SwipeRecognizer({super.debugOwner});

  bool Function(Offset position)? isAllowedAt;
  bool Function(double dx)? isWanted;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      (isAllowedAt?.call(event.position) ?? true) &&
      super.isPointerAllowed(event);

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      (isWanted?.call(globalDistanceMoved) ?? true) &&
      super.hasSufficientGlobalDistanceToAccept(
        pointerDeviceKind,
        deviceTouchSlop,
      );
}

/// The flat panel behind a row: square, edge to edge, hairlines between.
class _Actions extends StatelessWidget {
  const _Actions({required this.actions, required this.run});

  final List<AppSwipeAction> actions;
  final void Function(AppSwipeAction action) run;

  @override
  Widget build(BuildContext context) {
    final hasMore = actions.length > AppSwipeTile.maxButtons;
    final shown = hasMore
        ? actions.sublist(0, AppSwipeTile.maxButtons - 1)
        : actions;
    final rest = actions.sublist(shown.length);
    final buttons = [
      for (final a in shown)
        _Button(
          icon: a.icon,
          label: a.label,
          tone: a.tone,
          onTap: (_) => run(a),
        ),
      if (hasMore)
        _Button(
          icon: Icons.more_horiz,
          label: AppSwipeTile.moreLabel,
          tone: AppTones.slate,
          onTap: (anchor) => AppPopupMenuCard.showBeside(anchor, [
            for (final a in rest)
              AppMenuItem(
                icon: a.icon,
                label: a.label,
                isDanger: a.isDestructive,
                onTap: () => run(a),
              ),
          ], isLeft: Directionality.of(anchor) == TextDirection.rtl),
        ),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, button) in buttons.indexed) ...[
          if (i > 0)
            const SizedBox(
              width: AppSpacing.divider,
              child: ColoredBox(color: AppColors.slateLight),
            ),
          Expanded(child: button),
        ],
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
    return Builder(
      builder: (anchor) => Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          onTap: () => onTap(anchor),
          child: Material(
            color: tone.tint,
            child: InkWell(
              onTap: () => onTap(anchor),
              highlightColor: tone.tintStrong,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      size: AppSpacing.swipeActionIcon,
                      color: tone.strong,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.readableStrong.copyWith(
                        color: tone.strong,
                        height: AppText.heightControl,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
