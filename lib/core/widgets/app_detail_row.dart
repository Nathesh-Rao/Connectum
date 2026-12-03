import 'package:flutter/material.dart';
import 'app_long_text.dart';

import 'package:connectum/core/theme/theme.dart';

/// A caption above its value, with a hairline between rows, for a detail
/// sheet.
class AppDetailRow extends StatelessWidget {
  const AppDetailRow({
    super.key,
    required this.caption,
    required this.value,
    this.valueColor = AppColors.ink,
    this.hasDivider = true,
  });

  final String caption;
  final String value;
  final Color valueColor;
  final bool hasDivider;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        border: hasDivider
            ? const Border(top: BorderSide(color: AppColors.line))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(caption, style: AppText.readable),
          const SizedBox(height: AppSpacing.xxs),
          AppLongText(value, style: AppText.body.copyWith(color: valueColor)),
        ],
      ),
    );
  }
}
