import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/features/forms/forms.dart';
import '../data/studio_ocr.dart';
import '../studio_scope_binding.dart';

/// The sample form with the "Fill from a document" card, on a scanner that
/// answers from memory. Also what `/debug/ocr` shows.
class OcrEntryScene extends StatefulWidget {
  const OcrEntryScene({super.key});

  @override
  State<OcrEntryScene> createState() => _OcrEntrySceneState();
}

class _OcrEntrySceneState extends State<OcrEntryScene> {
  late final _launch = StudioOcr.launch();

  @override
  Widget build(BuildContext context) => StudioScope<FormController>(
    tag: _launch.tag,
    create: () => StudioOcr.controller(_launch),
    builder: (context, c) => ColoredBox(
      color: AppColors.fill,
      child: SafeArea(bottom: false, child: FormView(launch: _launch)),
    ),
  );
}

/// The card while a document is read, its animation held still so that every
/// screenshot is the same.
class OcrReadingScene extends StatefulWidget {
  const OcrReadingScene({super.key});

  @override
  State<OcrReadingScene> createState() => _OcrReadingSceneState();
}

class _OcrReadingSceneState extends State<OcrReadingScene> {
  late final _launch = StudioOcr.launch();

  @override
  Widget build(BuildContext context) => StudioScope<FormController>(
    tag: _launch.tag,
    create: () => StudioOcr.controller(_launch),
    builder: (context, c) {
      final ocr = c.ocr;
      if (ocr == null) return const SizedBox.shrink();
      ocr.stage.value = OcrStage.reading;
      return ColoredBox(
        color: AppColors.fill,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              children: [
                Material(
                  type: MaterialType.transparency,
                  child: OcrEntryCard(ocr: ocr, frozenScanAt: 0.3),
                ),
                const SizedBox(height: AppSpacing.lg),
                const DocumentScanAnimation(
                  size: AppSpacing.documentScanMedium,
                  frozenAt: 0.3,
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// The review screen as it opens after a reading.
class OcrReviewScene extends StatefulWidget {
  const OcrReviewScene({
    super.key,
    this.isRemembered = false,
    this.isUnmatched = false,
  });

  final bool isRemembered;
  final bool isUnmatched;

  @override
  State<OcrReviewScene> createState() => _OcrReviewSceneState();
}

class _OcrReviewSceneState extends State<OcrReviewScene> {
  late final _review = StudioOcr.review(
    isRemembered: widget.isRemembered,
    isUnmatched: widget.isUnmatched,
  );

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.fill,
    child: SafeArea(
      bottom: false,
      child: Material(
        color: AppColors.white,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTop),
        child: OcrReviewSheet(review: _review),
      ),
    ),
  );
}
