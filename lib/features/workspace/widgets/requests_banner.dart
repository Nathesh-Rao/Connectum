import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import '../models/requests_notice.dart';

/// "N requests waiting for your decision", with Review. Shown for a few
/// seconds when the number changes, as on the web.
class RequestsBanner extends StatelessWidget {
  const RequestsBanner({
    super.key,
    required this.notice,
    required this.onReview,
  });

  final RequestsNotice notice;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    const tone = AppTones.purple;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        color: tone.tint,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          children: [
            Icon(Icons.how_to_reg, color: tone.strong),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    notice.title,
                    style: AppText.readableStrong.copyWith(color: tone.strong),
                  ),
                  Text(
                    notice.subtitle,
                    style: AppText.caption.copyWith(color: tone.strong),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            AppButton.text(
              label: notice.action,
              tone: AppTextButtonTone.accent,
              onPressed: onReview,
            ),
          ],
        ),
      ),
    );
  }
}
