import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';

/// What one press of Back on the home screen does. Sheets, dialogs and pushed
/// screens are routes above the home and take Back before this is asked.
///
/// In order: the keyboard closes; whatever is open inside the tab closes
/// ([layers]); a tab other than the chat list goes to the chat list; on the
/// chat list the first press says "Press back again to exit" and a second one
/// within [window] leaves the app.
class HomeBack {
  HomeBack({
    required this.isOnChats,
    required this.goToChats,
    required this.showToast,
    required this.hideToast,
    this.isTourActive,
    this.cancelTour,
    Future<void> Function()? exit,
    DateTime Function()? now,
  }) : _exit = exit ?? SystemNavigator.pop,
       _now = now ?? DateTime.now;

  static const window = Duration(seconds: 2);

  final bool Function() isOnChats;
  final VoidCallback goToChats;
  final VoidCallback showToast;
  final VoidCallback hideToast;
  final bool Function()? isTourActive;
  final VoidCallback? cancelTour;
  final Future<void> Function() _exit;
  final DateTime Function() _now;

  final layers = AppBackLayers();

  DateTime? _armed;

  void _disarm() {
    if (_armed == null) return;
    _armed = null;
    hideToast();
  }

  void press({required bool isKeyboardOpen}) {
    if (isTourActive?.call() ?? false) {
      _disarm();
      cancelTour?.call();
      return;
    }
    if (isKeyboardOpen) {
      _disarm();
      FocusManager.instance.primaryFocus?.unfocus();
      return;
    }
    if (layers.take()) {
      _disarm();
      return;
    }
    if (!isOnChats()) {
      _disarm();
      goToChats();
      return;
    }
    final armed = _armed;
    final now = _now();
    if (armed != null && now.difference(armed) < window) {
      _disarm();
      fireAndLog('home_back', _exit);
      return;
    }
    _armed = now;
    showToast();
  }
}

/// Gives the home screen's Back to [flow], with predictive back too. iOS has
/// no system Back: nothing is held there except while a tour shows.
class HomeBackGuard extends StatelessWidget {
  const HomeBackGuard({
    super.key,
    required this.flow,
    required this.child,
    this.isTourActive = false,
  });

  final HomeBack flow;
  final bool isTourActive;
  final Widget child;

  /// The toast above the bottom bar.
  static void showExitToast(BuildContext context, double barHeight) =>
      AppPillToast.show(
        context,
        AppTexts.pressBackAgain,
        bottomClearance: barHeight,
      );

  @override
  Widget build(BuildContext context) {
    final isAndroid = defaultTargetPlatform == TargetPlatform.android;
    return AppBackScope(
      layers: flow.layers,
      child: PopScope(
        canPop: !isAndroid && !isTourActive,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (!isAndroid) {
            flow.cancelTour?.call();
            return;
          }
          flow.press(isKeyboardOpen: View.of(context).viewInsets.bottom > 0);
        },
        child: child,
      ),
    );
  }
}
