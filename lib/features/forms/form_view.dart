import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'form_controller.dart';
import 'models/form_launch.dart';
import 'ocr/widgets/ocr_entry_card.dart';
import 'widgets/form_field_row.dart';
import 'widgets/form_grid_editor.dart';

/// A form, full height, rising over the chat: title and close at the top,
/// the fields in the middle, Done (or Save) pinned under them and above the
/// keyboard. The chat stays mounted underneath.
class FormView extends GetView<FormController> {
  const FormView({super.key, required this.launch});

  final FormLaunch launch;

  @override
  String? get tag => launch.tag;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    AppStateImage.precache(context, const [
      AppStateImageKind.error,
      AppStateImageKind.offline,
    ], size: AppSpacing.stateImageSmall);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close(context, c);
      },
      child: AppScaffold(
        isScrollable: false,
        padding: EdgeInsets.zero,
        backgroundColor: Colors.transparent,
        hasOuterBottomBar: true,
        body: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: AppColors.white,
              borderRadius: AppRadius.sheetTop,
            ),
            child: ClipRRect(
              borderRadius: AppRadius.sheetTop,
              child: LayoutBuilder(
                builder: (context, box) => Column(
                  children: [
                    _Header(launch: launch, onClose: () => _close(context, c)),
                    if (c.isEncryptedChat) const _EncryptionNote(),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: math.min(
                          AppSpacing.formBannerMaxHeight,
                          box.maxHeight / 3,
                        ),
                      ),
                      child: Obx(() {
                        final text = c.banner.value;
                        return AnimatedSize(
                          duration: AppDurations.fast,
                          curve: AppCurves.out,
                          alignment: Alignment.topCenter,
                          child: text == null
                              ? const SizedBox(width: double.infinity)
                              : _Banner(text: text, controller: c),
                        );
                      }),
                    ),
                    // Nothing in the form can be changed while a save is out.
                    Expanded(
                      child: Obx(
                        () => AbsorbPointer(
                          absorbing: c.isSubmitting.value,
                          child: _Body(controller: c),
                        ),
                      ),
                    ),
                    _Footer(launch: launch, controller: c),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Closing with edits asks first; while a save is out it waits, and says
  /// so.
  Future<void> _close(BuildContext context, FormController c) async {
    if (c.isSubmitting.value) {
      AppNotices.info(FormController.submittingHint);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    if (!c.isDirty) {
      Get.back<bool>(result: false);
      return;
    }
    await AppBottomSheet.show<void>(
      context,
      title: 'Discard changes?',
      child: Builder(
        builder: (sheet) => _ConfirmDiscard(
          onKeep: !c.canKeepAnswers
              ? null
              : () async {
                  Navigator.of(sheet).pop();
                  if (await c.keep()) Get.back<bool>(result: false);
                },
          onDiscard: () {
            fireAndLog('form_view', c.discard);
            Navigator.of(sheet).pop();
            Get.back<bool>(result: false);
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.launch, required this.onClose});

  final FormLaunch launch;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.xs,
      AppSpacing.sm,
      AppSpacing.md,
      AppSpacing.xs,
    ),
    child: Row(
      children: [
        AppButton.icon(
          icon: Icons.close,
          semanticLabel: 'Cancel',
          onPressed: onClose,
        ),
        const SizedBox(width: AppSpacing.xxs),
        Expanded(
          child: Text(
            launch.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.title,
          ),
        ),
      ],
    ),
  );
}

class _EncryptionNote extends StatelessWidget {
  const _EncryptionNote();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.fromLTRB(
      AppSpacing.sheetPaddingX,
      0,
      AppSpacing.sheetPaddingX,
      AppSpacing.xs,
    ),
    child: Row(
      children: [
        Icon(Icons.lock_open_outlined, size: 14, color: AppColors.muted),
        SizedBox(width: AppSpacing.xxs),
        Expanded(
          child: Text(
            "Forms in this chat aren't end-to-end encrypted",
            style: AppText.caption,
          ),
        ),
      ],
    ),
  );
}

/// What stopped the save: a headline, the refused fields (a tap shows one) and
/// what can be done about it.
class _Banner extends StatelessWidget {
  const _Banner({required this.text, required this.controller});

  static const listed = 5;

  final String text;
  final FormController controller;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.fromLTRB(
      AppSpacing.sheetPaddingX,
      0,
      AppSpacing.sheetPaddingX,
      AppSpacing.xs,
    ),
    decoration: BoxDecoration(
      color: AppColors.primarySoft,
      borderRadius: AppRadius.controlAll,
      border: Border.all(color: AppColors.primaryTintStrong),
    ),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, size: 16, color: AppColors.error),
          const SizedBox(width: AppSpacing.xs),
          Expanded(child: Obx(_content)),
        ],
      ),
    ),
  );

  Widget _content() {
    final c = controller;
    final problems = c.problems.toList();
    final more = problems.length - listed;
    final isBusy = c.isSubmitting.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text, style: AppText.readable),
        for (final p in problems.take(listed))
          _ProblemLine(
            problem: p,
            onTap: p.target == null ? null : () => c.scrollTo(p.target),
          ),
        if (more > 0)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xxs),
            child: Text('and $more more', style: AppText.caption),
          ),
        if (c.canRetry.value || c.canSaveUnposted.value)
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              if (c.canRetry.value)
                AppButton.text(
                  label: 'Retry',
                  tone: AppTextButtonTone.accent,
                  onPressed: isBusy ? null : c.done,
                ),
              if (c.canSaveUnposted.value)
                AppButton.text(
                  label: 'Save without posting',
                  tone: AppTextButtonTone.accent,
                  onPressed: isBusy ? null : c.saveWithoutPosting,
                ),
            ],
          ),
      ],
    );
  }
}

