import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import 'package:connectum/core/theme/theme.dart';
import 'crop_painting.dart';
import 'crop_style.dart';
import 'gesture_crop_controller.dart';

/// The crop stage: the picture under a dimmed outline (circle or rectangle),
/// moved with one finger, pinched and twisted with two, zoomed by a double
/// tap. One scale recogniser does all the moving, so nothing else competes
/// for the same touches; keep scrollables and drag detectors out of the
/// stage's ancestors on the screen that shows it.
class GestureCropView extends StatefulWidget {
  const GestureCropView({
    super.key,
    required this.controller,
    required this.image,
    this.semanticLabel = _defaultLabel,
    this.scrimColor,
    this.lineColor,
  });

  static const _defaultLabel =
      'Photo crop area. Drag to move, pinch to zoom, twist to rotate. '
      'The buttons below turn and reset the photo.';

  final GestureCropController controller;

  /// The on-screen copy of the picture (any size, the same picture as
  /// [GestureCropController.imageSize]).
  final ui.Image image;
  final String semanticLabel;

  /// The veil over the picture outside the outline, and the colour of the
  /// outline and grid lines. Null: the dark veil and white lines of the
  /// avatar cropper.
  final Color? scrimColor;
  final Color? lineColor;

  @override
  State<GestureCropView> createState() => _GestureCropViewState();
}

class _GestureCropViewState extends State<GestureCropView>
    with TickerProviderStateMixin {
  static final _zoomIn = CustomSemanticsAction(label: 'Zoom in');
  static final _zoomOut = CustomSemanticsAction(label: 'Zoom out');
  static final _moveLeft = CustomSemanticsAction(label: 'Move photo left');
  static final _moveRight = CustomSemanticsAction(label: 'Move photo right');
  static final _moveUp = CustomSemanticsAction(label: 'Move photo up');
  static final _moveDown = CustomSemanticsAction(label: 'Move photo down');

  late final AnimationController _grid = AnimationController(
    vsync: this,
    duration: CropStyle.gridFade,
  );
  bool _wasMoving = false;

  int _pointers = 0;
  Offset? _downAt;
  Duration? _downTime;
  bool _isTap = false;
  Offset? _lastTapAt;
  Duration? _lastTapTime;

  GestureCropController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.attach(this);
    _c.addListener(_onChange);
  }

  @override
  void didUpdateWidget(GestureCropView old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller
        ..removeListener(_onChange)
        ..detach();
      _c.attach(this);
      _c.addListener(_onChange);
    }
  }

  @override
  void dispose() {
    _c.removeListener(_onChange);
    _c.detach();
    _grid.dispose();
    super.dispose();
  }

  void _onChange() {
    final isMoving = _c.isMoving;
    if (isMoving == _wasMoving) return;
    _wasMoving = isMoving;
    if (isMoving) {
      _grid.animateTo(1, duration: AppDurations.fast);
    } else {
      _grid.animateTo(0, duration: CropStyle.gridFade);
    }
  }

  Offset _centred(Offset local, Size stage) =>
      local - Offset(stage.width / 2, stage.height / 2) - _c.frameCenter;

  // A tap is a short press that did not move; two close taps zoom. Plain
  // pointer events, so the scale recogniser stays the only recogniser.
  void _down(PointerDownEvent e) {
    _pointers++;
    if (_pointers == 1) {
      _downAt = e.localPosition;
      _downTime = e.timeStamp;
      _isTap = true;
    } else {
      _isTap = false;
    }
  }

  void _move(PointerMoveEvent e) {
    final at = _downAt;
    if (at != null && (e.localPosition - at).distance > CropStyle.tapSlop) {
      _isTap = false;
    }
  }

  void _up(PointerUpEvent e, Size stage) {
    _pointers = (_pointers - 1).clamp(0, 10);
    if (_pointers != 0) return;
    final downTime = _downTime;
    final isTap =
        _isTap &&
        downTime != null &&
        e.timeStamp - downTime <= CropStyle.tapMaxTime;
    _isTap = false;
    if (!isTap) {
      _lastTapAt = null;
      return;
    }
    final lastAt = _lastTapAt;
    final lastTime = _lastTapTime;
    if (lastAt != null &&
        lastTime != null &&
        e.timeStamp - lastTime <= CropStyle.doubleTapGap &&
        (e.localPosition - lastAt).distance <= CropStyle.doubleTapDistance) {
      _lastTapAt = null;
      _c.doubleTap(_centred(e.localPosition, stage));
    } else {
      _lastTapAt = e.localPosition;
      _lastTapTime = e.timeStamp;
    }
  }

  void _cancel(PointerCancelEvent e) {
    _pointers = (_pointers - 1).clamp(0, 10);
    _isTap = false;
    _lastTapAt = null;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final stage = constraints.biggest;
      _c.configure(stage);
      return Semantics(
        label: widget.semanticLabel,
        container: true,
        onIncrease: () => _c.zoomBy(CropStyle.zoomStep),
        onDecrease: () => _c.zoomBy(1 / CropStyle.zoomStep),
        customSemanticsActions: {
          _zoomIn: () => _c.zoomBy(CropStyle.zoomStep),
          _zoomOut: () => _c.zoomBy(1 / CropStyle.zoomStep),
          _moveLeft: () => _c.nudge(const Offset(-1, 0)),
          _moveRight: () => _c.nudge(const Offset(1, 0)),
          _moveUp: () => _c.nudge(const Offset(0, -1)),
          _moveDown: () => _c.nudge(const Offset(0, 1)),
        },
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: (e) => _up(e, stage),
          onPointerCancel: _cancel,
          child: RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: {
              ScaleGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<ScaleGestureRecognizer>(
                    ScaleGestureRecognizer.new,
                    (r) => r
                      ..dragStartBehavior = DragStartBehavior.down
                      ..onStart = ((d) =>
                          _c.onScaleStart(_centred(d.localFocalPoint, stage)))
                      ..onUpdate = ((d) => _c.onScaleUpdate(
                        _centred(d.localFocalPoint, stage),
                        d.scale,
                        d.rotation,
                        d.pointerCount,
                      ))
                      ..onEnd = ((d) => _c.onScaleEnd(
                        d.velocity.pixelsPerSecond,
                        d.pointerCount,
                      )),
                  ),
            },
            child: ExcludeSemantics(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: _StagePainter(
                        _c,
                        widget.image,
                        _grid,
                        widget.scrimColor ??
                            AppColors.ink.withValues(
                              alpha: CropStyle.scrimAlpha,
                            ),
                        widget.lineColor ?? AppColors.white,
                      ),
                    ),
                  ),
                  Positioned(
                    top: AppSpacing.sm,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      child: Center(child: _AngleBadge(controller: _c)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _AngleBadge extends StatelessWidget {
  const _AngleBadge({required this.controller});

  final GestureCropController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => AnimatedOpacity(
      opacity: controller.isTwisting ? 1 : 0,
      duration: AppDurations.fast,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.ink.withValues(alpha: CropStyle.scrimAlpha),
          borderRadius: AppRadius.pillAll,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xxs,
          ),
          child: Text(
            '${controller.degrees.round()}°',
            style: AppText.readableStrong.copyWith(color: AppColors.white),
          ),
        ),
      ),
    ),
  );
}

