import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';

/// The message under a field: a small error icon and the words, announced by
/// a screen reader when it appears.
class AppFieldError extends StatelessWidget {
  const AppFieldError(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(
            Icons.error_outline,
            size: AppSpacing.formErrorIcon,
            color: AppColors.error,
          ),
        ),
        const SizedBox(width: AppSpacing.xxs),
        Flexible(child: Text(text, style: AppText.error)),
      ],
    ),
  );
}
