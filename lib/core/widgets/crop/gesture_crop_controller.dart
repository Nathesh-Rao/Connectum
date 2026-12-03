import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'package:connectum/core/log/log.dart';
import 'crop_geometry.dart';
import 'crop_style.dart';

/// The state and the gestures of one crop: drag, pinch, twist, double tap,
/// fling and settle, the quarter-turn and reset buttons. The maths is in
/// [CropGeometry]; this holds the current [CropTransform] and feeds it.
///
/// Coordinates it takes are relative to the stage centre.
class GestureCropController extends ChangeNotifier {
  GestureCropController({
    required this.imageSize,
    this.shape = const CropShape.circle(),
    this.sourceRatio = 1,
    this.maxZoom = CropGeometry.defaultMaxZoom,
    this.isFreeFrame = false,
    VoidCallback? onSnapTick,
  }) : _onSnapTick = onSnapTick ?? _haptic;

  /// The size the on-screen copy of the picture counts in.
  final Size imageSize;
  final CropShape shape;
  final double sourceRatio;
  final double maxZoom;

  /// True when the owner sizes and places the outline itself ([setFrame], for
  /// a resizable crop frame) instead of the stage fixing it. The transform is
  /// then relative to the outline's centre, which is [frameCenter] away from
  /// the stage centre.
  final bool isFreeFrame;
  final VoidCallback _onSnapTick;

  CropGeometry? _geometry;
  CropTransform _transform = const CropTransform();
  AnimationController? _anim;
  CropTransform Function(double value)? _frame;

  CropTransform _start = const CropTransform();
  Offset _startFocal = Offset.zero;
  int? _snappedTo;
  int? _quarterTarget;
  bool _isFling = false;
  double _twist = 0;
  double _lastRotation = 0;

  bool _isInteracting = false;
  bool _isAnimating = false;
  bool _isTwisting = false;
  bool _hasInteracted = false;
  bool _isFrameMoving = false;
  Offset _frameCenter = Offset.zero;

  static void _haptic() =>
      fireAndLog('gesture_crop', () => HapticFeedback.selectionClick());

  /// Null until [configure] has been given the stage size.
  CropGeometry? get geometry => _geometry;
  CropTransform get transform => _transform;
  bool get isConfigured => _geometry != null;

  /// A finger is on the picture or it is still gliding: the grid shows.
  bool get isMoving => _isInteracting || _isAnimating || _isFrameMoving;

  /// Where the outline's centre is, relative to the stage centre (zero unless
  /// [isFreeFrame]).
  Offset get frameCenter => _frameCenter;

  /// Two fingers are down: the angle badge shows.
  bool get isTwisting => _isTwisting;

  /// The person has touched the picture or used a control at least once.
  bool get hasInteracted => _hasInteracted;

  /// The turn of the picture, in degrees from -180 to 180.
  double get degrees => wrapAngle(_transform.rotation) * 180 / math.pi;

  double get zoom {
    final g = _geometry;
    if (g == null) return 1;
    return _transform.scale / g.minScale(_transform.rotation);
  }

  bool get canReset {
    final g = _geometry;
    if (g == null) return false;
    final fit = g.fitAt(0);
    return wrapAngle(_transform.rotation).abs() > 1e-4 ||
        (_transform.scale - fit.scale).abs() > 1e-3 ||
        _transform.translation.distance > 0.5;
  }

  /// Gives the controller the stage's size. Safe to call while building: it
  /// does not notify, and the painter reads the transform when it paints.
  void configure(Size stage) {
    if (stage.isEmpty || isFreeFrame) return;
    final next = CropGeometry(
      imageSize: imageSize,
      shape: shape,
      shapeSize: shape.sizeIn(stage, CropStyle.stageInset),
      sourceRatio: sourceRatio,
      maxZoom: maxZoom,
    );
    final old = _geometry;
    if (old != null && old.shapeSize == next.shapeSize) return;
    _geometry = next;
    _transform = old == null ? next.fit : old.carryTo(next, _transform);
  }

  /// Free frame only: puts the outline at [size] with its centre [center]
  /// away from the stage centre, and the picture at [transform] (relative to
  /// the outline's centre). Stops any glide. [isMoving] keeps the grid
  /// showing while the owner drags or animates the outline.
  void setFrame(
    Size size,
    Offset center,
    CropTransform transform, {
    bool isMoving = false,
  }) {
    if (!isFreeFrame || size.isEmpty) return;
    _stop();
    _geometry = CropGeometry(
      imageSize: imageSize,
      shape: shape,
      shapeSize: size,
      sourceRatio: sourceRatio,
      maxZoom: maxZoom,
    );
    _frameCenter = center;
    _transform = transform;
    _isFrameMoving = isMoving;
    notifyListeners();
  }

