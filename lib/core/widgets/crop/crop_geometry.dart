import 'dart:math' as math;
import 'dart:ui';

/// The outline the picture must always cover.
enum CropShapeKind { circle, rect }

/// The crop outline, before it has a size: the view sizes it to the stage.
///
/// A circle covers its own round window only. [coversBounds] makes the
/// picture cover the whole square around it too, for a result that is saved
/// as a square and only shown round (the avatar).
class CropShape {
  const CropShape.circle({this.coversBounds = false})
    : kind = CropShapeKind.circle,
      aspect = 1;

  const CropShape.rect({this.aspect = 1})
    : kind = CropShapeKind.rect,
      coversBounds = true;

  final CropShapeKind kind;

  /// Width divided by height of the outline.
  final double aspect;
  final bool coversBounds;

  bool get isCircle => kind == CropShapeKind.circle;

  /// The largest outline of this kind that fits [stage] with [inset] around.
  Size sizeIn(Size stage, double inset) {
    final w = math.max(1.0, stage.width - inset * 2);
    final h = math.max(1.0, stage.height - inset * 2);
    final width = math.min(w, h * aspect);
    return Size(width, width / aspect);
  }
}

/// Where the picture is: the screen position of its centre relative to the
/// stage centre, the screen pixels per picture pixel, and the turn in
/// radians. Every gesture produces one of these.
class CropTransform {
  const CropTransform({
    this.translation = Offset.zero,
    this.scale = 1,
    this.rotation = 0,
  });

  final Offset translation;
  final double scale;
  final double rotation;

  CropTransform copyWith({
    Offset? translation,
    double? scale,
    double? rotation,
  }) => CropTransform(
    translation: translation ?? this.translation,
    scale: scale ?? this.scale,
    rotation: rotation ?? this.rotation,
  );

  /// The pinch/twist/drag matrix about [from] (the focal point when the
  /// gesture began) landing on [to] (where it is now): the point under
  /// [from] ends under [to], scaled by [ratio] and turned by [turn].
  CropTransform about({
    required Offset from,
    required Offset to,
    required double ratio,
    required double turn,
  }) => CropTransform(
    translation: to + rotateOffset((translation - from) * ratio, turn),
    scale: scale * ratio,
    rotation: rotation + turn,
  );

  /// Scales and turns by the given factors about the point [focal] (relative
  /// to the stage centre), the point staying put.
  CropTransform aroundFocal(Offset focal, double ratio) =>
      about(from: focal, to: focal, ratio: ratio, turn: 0);

  static CropTransform lerp(CropTransform a, CropTransform b, double t) =>
      CropTransform(
        translation: Offset.lerp(a.translation, b.translation, t)!,
        scale: a.scale * math.pow(b.scale / a.scale, t),
        rotation: a.rotation + (b.rotation - a.rotation) * t,
      );

  @override
  bool operator ==(Object other) =>
      other is CropTransform &&
      other.translation == translation &&
      other.scale == scale &&
      other.rotation == rotation;

  @override
  int get hashCode => Object.hash(translation, scale, rotation);

  @override
  String toString() => 'CropTransform($translation, x$scale, $rotation rad)';
}

Offset rotateOffset(Offset v, double radians) {
  final c = math.cos(radians), s = math.sin(radians);
  return Offset(v.dx * c - v.dy * s, v.dx * s + v.dy * c);
}

/// [radians] brought into (-pi, pi].
double wrapAngle(double radians) {
  var a = radians % (2 * math.pi);
  if (a > math.pi) a -= 2 * math.pi;
  if (a <= -math.pi) a += 2 * math.pi;
  return a;
}

/// The pure maths of a crop: how far the picture may go for a given outline
/// and picture, with no widgets and no state.
///
/// The picture ([imageSize], the on-screen copy) is centred under an outline
/// of [shapeSize] that sits at the stage centre. All offsets are relative to
/// the stage centre.
class CropGeometry {
  const CropGeometry({
    required this.imageSize,
    required this.shape,
    required this.shapeSize,
    this.sourceRatio = 1,
    this.maxZoom = defaultMaxZoom,
    this.maxSourceMagnification = defaultMaxMagnification,
  });

  /// The farthest one can zoom in, as a multiple of the fitting scale.
  static const defaultMaxZoom = 6.0;

  /// The most screen pixels one pixel of the original may fill, so a small
  /// picture cannot be blown up into mush.
  static const defaultMaxMagnification = 4.0;

  /// Past the limits the picture follows the finger at this resistance.
  static const rubberStiffness = 0.55;

  final Size imageSize;
  final CropShape shape;
  final Size shapeSize;

  /// Original pixels per pixel of [imageSize] (the on-screen copy is smaller
  /// than the original when the original is large).
  final double sourceRatio;
  final double maxZoom;
  final double maxSourceMagnification;

  Rect get shapeRect => Rect.fromCenter(
    center: Offset.zero,
    width: shapeSize.width,
    height: shapeSize.height,
  );

  /// Half the size of the area to cover, along the picture's own axes, when
  /// the picture is turned by [rotation].
  Offset coverExtent(double rotation) {
    final hw = shapeSize.width / 2, hh = shapeSize.height / 2;
    if (shape.isCircle && !shape.coversBounds) return Offset(hw, hw);
    final c = math.cos(rotation).abs(), s = math.sin(rotation).abs();
    return Offset(hw * c + hh * s, hw * s + hh * c);
  }