class _StagePainter extends CustomPainter {
  _StagePainter(
    this.controller,
    this.image,
    this.grid,
    this.scrimColor,
    this.lineColor,
  ) : super(repaint: Listenable.merge([controller, grid]));

  final GestureCropController controller;
  final ui.Image image;
  final Animation<double> grid;
  final Color scrimColor;
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final g = controller.geometry;
    if (g == null) return;
    final frame = Offset.zero & size;
    final centre = frame.center + controller.frameCenter;
    final shapeRect = g.shapeRect.shift(centre);

    canvas.save();
    canvas.clipRect(frame);
    canvas.translate(centre.dx, centre.dy);
    CropPainting.paintImage(canvas, image, controller.transform, g.imageSize);
    canvas.restore();

    final window = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(frame);
    final outline = Path();
    if (g.shape.isCircle) {
      window.addOval(shapeRect);
      outline.addOval(shapeRect);
    } else {
      window.addRect(shapeRect);
      outline.addRect(shapeRect);
    }
    canvas.drawPath(window, Paint()..color = scrimColor);

    final gridOpacity = (grid.value / CropStyle.gridHold).clamp(0.0, 1.0);
    if (gridOpacity > 0) {
      final line = Paint()
        ..strokeWidth = CropStyle.gridWidth
        ..color = lineColor.withValues(
          alpha: CropStyle.gridAlpha * gridOpacity,
        );
      canvas.save();
      canvas.clipPath(outline);
      for (var i = 1; i < 3; i++) {
        final x = shapeRect.left + shapeRect.width * i / 3;
        final y = shapeRect.top + shapeRect.height * i / 3;
        canvas.drawLine(
          Offset(x, shapeRect.top),
          Offset(x, shapeRect.bottom),
          line,
        );
        canvas.drawLine(
          Offset(shapeRect.left, y),
          Offset(shapeRect.right, y),
          line,
        );
      }
      canvas.restore();
    }

    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = CropStyle.borderWidth
      ..color = lineColor.withValues(alpha: CropStyle.borderAlpha);
    final inner = shapeRect.deflate(CropStyle.borderWidth / 2);
    if (g.shape.isCircle) {
      canvas.drawOval(inner, border);
    } else {
      canvas.drawRect(inner, border);
    }
  }

  @override
  bool shouldRepaint(_StagePainter old) =>
      old.controller != controller ||
      old.image != image ||
      old.grid != grid ||
      old.scrimColor != scrimColor ||
      old.lineColor != lineColor;
}
