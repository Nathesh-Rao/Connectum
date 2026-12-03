import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import '../form_controller.dart';
import '../models/field_input.dart';
import 'form_field_row.dart';

/// A grid section: one card per row with the section's fields as its columns,
/// an icon to remove each row, and Add row under them.
class FormGridEditor extends StatelessWidget {
  const FormGridEditor({
    super.key,
    required this.controller,
    required this.grid,
  });

  final FormController controller;
  final GridInput grid;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Column(
      key: grid.key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Obx(() {
          final rows = grid.rows.toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < rows.length; i++)
                _RowCard(
                  key: ValueKey(rows[i].id),
                  controller: c,
                  grid: grid,
                  row: rows[i],
                  index: i,
                ),
            ],
          );
        }),
        Obx(() {
          final error = grid.error.value;
          return error == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: AppFieldError(error),
                );
        }),
        Obx(
          () => _AddRow(
            onTap: grid.rows.length >= FormController.maxRows
                ? null
                : () => c.addRow(grid),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }
}

/// The main action of a grid section: a full-width dashed card.
class _AddRow extends StatelessWidget {
  const _AddRow({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = onTap == null ? AppColors.disabledInk : AppColors.primary;
    return Semantics(
      container: true,
      button: true,
      enabled: onTap != null,
      label: 'Add row',
      excludeSemantics: true,
      onTap: onTap,
      child: AppDashedBorder(
        color: onTap == null ? AppColors.line : AppColors.primaryBorder,
        width: AppSpacing.formActiveBorder,
        child: Material(
          color: AppColors.white,
          borderRadius: AppRadius.cardAll,
          child: InkWell(
            onTap: onTap,
            borderRadius: AppRadius.cardAll,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.controlHeight,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.add,
                    size: AppSpacing.formTrailingIcon,
                    color: color,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      'Add row',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.fieldLabel.copyWith(color: color),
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

class _RowCard extends StatelessWidget {
  const _RowCard({
    super.key,
    required this.controller,
    required this.grid,
    required this.row,
    required this.index,
  });

  final FormController controller;
  final GridInput grid;
  final RowInput row;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sm,
        AppSpacing.xxs,
        AppSpacing.sm,
        0,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.line),
        borderRadius: AppRadius.cardAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('Row ${index + 1}', style: AppText.label),
                ),
              ),
              AppCircleIconButton(
                icon: Icons.delete_outline,
                label: 'Remove row ${index + 1}',
                tone: AppTones.red,
                onPressed: () => controller.removeRow(grid, row),
              ),
            ],
          ),
          for (final column in grid.columns)
            FormFieldRow(
              controller: controller,
              input: row.fields[column.name]!,
              row: row,
            ),
        ],
      ),
    );
  }
}
