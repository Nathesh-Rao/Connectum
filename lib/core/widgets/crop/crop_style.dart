import 'package:flutter/animation.dart';

import 'package:connectum/core/theme/theme.dart';

/// The look and feel numbers of the crop stage and its gestures.
class CropStyle {
  CropStyle._();

  static const scrimAlpha = 0.58;
  static const borderAlpha = 0.9;
  static const borderWidth = 1.5;
  static const gridAlpha = 0.55;
  static const gridWidth = 1.0;

  /// Space kept between the outline and the stage edge.
  static const stageInset = AppSpacing.md;

  /// A snap to a quarter turn within this many degrees.
  static const snapDegrees = 3.0;

  /// Double tap zoom, as a multiple of the fitting scale.
  static const doubleTapZoom = 2.5;

  /// Past this multiple of the fitting scale a double tap goes back to fit.
  static const zoomedThreshold = 1.25;

  /// A tap moves at most this far (logical px) and lasts at most this long.
  static const tapSlop = 18.0;
  static const tapMaxTime = Duration(milliseconds: 260);
  static const doubleTapGap = Duration(milliseconds: 320);
  static const doubleTapDistance = 48.0;

  /// A zoom step of the accessibility actions and a move step as a share of
  /// the outline.
  static const zoomStep = 1.35;
  static const moveStep = 0.2;

  /// A fling slower than this (px/s) does not carry on.
  static const minFlingSpeed = 200.0;
  static const flingDrag = 0.135;
  static const flingStopSpeed = 30.0;

  static const settle = Duration(milliseconds: 280);
  static const quarterTurn = Duration(milliseconds: 320);
  static const jump = Duration(milliseconds: 260);
  static const gridFade = Duration(milliseconds: 1100);

  /// The grid holds full strength while the fade value is above this.
  static const gridHold = 0.4;

  static const Curve curve = AppCurves.out;
}
