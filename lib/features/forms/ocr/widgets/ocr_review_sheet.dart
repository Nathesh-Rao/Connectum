import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import '../../form_field_icons.dart';
import '../../widgets/form_field_shell.dart';
import '../../widgets/location_texts.dart';
import '../ocr_review_controller.dart';
import 'ocr_piece_chooser.dart';

/// "From your document": what would go into each field, to correct before it
/// does. Full screen; closing it any other way than Fill changes nothing.
class OcrReviewSheet extends StatelessWidget {
  const OcrReviewSheet({super.key, required this.review});

  final OcrReviewController review;

  static Future<void> show(BuildContext context, OcrReviewController review) =>
      AppBottomSheet.showFull<void>(
        context,
        child: OcrReviewSheet(review: review),
      );

  Future<void> _apply(BuildContext context) async {
    final filled = await review.apply();
    if (filled > 0 && context.mounted) Navigator.of(context).pop();
  }

  String get _help => switch (review.outcome) {
    OcrOutcome.remembered => OcrTexts.remembered,
    OcrOutcome.automatic => OcrTexts.automatic,
    OcrOutcome.nothing => OcrTexts.nothingMatched,
  };

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const AppSheetHandle(),
      Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.sheetPaddingX,
          AppSpacing.xs,
          AppSpacing.sm,
          0,
        ),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: const Text(OcrTexts.reviewTitle, style: AppText.title),
              ),
            ),
            AppButton.icon(
              icon: Icons.close,
              semanticLabel: OcrTexts.cancel,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
      if (review.fields.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sheetPaddingX,
            0,
            AppSpacing.sheetPaddingX,
            AppSpacing.sm,
          ),
          child: Text(_help, style: AppText.readable),
        ),
      Expanded(
        child: review.fields.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.sheetPaddingX),
                  child: Text(
                    OcrTexts.noField,
                    textAlign: TextAlign.center,
                    style: AppText.body,
                  ),
                ),
              )
            : Obx(() => _list(context)),
      ),
      Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        padding: EdgeInsets.fromLTRB(
          AppSpacing.sheetPaddingX,
          AppSpacing.sm,
          AppSpacing.sheetPaddingX,
          AppSpacing.sm + MediaQuery.paddingOf(context).bottom,
        ),
        child: Obx(() {
          final count = review.fillCount;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppButton.primary(
                label: OcrTexts.verify,
                isCentered: true,
                isLoading: review.isApplying.value,
                onPressed: count == 0
                    ? null
                    : () => fireAndLog('ocr', () => _apply(context)),
              ),
              const SizedBox(height: AppSpacing.xs),
              AppButton.secondary(
                label: OcrTexts.cancel,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          );
        }),
      ),
    ],
  );

  /// The fields with a chosen text first, the rest in a group that folds.
  Widget _list(BuildContext context) {
    final rows = review.rows;
    final chosen = [
      for (final r in rows)
        if (r.picked != null) r,
    ];
    final others = [
      for (final r in rows)
        if (r.picked == null) r,
    ];
    final isOpen = review.isOthersOpen.value;
    // Read here so the list is rebuilt when the debug block folds.
    final isDiagnosticsOpen = review.isDiagnosticsOpen.value;
    final items = <Widget Function(BuildContext)>[
      // Debug and profile builds only.
      if (!kReleaseMode)
        (_) => _ScanDiagnostics(
          lines: review.scanDiagnostics,
          isOpen: isDiagnosticsOpen,
          onTap: () => review.isDiagnosticsOpen.value = !isDiagnosticsOpen,
        ),
      for (final r in chosen) (context) => _row(context, r),
      if (others.isNotEmpty)
        (_) => _GroupHeader(
          title: chosen.isEmpty
              ? OcrTexts.all(others.length)
              : OcrTexts.others(others.length),
          isOpen: isOpen,
          onTap: () => review.isOthersOpen.value = !isOpen,
        ),
      if (isOpen)
        for (final r in others) (context) => _row(context, r),
    ];
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sheetPaddingX,
        AppSpacing.xxs,
        AppSpacing.sheetPaddingX,
        AppSpacing.md,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) => items[i](context),
    );
  }

  Widget _row(BuildContext context, OcrRow row) => _ReviewRow(
    key: ValueKey(row.field.name),
    row: row,
    text: row.picked == null
        ? OcrTexts.leaveEmpty
        : OcrTexts.clip(review.pieces[row.picked!].text),
    onTap: () => fireAndLog('ocr', () => _choose(context, row.field, row)),
  );

  Future<void> _choose(
    BuildContext context,
    FormFieldDef field,
    OcrRow row,
  ) async {
    final picked = await OcrPieceChooser.show(
      context,
      title: field.caption,
      pieces: review.pieces,
      selected: row.picked,
    );
    if (picked == null) return;
    review.choose(field.name, picked == OcrPieceChooser.empty ? null : picked);
  }
}

