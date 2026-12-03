import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/features/forms/forms.dart';
import '../data/studio_forms_sheet.dart';
import '../studio_scope_binding.dart';

/// The forms sheet over a dimmed screen, as it opens or with a search typed.
class FormsSheetScene extends StatelessWidget {
  const FormsSheetScene({super.key, this.query = ''});

  final String query;

  @override
  Widget build(BuildContext context) => StudioScope<FormsPickerController>(
    tag: 'forms_sheet_$query',
    create: StudioFormsSheet.controller,
    afterPut: (c) {
      c.queryField.text = query;
      c.query.value = query;
    },
    builder: (context, c) => ColoredBox(
      color: AppColors.sheetBackdrop,
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: FractionallySizedBox(
            heightFactor: 0.92,
            alignment: Alignment.bottomCenter,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Material(
                color: AppColors.white,
                clipBehavior: Clip.antiAlias,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppRadius.formsSheet),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AppSheetHandle(width: AppSpacing.formsHandleWidth),
                    Flexible(child: FormsPickerSheet(controller: c)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
