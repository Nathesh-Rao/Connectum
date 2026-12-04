import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/physics.dart';

class AppDurations {
  AppDurations._();

  static const fast = Duration(milliseconds: 190);
  static const fab = Duration(milliseconds: 200);
  static const listEnter = Duration(milliseconds: 200);
  static const base = Duration(milliseconds: 320);
  static const slow = Duration(milliseconds: 500);
  static const page = Duration(milliseconds: 450);
  static const reduced = Duration(milliseconds: 150);
  static const stagger = Duration(milliseconds: 55);
  static const splashHold = Duration(milliseconds: 1800);
  static const copiedHold = Duration(milliseconds: 1500);
  static const spin = Duration(milliseconds: 900);
  static const stateFloat = Duration(seconds: 3);
  static const sheetResize = Duration(milliseconds: 230);
  static const scanSweep = Duration(seconds: 1);

  /// One pass of the scanning band down a document and back.
  static const documentScan = Duration(milliseconds: 1800);
  static const scanSuccess = Duration(milliseconds: 300);
  static const chartGrow = Duration(milliseconds: 400);
  static const smartControls = Duration(milliseconds: 220);
  static const fileFull = Duration(milliseconds: 240);
  static const smartChip = Duration(milliseconds: 190);
  static const tourHint = Duration(milliseconds: 1600);
  static const tourPulse = Duration(milliseconds: 900);
  static const tourPointerMove = Duration(milliseconds: 450);
  static const tourTap = Duration(milliseconds: 380);
  static const tourHold = Duration(milliseconds: 800);
  static const tourSwipe = Duration(milliseconds: 520);
  static const tourFade = Duration(milliseconds: 160);
  static const searchToggle = Duration(milliseconds: 300);
  static const calloutMenu = Duration(milliseconds: 640);
  static const approvalExpand = Duration(milliseconds: 500);
  static const approvalStagger = Duration(milliseconds: 20);

  /// How long the tour holds a nudged row open.
  static const swipeNudgeHold = Duration(milliseconds: 600);
}

class AppCurves {
  AppCurves._();

  static const out = Cubic(0.25, 0.06, 0.12, 1);
  static const easeIn = Cubic(0.4, 0, 1, 1);
  static const inOut = Cubic(0.65, 0, 0.35, 1);
  static const emphasized = Curves.easeInOutCubicEmphasized;
  static const softOvershoot = Cubic(0.3, 0.9, 0.4, 1.18);

  static const sheetSpring = SpringDescription(
    mass: 1,
    stiffness: 300,
    damping: 32,
  );
  static const sheet = SpringCurve(sheetSpring, Duration(milliseconds: 500));
  static const pressSpring = SpringDescription(
    mass: 1,
    stiffness: 420,
    damping: 34,
  );
}

class AppDistances {
  AppDistances._();

  static const double rise = 12;
  static const double stateFloat = 4;
  static const double stateIntroScale = 0.94;
  static const double tab = 8;
  static const double modeShift = 24;
  static const double enter = 16;
  static const double parallax = 0.25;
  static const double pressScale = 0.97;

  /// Opacity of a disabled toned button over white.
  static const double tonedDisabledOpacity = 0.45;
  static const double introScale = 1.02;
  static const double chipPopScale = 0.7;
  static const double scrimOpacity = 0.12;
  static const double drawerBodyScale = 0.94;

  /// A swiped row: the release speed (per second) that decides by its
  /// direction, how far it can be pulled past its actions, and the share of
  /// the finger's travel it follows there.
  static const double swipeFling = 300;
  static const double swipeOverdrag = 24;
  static const double swipeResistance = 0.25;
}

/// Springs of the app. [approval] is critically damped (damping is
/// 2 * sqrt(mass * stiffness)), so it settles with no overshoot.
class AppSpring {
  AppSpring._();

  static final approval = SpringDescription(
    mass: 1,
    stiffness: 380,
    damping: 2 * math.sqrt(380),
  );

  /// A swiped row snapping open or closed, critically damped too.
  static final swipe = SpringDescription(
    mass: 1,
    stiffness: 520,
    damping: 2 * math.sqrt(520),
  );
}

class SpringCurve extends Curve {
  const SpringCurve(this.spring, this.settle);

  final SpringDescription spring;
  final Duration settle;

  @override
  double transformInternal(double t) {
    final seconds = settle.inMilliseconds / 1000;
    return SpringSimulation(spring, 0, 1, 0).x(t * seconds);
  }
}
