import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/widgets/widgets.dart';

/// Words and numbers of "Remember my sign-in on this device". The server
/// decides the length (`CONNECTUM_TRUST_DAYS`, 15); this is only the text.
class RememberSignIn {
  RememberSignIn._();

  static const days = 15;
  static const label = 'Remember my sign-in on this device';
  static const helper = 'Skip the email code on this device for $days days.';
  static const hint = "You're remembered on this device.";
}

/// The box itself: always starts unticked, never kept between visits (the
/// state lives in the screen's controller, which is new at every visit).
class RememberSignInBox extends StatelessWidget {
  const RememberSignInBox({super.key, required this.isTicked});

  final RxBool isTicked;

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => AppCheckbox(
        value: isTicked.value,
        onChanged: (v) => isTicked.value = v,
        label: RememberSignIn.label,
        helper: RememberSignIn.helper,
      ),
    );
  }
}