class _ScanDiagnostics extends StatelessWidget {
  const _ScanDiagnostics({
    required this.lines,
    required this.isOpen,
    required this.onTap,
  });

  final List<String> lines;
  final bool isOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    key: const ValueKey('ocr-scan-diagnostics'),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Text(
        isOpen
            ? ['${OcrTexts.diagnostics} ▴', ...lines].join('\n')
            : '${OcrTexts.diagnostics} ▾',
        style: AppText.caption,
      ),
    ),
  );
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.title,
    required this.isOpen,
    required this.onTap,
  });

  final String title;
  final bool isOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    expanded: isOpen,
    child: InkWell(
      onTap: onTap,
      borderRadius: AppRadius.controlAll,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
        child: Row(
          children: [
            Expanded(child: Text(title, style: AppText.bodyStrong)),
            Icon(
              isOpen ? Icons.expand_less : Icons.expand_more,
              color: AppColors.muted,
            ),
          ],
        ),
      ),
    ),
  );
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({
    super.key,
    required this.row,
    required this.text,
    required this.onTap,
  });

  final OcrRow row;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final f = row.field;
    final replaces = row.replaces;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(child: FormFieldLabel(f.caption)),
          FormFieldShell(
            tile: FormIconTile(FormFieldIcons.of(f)),
            hasError: row.error != null,
            semanticLabel: OcrTexts.chooseFor(f.caption),
            onTap: onTap,
            trailing: const [FormTrailingIcon(Icons.expand_more)],
            child: Text(
              text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: AppText.input.copyWith(
                color: row.picked == null ? AppColors.muted : AppColors.ink,
              ),
            ),
          ),
          if (row.shownAs case final label?)
            _under(Text(OcrTexts.fills(label), style: AppText.caption)),
          if (row.error != null)
            _under(AppFieldError(row.error!))
          else if (row.note != null)
            _under(AppFieldError(row.note!))
          else ...[
            if (row.hint case final hint?)
              _under(Text(hint, style: AppText.caption)),
            if (row.isGuess)
              _under(
                Row(
                  children: [
                    Icon(
                      Icons.help_outline,
                      size: AppSpacing.formErrorIcon,
                      color: AppTones.amber.strong,
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                    Flexible(
                      child: Text(
                        OcrTexts.checkThis,
                        style: AppText.caption.copyWith(
                          color: AppTones.amber.strong,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (replaces != null)
              _under(
                Text(
                  OcrTexts.replaces(OcrTexts.clip(replaces)),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption,
                ),
              ),
          ],
          // Debug and profile builds only: why a field is not being filled.
          if (!kReleaseMode)
            if (row.diagnostics case final line?)
              _under(
                Text(
                  line,
                  key: ValueKey('ocr-diagnostics-${f.name}'),
                  style: AppText.caption,
                ),
              ),
        ],
      ),
    );
  }

  static Widget _under(Widget child) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.xxs),
    child: child,
  );
}
