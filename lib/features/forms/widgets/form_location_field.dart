import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import '../form_controller.dart';
import '../form_rules.dart';
import '../models/field_input.dart';
import 'location_card.dart';
import 'location_picker_sheet.dart';
import 'location_sheets.dart';

/// The control of a `location` field, in the form or in a grid row. An empty
/// one that starts on "here" asks for the position as soon as it is on screen.
class FormLocationField extends StatefulWidget {
  const FormLocationField({
    super.key,
    required this.controller,
    required this.input,
    this.row,
  });

  final FormController controller;
  final FieldInput input;
  final RowInput? row;

  @override
  State<FormLocationField> createState() => _FormLocationFieldState();
}

class _FormLocationFieldState extends State<FormLocationField> {
  FormController get controller => widget.controller;
  FieldInput get input => widget.input;
  RowInput? get row => widget.row;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      fireAndLog(
        'form_location_field',
        () => controller.autoLocate(
          input,
          row: row,
          explain: () async => mounted && await LocationSheets.explain(context),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final f = input.def;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Obx(() {
          final value = input.value.value;
          final isLocked = c.isLocked(f, row: row);
          return LocationCard(
            value: value,
            caption: f.caption,
            maps: c.places.maps,
            hasMap: c.hasMap.value,
            isLocked: isLocked,
            isBusy: input.isLocating.value,
            canClear: !c.isRequiredNow(f, row: row),
            canCapture: input.isNew && FormRules.startsHere(f),
            hasError: input.error.value != null,
            problem: input.locationProblem.value,
            note: input.note.value,
            onUseMine: () => _useMine(context),
            onPickOnMap: () => _pick(context),
            onChange: () => _change(context),
            onClear: () => c.setPlace(input, null, row: row),
            onOpenInMaps: c.openInMaps,
            onCopy: c.copyCoordinates,
            onSettings: c.places.locations.openSettingsFor,
          );
        }),
        Obx(() {
          final error = input.error.value;
          return error == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: AppFieldError(error),
                );
        }),
      ],
    );
  }

  Future<void> _useMine(BuildContext context) => controller.captureLocation(
    input,
    row: row,
    explain: () => LocationSheets.explain(context),
  );

  Future<void> _pick(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await LocationPickerSheet.show(
      context,
      controller.newPicker(GeoPlace.tryParse(input.value.value)),
    );
    if (picked != null) controller.setPlace(input, picked, row: row);
  }

  Future<void> _change(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final way = await LocationSheets.change(context);
    if (way == null || !context.mounted) return;
    await (way == LocationWay.mine ? _useMine(context) : _pick(context));
  }
}
