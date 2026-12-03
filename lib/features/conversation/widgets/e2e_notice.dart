import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import '../../../data/e2e/e2e_texts.dart';

/// The notice at the very top of an encrypted chat: a Material info container
/// in ONE fixed pair ([AppTones.notice], a pale warm container and a dark amber
/// on-colour, not the chat's accent), a small lock, two or three centred lines
/// from the theme's `bodySmall` and an emphasised "Learn more". It spans the
/// thread's width (the thread pads 12 dp on each side), scrolls with the
/// messages, is not a message, and opens the "end-to-end encrypted" sheet when
/// tapped.
class E2eNotice extends StatelessWidget {
  const E2eNotice({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const tone = AppTones.notice;
    final base = (Theme.of(context).textTheme.bodySmall ?? AppText.readable)
        .copyWith(color: tone.onContainer, height: 1.4);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Semantics(
        button: true,
        label: E2eTexts.noticeSemantics,
        hint: E2eTexts.noticeHint,
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          key: const ValueKey('e2e-notice'),
          color: tone.container,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kBubbleRadius),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.minTapTarget,
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Row(
                  children: [
                    Icon(
                      Icons.lock_outline,
                      key: const ValueKey('e2e-notice-lock'),
                      size: AppSpacing.statusIcon + 2,
                      color: tone.onContainer,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          style: base,
                          children: [
                            const TextSpan(text: E2eTexts.noticeShort),
                            const TextSpan(text: ' '),
                            TextSpan(
                              text: E2eTexts.learnMore,
                              style: base.copyWith(
                                fontWeight: FontWeight.w700,
                                decoration: TextDecoration.underline,
                                decorationColor: tone.onContainer,
                              ),
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