class _ProblemLine extends StatelessWidget {
  const _ProblemLine({required this.problem, required this.onTap});

  final FormProblem problem;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Text(
          problem.text,
          style: onTap == null
              ? AppText.readable
              : AppText.readable.copyWith(color: AppColors.primary),
        ),
      ),
    ),
  );
}

class _Body extends StatelessWidget {
  const _Body({required this.controller});

  final FormController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Obx(
      () => AppStateView(
        state: c.viewState.value,
        errorMessage: "We couldn't open this form.",
        onRetry: c.retry,
        loadingChild: const _Skeleton(),
        child: _Fields(controller: c),
      ),
    );
  }
}

class _Fields extends StatelessWidget {
  const _Fields({required this.controller});

  final FormController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final def = c.definition!;
    // Sections only watch values when one of them has a condition.
    if (!c.hasSectionConditions) return _list(c, def, c.visibleSections());
    return Obx(() => _list(c, def, c.visibleSections()));
  }

  Widget _list(FormController c, FormDefinition def, List<String> sections) {
    {
      // Every field is built, so a refused one far down can be scrolled to.
      return SingleChildScrollView(
        controller: c.scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sheetPaddingX,
          AppSpacing.xxs,
          AppSpacing.sheetPaddingX,
          AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (c.ocr != null) OcrEntryCard(ocr: c.ocr!),
            for (final name in sections) ...[
              if (name.isNotEmpty &&
                  (def.sectionOf(name)?.caption ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(
                    top: AppSpacing.xs,
                    bottom: AppSpacing.sm,
                  ),
                  child: Text(
                    def.sectionOf(name)!.caption.toUpperCase(),
                    style: AppText.eyebrow.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (c.grids[name] != null)
                FormGridEditor(controller: c, grid: c.grids[name]!)
              else
                for (final f in def.fieldsOf(name))
                  if (c.fields[f.name] != null)
                    FormFieldRow(controller: c, input: c.fields[f.name]!),
            ],
          ],
        ),
      );
    }
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.launch, required this.controller});

  final FormLaunch launch;
  final FormController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.sheetPaddingX,
        AppSpacing.sm,
        AppSpacing.sheetPaddingX,
        AppSpacing.sheetPaddingBottom -
            AppSpacing.xs +
            MediaQuery.paddingOf(context).bottom,
      ),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Obx(
        () => AppButton.primary(
          label: launch.buttonLabel,
          loadingLabel: 'Submitting...',
          isCentered: true,
          isLoading: c.isSubmitting.value,
          onPressed:
              c.viewState.value == AppViewState.content &&
                  !c.hasBlockingField.value
              ? c.done
              : null,
        ),
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => AppSkeletonScope(
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sheetPaddingX,
        AppSpacing.xxs,
        AppSpacing.sheetPaddingX,
        AppSpacing.lg,
      ),
      children: [
        for (var i = 0; i < 5; i++)
          const Padding(
            padding: EdgeInsets.only(bottom: AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppSkeleton(width: 90, height: AppSpacing.sm),
                SizedBox(height: AppSpacing.xs),
                AppSkeleton(height: AppSpacing.controlHeight),
              ],
            ),
          ),
      ],
    ),
  );
}

class _ConfirmDiscard extends StatelessWidget {
  const _ConfirmDiscard({required this.onDiscard, this.onKeep});

  final VoidCallback onDiscard;

  /// Offered after a save that failed.
  final VoidCallback? onKeep;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        onKeep == null
            ? 'What you filled in will be lost.'
            : 'Keep your answers for the next time you open this form, or '
                  'discard them. Nothing is sent by itself.',
        style: AppText.readable,
      ),
      const SizedBox(height: AppSpacing.lg),
      if (onKeep != null) ...[
        AppButton.primary(
          label: 'Keep answers',
          isCentered: true,
          onPressed: onKeep,
        ),
        const SizedBox(height: AppSpacing.xs),
        AppButton.secondary(
          label: 'Discard',
          isDanger: true,
          onPressed: onDiscard,
        ),
      ] else
        AppButton.primary(
          label: 'Discard',
          isCentered: true,
          onPressed: onDiscard,
        ),
      const SizedBox(height: AppSpacing.xs),
      AppButton.secondary(
        label: 'Keep editing',
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  );
}
