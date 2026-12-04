import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import '../../../../data/ocr/ocr_documents.dart';
import '../../widgets/location_texts.dart';
import '../ocr_fill_controller.dart';
import 'document_scan_animation.dart';
import 'ocr_review_sheet.dart';

/// The card at the top of a form that fills it from a photo or a file. It is
/// there only while document reading is on and the phone is online.
class OcrEntryCard extends StatelessWidget {
  const OcrEntryCard({super.key, required this.ocr, this.frozenScanAt});

  final OcrFillController ocr;

  /// Holds the reading animation still at this point of its loop, for
  /// screenshots and tests.
  final double? frozenScanAt;

  static const _tone = AppTones.primary;

  Future<void> _start(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final source = await AppBottomSheet.show<OcrSource>(
      context,
      title: OcrTexts.title,
      child: const OcrSourceList(),
    );
    if (source == null) return;
    final review = await ocr.scan(source);
    if (review == null || !context.mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    await OcrReviewSheet.show(context, review);
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    if (!ocr.isShown) return const SizedBox.shrink();
    final stage = ocr.stage.value;
    final isBusy = stage != OcrStage.idle;
    final error = ocr.error.value;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _card(context, stage, isBusy),
          if (error != null && !isBusy)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Row(
                children: [
                  Expanded(child: AppFieldError(error)),
                  if (ocr.canOpenSettings.value)
                    AppCircleIconButton(
                      icon: Icons.settings_outlined,
                      label: OcrTexts.openSettings,
                      onPressed: () =>
                          fireAndLog('ocr', () => AppSettings.open()),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  });

  Widget _card(BuildContext context, OcrStage stage, bool isBusy) {
    final title = switch (stage) {
      OcrStage.idle => OcrTexts.title,
      OcrStage.picking => OcrTexts.preparing,
      OcrStage.reading => OcrTexts.reading,
    };
    return Semantics(
      container: true,
      button: !isBusy,
      liveRegion: isBusy,
      child: Material(
        color: _tone.tint,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.cardAll,
          side: BorderSide(color: _tone.tintStrong),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: isBusy ? null : () => fireAndLog('ocr', () => _start(context)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSpacing.formsRow),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: AppSpacing.minTapTarget,
                      height: AppSpacing.minTapTarget,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: AppColors.white,
                        borderRadius: AppRadius.controlAll,
                      ),
                      child: AnimatedSwitcher(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : AppDurations.fast,
                        child: switch (stage) {
                          // The card's own words say it: the tile is silent.
                          OcrStage.reading => DocumentScanAnimation(
                            key: const ValueKey('ocr-tile-reading'),
                            frozenAt: frozenScanAt,
                          ),
                          OcrStage.picking => const AppSpinner(
                            key: ValueKey('ocr-tile-picking'),
                          ),
                          OcrStage.idle => Icon(
                            Icons.document_scanner_outlined,
                            key: const ValueKey('ocr-tile-idle'),
                            size: AppSpacing.formTileIcon,
                            color: _tone.strong,
                          ),
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, style: AppText.bodyStrong),
                        if (!isBusy)
                          const Text(OcrTexts.hint, style: AppText.readable),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  if (isBusy)
                    AppCircleIconButton(
                      icon: Icons.close,
                      label: OcrTexts.cancelReading,
                      onPressed: ocr.cancel,
                    )
                  else
                    ExcludeSemantics(
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: AppSpacing.formsChevron,
                        color: _tone.strong,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Where the document comes from.
class OcrSourceList extends StatelessWidget {
  const OcrSourceList({super.key});

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (source, icon, title) in const [
        (OcrSource.camera, Icons.photo_camera_outlined, OcrTexts.takePhoto),
        (OcrSource.gallery, Icons.photo_library_outlined, OcrTexts.fromGallery),
        (OcrSource.file, Icons.description_outlined, OcrTexts.chooseFile),
      ])
        AppListRow(
          title: title,
          leading: Icon(icon, color: AppColors.ink),
          onTap: () => Navigator.of(context).pop(source),
        ),
    ],
  );
}
