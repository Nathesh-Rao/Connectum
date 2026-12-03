import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/features/forms/forms.dart';

/// Fields the person cannot change, as a form draws them, and the one the
/// system makes on submit.
class ReadOnlyFieldsScene extends StatelessWidget {
  const ReadOnlyFieldsScene({super.key});

  static const _fields = [
    ('Employee Code', Icons.tag, 'EMP-0005'),
    ('Employee Name', Icons.person_outline, 'Asha Rao'),
    ('Joined on', Icons.calendar_today_outlined, '3 Dec 2026'),
    ('Total', Icons.calculate_outlined, '901'),
    ('Category', Icons.category_outlined, 'Hardware'),
  ];

  static Widget _labelled(String label, Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [FormFieldLabel(label), child],
    ),
  );

  static Widget _tile(IconData icon, {bool isReadOnly = true}) => FormIconTile(
    FormFieldIcon(icon, AppTones.violet),
    isReadOnly: isReadOnly,
  );

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.white,
    child: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Text('Employee details', style: AppText.subtitle),
          const SizedBox(height: AppSpacing.md),
          for (final (label, icon, value) in _fields)
            _labelled(
              label,
              FormFieldShell(
                tile: _tile(icon),
                isReadOnly: true,
                semanticLabel: label,
                child: Text(
                  value,
                  style: AppText.input.copyWith(color: AppColors.readOnlyInk),
                ),
              ),
            ),
          _labelled(
            'Request number',
            FormFieldShell(
              tile: _tile(Icons.auto_awesome_outlined, isReadOnly: false),
              isDashed: true,
              child: Text(
                'Generated when you submit',
                style: AppText.input.copyWith(
                  color: AppColors.muted,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
