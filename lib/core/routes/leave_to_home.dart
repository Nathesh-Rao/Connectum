import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'app_routes.dart';

/// Leaving a screen that may be the only one (the app opened straight on it):
/// it goes to the home's chat list then, never out of the app.
class LeaveToHome {
  LeaveToHome._();

  static bool hasScreenBelow(BuildContext context) => Navigator.canPop(context);

  static void leave(BuildContext context) {
    if (hasScreenBelow(context)) {
      Get.back<void>();
    } else {
      fireAndLog('leave_to_home', () async => Get.offAllNamed(AppRoutes.chats));
    }
  }
}
