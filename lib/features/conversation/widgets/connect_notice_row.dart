import 'package:flutter/material.dart';

import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'chat_rows.dart';

/// Under a direct message the rules refused: the web's notice and, until a
/// request is out, its "Ask to connect".
class ConnectNoticeRow extends StatelessWidget {
  const ConnectNoticeRow({
    super.key,
    required this.text,
    this.onAsk,
    this.gapAbove,
  });

  final String text;
  final VoidCallback? onAsk;
  final double? gapAbove;

  @override
  Widget build(BuildContext context) {
    final ask = onAsk;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SystemRow(text: text, gapAbove: gapAbove),
        if (ask != null)
          Center(
            child: AppButton.text(
              label: ConnectionTexts.askToConnect,
              tone: AppTextButtonTone.accent,
              leadingIcon: Icons.person_add_alt_1_outlined,
              onPressed: ask,
            ),
          ),
      ],
    );
  }
}
