import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/long_text.dart';

/// A text of any length on a detail screen: the first [LongText.preview]
/// characters and "Show more" while it is longer; "Show less" folds it again.
/// Only the part shown is laid out, so a 50,000 character answer never slows
/// the screen down until the person asks for it.
class AppLongText extends StatefulWidget {
  const AppLongText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  State<AppLongText> createState() => _AppLongTextState();
}

class _AppLongTextState extends State<AppLongText> {
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final text = widget.text;
    if (!LongText.isLong(text, LongText.preview)) {
      return Text(text, style: widget.style);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _isOpen ? text : LongText.clip(text, LongText.preview),
          style: widget.style,
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _isOpen = !_isOpen),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Text(
              _isOpen ? 'Show less' : 'Show more',
              style: AppText.readableStrong.copyWith(
                color: AppColors.primaryStrong,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
