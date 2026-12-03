import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import '../form_field_icons.dart';
import 'location_texts.dart';

/// The small tinted square at the start of a field: its icon, or a dot in
/// [dot]'s colour for a list whose choices rank. A read-only tile is neutral.
class FormIconTile extends StatelessWidget {
  const FormIconTile(
    this.picture, {
    super.key,
    this.dot,
    this.isReadOnly = false,
  });

  final FormFieldIcon picture;
  final AppTone? dot;
  final bool isReadOnly;

  @override
  Widget build(BuildContext context) {
    final tone = isReadOnly ? FormFieldIcons.readOnlyTone : dot ?? picture.tone;
    return ExcludeSemantics(
      child: Container(
        width: AppSpacing.formTile,
        height: AppSpacing.formTile,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tone.tint,
          borderRadius: AppRadius.controlAll,
        ),
        child: dot != null
            ? FormDot(tone)
            : Icon(
                picture.icon,
                size: AppSpacing.formTileIcon,
                color: tone.strong,
              ),
      ),
    );
  }
}

/// The coloured dot of a ranked choice.
class FormDot extends StatelessWidget {
  const FormDot(this.tone, {super.key});

  final AppTone tone;

  @override
  Widget build(BuildContext context) => Container(
    width: AppSpacing.formDot,
    height: AppSpacing.formDot,
    decoration: BoxDecoration(color: tone.solid, shape: BoxShape.circle),
  );
}

/// The glyph at the end of a field: chevron, calendar or clock.
class FormTrailingIcon extends StatelessWidget {
  const FormTrailingIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Icon(
      icon,
      size: AppSpacing.formTrailingIcon,
      color: AppColors.muted,
    ),
  );
}

/// The label over a field, with a red star when it is required.
class FormFieldLabel extends StatelessWidget {
  const FormFieldLabel(this.caption, {super.key, this.isRequired = false});

  final String caption;
  final bool isRequired;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.formLabelGap),
    child: Text.rich(
      TextSpan(
        text: caption,
        children: [
          if (isRequired)
            const TextSpan(
              text: ' *',
              style: TextStyle(color: AppColors.error),
            ),
        ],
      ),
      semanticsLabel: isRequired ? '$caption, required' : caption,
      style: AppText.fieldLabel,
    ),
  );
}

/// The box of a field that is not typed into: the icon tile, the value, what
/// is at the end, and the error under it.
class FormFieldShell extends StatelessWidget {
  const FormFieldShell({
    super.key,
    required this.tile,
    required this.child,
    this.trailing = const [],
    this.actionsBelow = false,
    this.below,
    this.onTap,
    this.error,
    this.hasError = false,
    this.isReadOnly = false,
    this.isDisabled = false,
    this.isDashed = false,
    this.isFocused = false,
    this.toggled,
    this.semanticLabel,
    this.link,
    this.boxKey,
  });

  final Widget tile;
  final Widget child;

  /// Icons and icon buttons at the end of the first line.
  final List<Widget> trailing;

  /// The end goes under the value, for a box too narrow for both.
  final bool actionsBelow;

  /// Drawn inside the box, under the first line.
  final Widget? below;
  final VoidCallback? onTap;

  /// Shown under the box, and marks it.
  final RxnString? error;

  /// Marks the box; the message is drawn by the caller.
  final bool hasError;

  /// Flat: tinted, with no outline unless marked. A tap only says so.
  final bool isReadOnly;

  /// Not usable for now (a list waiting, loading or empty).
  final bool isDisabled;

  /// Filled by the system: a dashed outline.
  final bool isDashed;

  /// Its list is open.
  final bool isFocused;

  /// Set for a switch.
  final bool? toggled;

  /// The field's caption, read before the value of a box that is tapped.
  final String? semanticLabel;
  final LayerLink? link;
  final Key? boxKey;

  static void _sayReadOnly() => AppNotices.info(FormTexts.readOnly);

  Widget _box(bool isMarked) {
    final isQuiet = isReadOnly || isDisabled;
    final isActive = isMarked || isFocused;
    final color = isMarked
        ? AppColors.error
        : isFocused
        ? AppColors.primaryBright
        : isQuiet
        ? AppColors.line
        : AppColors.inputBorder;
    final width = isActive ? AppSpacing.formActiveBorder : 1.0;
    final end = trailing.isEmpty
        ? null
        : Row(mainAxisSize: MainAxisSize.min, children: trailing);
    final isEndBelow = actionsBelow && end != null;
    final line = Row(
      children: [
        tile,
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
            child: child,
          ),
        ),
        if (end != null && !isEndBelow) ...[
          const SizedBox(width: AppSpacing.xs),
          end,
        ],
      ],
    );
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: line,
        ),
        if (isEndBelow)
          Align(alignment: AlignmentDirectional.centerEnd, child: end),
        if (below != null)
          Padding(
            padding: const EdgeInsets.only(
              top: AppSpacing.xxs,
              bottom: AppSpacing.xxs,
            ),
            child: below,
          ),
      ],
    );
    // The outline and the space inside it add up to the same whatever the
    // outline's width, so a box never grows when it is marked.
    const inset = AppSpacing.formActiveBorder;
    final isFlat = isReadOnly && !isActive;
    final extra = isDashed || isFlat ? inset : inset - width;
    final box = Container(
      key: boxKey,
      constraints: const BoxConstraints(minHeight: AppSpacing.controlHeight),
      padding: EdgeInsetsDirectional.fromSTEB(
        AppSpacing.formPaddingX - inset + extra,
        AppSpacing.xxs - inset + extra,
        (end == null ? AppSpacing.formPaddingX : AppSpacing.xs) - inset + extra,
        AppSpacing.xxs - inset + extra,
      ),
      decoration: BoxDecoration(
        color: isQuiet ? AppColors.fill : AppColors.white,
        borderRadius: AppRadius.cardAll,
        border: isDashed || isFlat
            ? null
            : Border.all(color: color, width: width),
      ),
      child: content,
    );
    return isDashed
        ? AppDashedBorder(color: color, width: width, child: box)
        : box;
  }

  @override
  Widget build(BuildContext context) {
    final e = error;
    Widget box = e == null
        ? _box(hasError)
        : Obx(() => _box(hasError || (e.value?.isNotEmpty ?? false)));
    if (link != null) box = CompositedTransformTarget(link: link!, child: box);
    final tap = onTap ?? (isReadOnly ? _sayReadOnly : null);
    if (tap != null) {
      box = GestureDetector(
        behavior: HitTestBehavior.opaque,
        // The tap is named once, by the box's own node below.
        excludeFromSemantics: true,
        onTap: tap,
        child: box,
      );
    }
    box = Semantics(
      container: true,
      // A button inside keeps its own node; otherwise the box reads as one.
      explicitChildNodes:
          below != null || trailing.any((w) => w is AppCircleIconButton),
      label: semanticLabel,
      button: onTap != null && toggled == null ? true : null,
      enabled: isDisabled ? false : null,
      readOnly: isReadOnly || isDashed ? true : null,
      hint: isReadOnly ? FormTexts.readOnly : null,
      toggled: toggled,
      onTap: onTap,
      child: box,
    );
    if (e == null) return box;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        box,
        Obx(
          () => AnimatedSize(
            duration: AppDurations.fast,
            curve: AppCurves.out,
            alignment: Alignment.topLeft,
            child: e.value == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: AppFieldError(e.value!),
                  ),
          ),
        ),
      ],
    );
  }
}