  /// The smallest scale at which the picture still covers the outline.
  double minScale(double rotation) {
    final e = coverExtent(rotation);
    return math.max(2 * e.dx / imageSize.width, 2 * e.dy / imageSize.height);
  }

  /// The largest scale: [maxZoom] times the fit, but not more than the
  /// picture's resolution allows (never below the fit).
  double maxScale(double rotation) {
    final fit = minScale(rotation);
    final byResolution = maxSourceMagnification * sourceRatio;
    return math.max(fit, math.min(fit * maxZoom, byResolution));
  }

  /// The picture centred at the smallest covering scale, not turned.
  CropTransform get fit =>
      CropTransform(scale: minScale(0), translation: Offset.zero);

  /// The same turn, fitted: smallest covering scale, centred.
  CropTransform fitAt(double rotation) =>
      CropTransform(scale: minScale(rotation), rotation: rotation);

  /// How far, in picture pixels, the stage centre may sit from the picture
  /// centre along each picture axis at [scale] and [rotation] (zero or more).
  Offset _reach(double scale, double rotation) {
    final e = coverExtent(rotation);
    return Offset(
      math.max(0, imageSize.width / 2 - e.dx / scale),
      math.max(0, imageSize.height / 2 - e.dy / scale),
    );
  }

  /// The stage centre in the picture's own pixels.
  Offset _centreInImage(CropTransform t) =>
      rotateOffset(-t.translation, -t.rotation) / t.scale;

  Offset _fromCentreInImage(Offset u, double scale, double rotation) =>
      -rotateOffset(u * scale, rotation);

  /// [t] pushed to the nearest transform that covers the outline, with the
  /// scale held between the minimum and maximum.
  CropTransform clamp(CropTransform t) {
    final s = t.scale.clamp(minScale(t.rotation), maxScale(t.rotation));
    final u = _centreInImage(t.copyWith(scale: s));
    final r = _reach(s, t.rotation);
    final c = Offset(u.dx.clamp(-r.dx, r.dx), u.dy.clamp(-r.dy, r.dy));
    return CropTransform(
      scale: s,
      rotation: t.rotation,
      translation: _fromCentreInImage(c, s, t.rotation),
    );
  }

  /// [t] as it is shown while a finger holds it past a limit: the overshoot
  /// is damped, so the picture gives way softly and never runs away.
  CropTransform rubberBand(CropTransform t) {
    final lo = minScale(t.rotation), hi = maxScale(t.rotation);
    var s = t.scale;
    if (s < lo) {
      s = lo * (1 - _damp(1 - s / lo, 1));
    } else if (s > hi) {
      s = hi * (1 + _damp(s / hi - 1, 1));
    }
    final u = _centreInImage(t.copyWith(scale: s));
    final r = _reach(s, t.rotation);
    final dim = math.max(1.0, shapeSize.shortestSide / s);
    final c = Offset(
      _rubberAxis(u.dx, r.dx, dim),
      _rubberAxis(u.dy, r.dy, dim),
    );
    return CropTransform(
      scale: s,
      rotation: t.rotation,
      translation: _fromCentreInImage(c, s, t.rotation),
    );
  }

  static double _rubberAxis(double v, double reach, double dim) {
    final over = v.abs() - reach;
    if (over <= 0) return v;
    return v.sign * (reach + _damp(over / dim, 1) * dim);
  }

  static double _damp(double over, double dim) =>
      dim * (1 - 1 / (over * rubberStiffness / dim + 1));

  /// True when the outline lies inside the picture (a small [tolerance] in
  /// screen pixels forgives rounding).
  bool covers(CropTransform t, {double tolerance = 0.01}) {
    final e = coverExtent(t.rotation);
    final u = _centreInImage(t);
    final w = imageSize.width / 2 * t.scale + tolerance;
    final h = imageSize.height / 2 * t.scale + tolerance;
    return u.dx.abs() * t.scale + e.dx <= w && u.dy.abs() * t.scale + e.dy <= h;
  }

  /// The same view for a stage of a different size: the picture keeps its
  /// place relative to the outline.
  CropTransform carryTo(CropGeometry next, CropTransform t) {
    final k = next.shapeSize.width / shapeSize.width;
    return next.clamp(
      CropTransform(
        translation: t.translation * k,
        scale: t.scale * k,
        rotation: t.rotation,
      ),
    );
  }

  /// The outline's four corners on the picture, in original pixels, from the
  /// picture's top left. For tests and for the debug read-out.
  List<Offset> sourceCorners(CropTransform t) {
    final hw = shapeSize.width / 2, hh = shapeSize.height / 2;
    final middle = Offset(imageSize.width / 2, imageSize.height / 2);
    return [
      for (final p in [
        Offset(-hw, -hh),
        Offset(hw, -hh),
        Offset(hw, hh),
        Offset(-hw, hh),
      ])
        (middle + rotateOffset(p - t.translation, -t.rotation) / t.scale) *
            sourceRatio,
    ];
  }
}
