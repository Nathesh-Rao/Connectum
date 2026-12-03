import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/core/log/log.dart';
import '../form_controller.dart';
import '../form_field_icons.dart';
import '../form_rules.dart';
import '../models/field_input.dart';
import '../form_formats.dart';
import 'barcode_scanner_sheet.dart';
import 'form_choice_menu.dart';
import 'form_field_boundary.dart';
import 'form_field_shell.dart';
import 'form_file_field.dart';
import 'form_location_field.dart';
import 'form_payment_field.dart';
import 'form_slot_field.dart';

/// One field: its label (with a red star when required), the control
/// for its type, and its error under it. Shown only while its condition holds.
class FormFieldRow extends StatelessWidget {
  const FormFieldRow({
    super.key,
    required this.controller,
    required this.input,
    this.row,
  });

  final FormController controller;
  final FieldInput input;
  final RowInput? row;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final f = input.def;
    if (f.isNeverDrawn) return const SizedBox.shrink();
    // A field with no condition always shows and watches nothing.
    return FormFieldBoundary(
      id: f.name,
      type: f.type,
      child: !c.hasCondition(f) && !c.watchesRequired(f)
          ? _field(context)
          : Obx(
              () => c.isVisible(f, row: row)
                  ? _field(context)
                  : const SizedBox.shrink(),
            ),
    );
  }

  Widget _field(BuildContext context) {
    final f = input.def;
    return Padding(
      key: input.key,
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FormFieldLabel(
            f.caption,
            isRequired: controller.isRequiredNow(f, row: row),
          ),
          _control(context),
          Obx(
            () => input.isStaleChoices.value
                ? Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xxs),
                    child: Text(
                      'May be out of date',
                      style: AppText.caption.copyWith(color: AppColors.muted),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _control(BuildContext context) {
    final f = input.def;
    if (!FormRules.isSupported(f) && !f.hasCalc) {
      final held = FormEntry.display(input.value.value);
      return FormFieldShell(
        tile: _tile(isReadOnly: true),
        error: input.error,
        isReadOnly: true,
        semanticLabel: f.caption,
        child: Text(
          held.isEmpty ? 'Supported in the next update' : held,
          style: held.isEmpty
              ? AppText.input.copyWith(color: AppColors.muted)
              : _readOnlyStyle,
        ),
      );
    }
    // It draws its own locked and unlocked looks.
    if (f.type == 'location') {
      return FormLocationField(controller: controller, input: input, row: row);
    }
    // A field with a switch that unlocks it changes between the two.
    if (controller.watchesLock(f, row: row)) {
      return Obx(
        () => controller.isLocked(f) ? _readOnly() : _editable(context),
      );
    }
    return controller.isLocked(f, row: row) ? _readOnly() : _editable(context);
  }

  Widget _tile({AppTone? dot, bool isReadOnly = false}) => FormIconTile(
    FormFieldIcons.of(input.def),
    dot: dot,
    isReadOnly: isReadOnly,
  );

  Widget _readOnly() {
    final f = input.def;
    final isRanked = !f.isMulti && FormFieldIcons.isRanked(f);
    return Obx(() {
      final text = _shown(input.value.value);
      return FormFieldShell(
        tile: _tile(
          dot: isRanked && text.isNotEmpty
              ? FormFieldIcons.dotTone(text)
              : null,
          isReadOnly: true,
        ),
        error: input.error,
        isReadOnly: true,
        semanticLabel: f.caption,
        child: _valueText(text),
      );
    });
  }

  /// A value filled from another answer: dashed while it waits, then read
  /// only.
  Widget _filled() => Obx(
    () => idText(input.value.value).isEmpty
        ? _made('Filled in automatically', error: input.error)
        : _readOnly(),
  );

  /// A value the system puts in: dashed, with words for it until it is there.
  Widget _made(String waiting, {RxnString? error}) => FormFieldShell(
    tile: _tile(),
    error: error,
    isDashed: true,
    semanticLabel: input.def.caption,
    child: Obx(() {
      final held = idText(input.value.value);
      return Text(
        held.isEmpty ? waiting : held,
        style: held.isEmpty ? _waitingStyle : _madeStyle,
      );
    }),
  );

  Widget _editable(BuildContext context) {
    final f = input.def;
    return switch (f.type) {
      'autogenerate' => _made('Generated when you submit'),
      'fill' => _filled(),
      'toggle' => _toggle(),
      'date' => _picker(
        icon: Icons.calendar_today_outlined,
        hint: 'Pick a date',
        onTap: () => _pickDate(context),
      ),
      'time' => _picker(
        icon: Icons.schedule,
        hint: 'Pick a time',
        onTap: () => _pickTime(context),
      ),
      'list' => _list(context),
      'selection' =>
        FormRules.askedSource(f) != null
            ? _list(context)
            : _typed(helper: 'Type the value.'),
      'barcode' => _typed(
        suffix: AppCircleIconButton(
          icon: Icons.qr_code_scanner,
          label: 'Scan a code',
          onPressed: () => _scan(context),
        ),
      ),
      'payment' => FormPaymentField(
        controller: controller,
        input: input,
        row: row,
      ),
      'file' => FormFileField(controller: controller, input: input),
      'slot' => FormSlotField(controller: controller, input: input, row: row),
      _ => _typed(),
    };
  }

  /// The text shown for a held value that is not plain text.
  String _mapShown(Map v) {
    final f = input.def;
    if (f.type == 'payment') {
      final currency = idText(f.raw['currency']);
      return [
        if (idText(v['amount']).isNotEmpty)
          '$currency ${idText(v['amount'])}'.trim(),
        if (idText(v['status']) == 'paid') 'Paid' else 'Pay later',
        if (idText(v['method']).isNotEmpty) idText(v['method']),
      ].join(' · ');
    }
    return FormEntry.display(v);
  }

  /// A held value as the person reads it: dates in the form's format, a
  /// list's choice by its label.
  String _shown(Object? v) {
    final f = input.def;
    if (v is Map) return _mapShown(v);
    if (f.type == 'file' && v is List) {
      return v.length == 1 ? '1 file' : '${v.length} files';
    }
    if (v is List) {
      return v.map((e) => input.labelOf(idText(e))).join(', ');
    }
    final text = idText(v);
    if (f.type == 'date') {
      return FormDates.show(text, isMonthFirst: controller.isMonthFirst);
    }
    if (f.type == 'list' || f.type == 'selection') return input.labelOf(text);
    return text;
  }

  Widget _toggle() => Obx(() {
    final isOn = input.value.value == 'Yes';
    return FormFieldShell(
      tile: _tile(),
      error: input.error,
      toggled: isOn,
      semanticLabel: input.def.caption,
      onTap: () => controller.setValue(input, isOn ? 'No' : 'Yes', row: row),
      trailing: [
        ExcludeSemantics(
          child: IgnorePointer(
            child: AppSwitch(value: isOn, onChanged: (_) {}),
          ),
        ),
      ],
      child: Text(isOn ? 'Yes' : 'No', style: AppText.input),
    );
  });

  static final _readOnlyStyle = AppText.input.copyWith(
    color: AppColors.readOnlyInk,
  );

  static final _madeStyle = _readOnlyStyle.copyWith(
    fontWeight: FontWeight.w600,
  );

  static final _waitingStyle = AppText.input.copyWith(
    color: AppColors.muted,
    fontStyle: FontStyle.italic,
  );

  Widget _valueText(String text) =>
      Text(text.isEmpty ? '-' : text, style: _readOnlyStyle);

  Widget _typed({String? hint, String? helper, Widget? suffix}) {
    final c = controller;
    final f = input.def;
    final isMultiline = f.type == 'text' && f.isMultiline;
    final length = FormFormats.maxLength(f);
    return Obx(() {
      // Counting code points is only done near the limit.
      final value = input.value.value;
      final units = value is String ? value.length : 0;
      final typed = length != null && units >= FormFormats.counterFrom(length)
          ? FormFormats.charCount(value as String)
          : units;
      final waiting = input.waitingFor.toList();
      final shownHelper =
          input.note.value ??
          (waiting.isNotEmpty
              ? 'Fills in after you choose ${waiting.join(', ')}'
              : length != null && typed >= FormFormats.counterFrom(length)
              ? '$typed / $length'
              : helper);
      return AppTextField(
        tile: _tile(),
        borderRadius: AppRadius.cardAll,
        horizontalPadding: AppSpacing.formPaddingX,
        focusBorderColor: AppColors.primaryBright,
        activeBorderWidth: AppSpacing.formActiveBorder,
        hasErrorIcon: true,
        semanticLabel: c.isRequiredNow(f, row: row)
            ? '${f.caption}, required'
            : f.caption,
        controller: input.text,
        focusNode: input.focus,
        hint: hint,
        keyboardType: FormFormats.keyboard(f),
        inputFormatters: [
          ...FormFormats.formatters(f),
          if (length != null) CodePointLimiter(length),
        ],
        textCapitalization: FormFormats.capitalization(f),
        autocorrect: FormFormats.hasSuggestions(f),
        minLines: isMultiline ? 3 : 1,
        maxLines: isMultiline ? 8 : 1,
        errorText: input.error.value,
        helperText: shownHelper,
        suffix: suffix,
        textInputAction: isMultiline
            ? TextInputAction.newline
            : identical(c.lastTyped, input)
            ? TextInputAction.done
            : TextInputAction.next,
        onChanged: (v) => c.setValue(input, v, row: row),
      );
    });
  }

  Future<void> _scan(BuildContext context) async {
    final code = await BarcodeScannerSheet.show(
      context,
      title: input.def.caption,
    );
    if (code == null) return;
    input.text.text = code;
    controller.setValue(input, code, row: row);
  }

  Widget _picker({
    required IconData icon,
    required String hint,
    required VoidCallback onTap,
  }) {
    return Obx(() {
      final text = _shown(input.value.value);
      return FormFieldShell(
        tile: _tile(),
        error: input.error,
        semanticLabel: input.def.caption,
        onTap: onTap,
        trailing: [FormTrailingIcon(icon)],
        child: Text(
          text.isEmpty ? hint : text,
          style: AppText.input.copyWith(
            color: text.isEmpty ? AppColors.muted : AppColors.ink,
          ),
        ),
      );
    });
  }

  /// A dropdown. It opens only on a list that is in and has something in it;
  /// otherwise it is disabled and says why. A held value stays readable.
  Widget _list(BuildContext context) {
    final c = controller;
    final f = input.def;
    final isRanked = FormFieldIcons.isRanked(f);
    return Obx(() {
      final phase = input.phase.value;
      final choices = c.shownChoices(input, row: row);
      final value = input.value.value;
      final selected = value is List
          ? [for (final e in value) idText(e)]
          : idText(value).isEmpty
          ? <String>[]
          : [idText(value)];
      final waiting = c.waitingNamesOf(input, row: row);
      final isAsked = FormRules.askedSource(f) != null;
      final failure = input.choicesError.value;
      final isFailed = phase == OptionsPhase.error && waiting.isEmpty;
      if (isFailed && f.raw['allowTyping'] == true && !f.isMulti) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _typed(helper: 'You can type it instead.'),
            _failure(failure),
          ],
        );
      }
      final isSearched =
          input.isTruncated.value && input.request?.isQuery == true;
      final isEmpty =
          phase == OptionsPhase.ready &&
          choices != null &&
          choices.isEmpty &&
          !isSearched;
      final isLoading = waiting.isEmpty && phase == OptionsPhase.loading;
      final status = waiting.isNotEmpty
          ? 'Choose ${waiting.join(', ')} first'
          : isLoading
          ? 'Loading...'
          : isFailed
          ? (c.isConnectNeeded ? 'Connect to choose' : 'Not loaded')
          : isEmpty
          ? 'No options'
          : null;
      final labels = [for (final s in selected) input.labelOf(s, choices)];
      final text = labels.join(', ');
      final isUsable =
          waiting.isEmpty && phase == OptionsPhase.ready && !isEmpty;
      final canRetry = isFailed && !c.isConnectNeeded;
      final note = text.isNotEmpty && status != null && !isFailed
          ? status
          : !isAsked || !input.isTruncated.value || isSearched
          ? null
          : 'Only the first ${choices?.length ?? 0} are listed.';
      final menu = FormChoiceMenu(
        choices: choices ?? const [],
        selected: selected,
        isMulti: f.isMulti,
        dotOf: isRanked ? FormFieldIcons.dotTone : null,
        search: isSearched
            ? (query, offset) => c.searchChoices(input, query, offset)
            : null,
        onChosen: (choice) => c.remember(input, choice),
        onDone: (picked) => c.setValue(
          input,
          f.isMulti ? picked : (picked.isEmpty ? null : picked.first),
          row: row,
        ),
        builder: (link, boxKey, open, isOpen) => FormFieldShell(
          tile: _tile(
            dot: isRanked && !f.isMulti && text.isNotEmpty
                ? FormFieldIcons.dotTone(text)
                : null,
          ),
          error: input.error,
          link: link,
          boxKey: boxKey,
          isDisabled: !isUsable,
          isFocused: isOpen,
          semanticLabel: f.caption,
          onTap: isUsable ? open : null,
          trailing: [
            if (isLoading)
              const SizedBox.square(
                dimension: AppSpacing.formTrailingIcon,
                child: Center(child: AppSpinner(size: AppSpinnerSize.xs)),
              )
            else if (canRetry)
              AppCircleIconButton(
                icon: Icons.refresh,
                label: 'Retry',
                onPressed: _retry,
              )
            else
              const FormTrailingIcon(Icons.keyboard_arrow_down),
          ],
          child: f.isMulti && labels.isNotEmpty
              ? _chips(labels)
              : Text(
                  text.isNotEmpty
                      ? text
                      : status ??
                            (f.isMulti ? 'Pick one or more' : 'Select...'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.input.copyWith(
                    color: text.isEmpty ? AppColors.muted : AppColors.ink,
                  ),
                ),
        ),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          menu,
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xxs),
              child: Text(
                note,
                style: AppText.caption.copyWith(color: AppColors.muted),
              ),
            ),
          if (canRetry)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xxs),
              child: AppFieldError(failure ?? _notLoaded),
            ),
        ],
      );
    });
  }

  /// The picked choices of a list that takes several.
  Widget _chips(List<String> labels) => Wrap(
    spacing: AppSpacing.xxs,
    runSpacing: AppSpacing.xxs,
    children: [
      for (final label in labels)
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.xxs,
          ),
          decoration: const BoxDecoration(
            color: AppColors.primaryTint,
            borderRadius: AppRadius.pillAll,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.readable.copyWith(color: AppColors.primaryStrong),
          ),
        ),
    ],
  );

  static const _notLoaded = "Couldn't load the choices.";

  void _retry() => FormRules.askedSource(input.def) != null
      ? controller.retrySelection(input, row: row)
      : fireAndLog('form_field_row', () => controller.retryChoices(input));

  /// Why the list is not there, and Retry: under a box that is typed into.
  Widget _failure(String? message) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.xxs),
    child: Row(
      children: [
        Expanded(child: AppFieldError(message ?? _notLoaded)),
        const SizedBox(width: AppSpacing.xs),
        AppCircleIconButton(
          icon: Icons.refresh,
          label: 'Retry',
          onPressed: _retry,
        ),
      ],
    ),
  );

  Future<void> _pickDate(BuildContext context) async {
    final f = input.def;
    final current = DateTime.tryParse(idText(input.value.value));
    final min = DateTime.tryParse(f.minText) ?? DateTime(1900);
    final max = DateTime.tryParse(f.maxText) ?? DateTime(2100);
    var start = current ?? DateTime.now();
    if (start.isBefore(min)) start = min;
    if (start.isAfter(max)) start = max;
    final picked = await showDatePicker(
      context: context,
      initialDate: start,
      firstDate: min,
      lastDate: max,
    );
    if (picked == null) return;
    controller.setValue(
      input,
      row: row,
      '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}',
    );
  }

  Future<void> _pickTime(BuildContext context) async {
    final parts = idText(input.value.value).split(':');
    final start = parts.length >= 2
        ? TimeOfDay(
            hour: int.tryParse(parts[0]) ?? 0,
            minute: int.tryParse(parts[1]) ?? 0,
          )
        : TimeOfDay.now();
    final picked = await showTimePicker(context: context, initialTime: start);
    if (picked == null) return;
    controller.setValue(
      input,
      row: row,
      '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}',
    );
  }
}