  /// Lets the controller animate. The view gives its ticker provider.
  void attach(TickerProvider vsync) {
    _anim?.dispose();
    _anim = AnimationController.unbounded(vsync: vsync)
      ..addListener(_tick)
      ..addStatusListener(_status);
  }

  void detach() {
    _anim?.dispose();
    _anim = null;
    _frame = null;
  }

  @override
  void dispose() {
    detach();
    super.dispose();
  }

  // Gestures ---------------------------------------------------------------

  void onScaleStart(Offset focal) {
    if (_geometry == null) return;
    _stop();
    _start = _transform.copyWith(rotation: wrapAngle(_transform.rotation));
    _transform = _start;
    _startFocal = focal;
    _twist = 0;
    _lastRotation = 0;
    const quarter = math.pi / 2;
    final nearest = (_start.rotation / quarter).round();
    _snappedTo = (_start.rotation - nearest * quarter).abs() < 1e-6
        ? nearest
        : null;
    _isInteracting = true;
    _hasInteracted = true;
    notifyListeners();
  }

  void onScaleUpdate(
    Offset focal,
    double scale,
    double rotation,
    int pointers,
  ) {
    final g = _geometry;
    if (g == null || !_isInteracting) return;
    // The recogniser's angle jumps by a full turn when the fingers cross
    // the half-circle line; follow its small steps instead.
    _twist += wrapAngle(rotation - _lastRotation);
    _lastRotation = rotation;
    final raw = _start.rotation + _twist;
    final turn = _snap(raw) - _start.rotation;
    final matrix = _start.about(
      from: _startFocal,
      to: focal,
      ratio: scale <= 0 ? 1 : scale,
      turn: turn,
    );
    _transform = g.rubberBand(matrix);
    _isTwisting = pointers >= 2;
    notifyListeners();
  }

  /// [velocity] is the finger's speed in pixels per second and [pointers]
  /// the fingers still down (a lifted second finger leaves one).
  void onScaleEnd(Offset velocity, int pointers) {
    final g = _geometry;
    _isInteracting = false;
    _isTwisting = false;
    if (g == null) return;
    final target = g.clamp(_transform);
    final isHeld = target != _transform;
    if (pointers == 0 &&
        !isHeld &&
        velocity.distance > CropStyle.minFlingSpeed) {
      _fling(g, velocity);
    } else if (isHeld) {
      final from = _transform;
      _run(
        CropStyle.settle,
        CropStyle.curve,
        (t) => CropTransform.lerp(from, target, t),
      );
    } else {
      notifyListeners();
    }
  }

  /// The turn after the quarter-turn snap: a quarter turn when [raw] is
  /// within the snap range of one. Leaving the range follows the fingers
  /// again and does not pull back.
  double _snap(double raw) {
    const quarter = math.pi / 2;
    final nearest = (raw / quarter).round();
    final isNear =
        (raw - nearest * quarter).abs() <=
        CropStyle.snapDegrees * math.pi / 180;
    if (!isNear) {
      _snappedTo = null;
      return raw;
    }
    if (_snappedTo != nearest) {
      _snappedTo = nearest;
      _onSnapTick();
    }
    return nearest * quarter;
  }

  void _fling(CropGeometry g, Offset velocity) {
    final start = _transform;
    final dir = velocity / velocity.distance;
    final sim = FrictionSimulation(CropStyle.flingDrag, 0, velocity.distance);
    CropTransform at(double v) =>
        g.clamp(start.copyWith(translation: start.translation + dir * v));
    final a = _anim;
    if (a == null) {
      _set(at(sim.finalX));
      return;
    }
    _stop();
    _frame = at;
    _isFling = true;
    _isAnimating = true;
    a.value = 0;
    a.animateWith(sim);
    notifyListeners();
  }

  // Buttons and double tap ---------------------------------------------------

