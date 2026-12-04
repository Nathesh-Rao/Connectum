import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import '../models/card_menu.dart';
import '../models/ticket_action_style.dart';

/// The actions of a record card as one row of round, icon-first buttons
/// (44 dp to tap, named by tooltip and for screen readers). An action the
/// server returned but switched off is dimmed and says why. Drawn from what it
/// is given.
class RecordActionRow extends StatelessWidget {
  const RecordActionRow({super.key, required this.items, required this.onTap});

  final List<CardMenuItem> items;
  final ValueChanged<CardMenuItem> onTap;

  static String labelOf(CardMenuItem item) =>
      item.why.isEmpty ? item.label : '${item.label}: ${item.why}';

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.end,
    spacing: AppSpacing.xs,
    runSpacing: AppSpacing.xs,
    children: [
      for (final item in items)
        AppCircleIconButton(
          key: ValueKey('record-row-${item.id}'),
          icon: item.icon,
          label: labelOf(item),
          tone: item.id == CardMenuItem.history
              ? AppTones.slate
              : actionStyleFor(item.label).tone,
          onPressed: item.isEnabled ? () => onTap(item) : null,
        ),
    ],
  );
}