  /// A quarter turn: [direction] -1 left (anticlockwise), 1 right, about the
  /// stage centre.
  void rotateQuarter(int direction) {
    final g = _geometry;
    if (g == null) return;
    _markUsed();
    final from = _transform.copyWith(rotation: wrapAngle(_transform.rotation));
    const quarter = math.pi / 2;
    final base = _isAnimating && _quarterTarget != null
        ? _quarterTarget!
        : (from.rotation / quarter).round();
    final to = (base + direction) * quarter;
    final turn = to - from.rotation;
    _run(
      CropStyle.quarterTurn,
      CropStyle.curve,
      (t) => g.clamp(
        CropTransform(
          translation: rotateOffset(from.translation, turn * t),
          scale: from.scale,
          rotation: from.rotation + turn * t,
        ),
      ),
      from: from,
    );
    _quarterTarget = base + direction;
  }

  /// Back to the first view: not turned, fitted, centred.
  void reset() {
    final g = _geometry;
    if (g == null) return;
    final from = _transform.copyWith(rotation: wrapAngle(_transform.rotation));
    final to = g.fitAt(0);
    _run(
      CropStyle.quarterTurn,
      CropStyle.curve,
      (t) => g.clamp(CropTransform.lerp(from, to, t)),
      from: from,
    );
  }

  /// Zooms in around [focal] to [CropStyle.doubleTapZoom] times the fit, or
  /// back to the fit when already zoomed in.
  void doubleTap(Offset focal) {
    final g = _geometry;
    if (g == null) return;
    _markUsed();
    final from = _transform;
    final fit = g.minScale(from.rotation);
    final CropTransform to;
    if (from.scale > fit * CropStyle.zoomedThreshold) {
      to = g.clamp(CropTransform(scale: fit, rotation: from.rotation));
    } else {
      to = g.clamp(
        from.aroundFocal(focal, fit * CropStyle.doubleTapZoom / from.scale),
      );
    }
    _run(
      CropStyle.jump,
      CropStyle.curve,
      (t) => CropTransform.lerp(from, to, t),
    );
  }

  /// A zoom step about the stage centre (the accessibility actions).
  void zoomBy(double factor) {
    final g = _geometry;
    if (g == null) return;
    _markUsed();
    final from = _transform;
    final to = g.clamp(from.aroundFocal(Offset.zero, factor));
    _run(
      CropStyle.settle,
      CropStyle.curve,
      (t) => CropTransform.lerp(from, to, t),
    );
  }

  /// A move step: the picture moves by [direction] (in shape-size units).
  void nudge(Offset direction) {
    final g = _geometry;
    if (g == null) return;
    _markUsed();
    final from = _transform;
    final step = Offset(
      direction.dx * g.shapeSize.width * CropStyle.moveStep,
      direction.dy * g.shapeSize.height * CropStyle.moveStep,
    );
    final to = g.clamp(from.copyWith(translation: from.translation + step));
    _run(
      CropStyle.settle,
      CropStyle.curve,
      (t) => CropTransform.lerp(from, to, t),
    );
  }

  void _markUsed() {
    if (_hasInteracted) return;
    _hasInteracted = true;
    notifyListeners();
  }

  // Animation ----------------------------------------------------------------

  void _run(
    Duration duration,
    Curve curve,
    CropTransform Function(double t) frame, {
    CropTransform? from,
  }) {
    _stop();
    _quarterTarget = null;
    if (from != null) _transform = from;
    final a = _anim;
    if (a == null) {
      _set(frame(1));
      return;
    }
    _frame = frame;
    _isAnimating = true;
    a.value = 0;
    a.animateTo(1, duration: duration, curve: curve);
    notifyListeners();
  }

  void _stop() {
    _anim?.stop();
    _frame = null;
    _isFling = false;
    _isAnimating = false;
  }

  void _tick() {
    final f = _frame;
    final a = _anim;
    if (f == null || a == null) return;
    final next = f(a.value);
    // A fling that has run into a limit has nothing left to do.
    final isStuck = _isFling && a.value > 0 && next == _transform;
    _transform = next;
    if (isStuck) {
      a.stop();
      _finish();
      return;
    }
    notifyListeners();
  }

  void _status(AnimationStatus status) {
    if (status != AnimationStatus.completed &&
        status != AnimationStatus.dismissed) {
      return;
    }
    if (_isAnimating) _finish();
  }

  void _finish() {
    _isAnimating = false;
    _isFling = false;
    _frame = null;
    _quarterTarget = null;
    notifyListeners();
  }

  void _set(CropTransform t) {
    _transform = t;
    notifyListeners();
  }
}
