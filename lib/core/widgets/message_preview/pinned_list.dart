import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import '../app_bottom_sheet.dart';
import 'preview_row.dart';

/// All pins of a chat, newest first: a tap shows the message, the button
/// unpins. It follows changes while open and closes with the last pin.
class PinnedList extends StatelessWidget {
  const PinnedList({
    super.key,
    required this.pins,
    required this.onOpen,
    this.onUnpin,
    this.imageOf,
    this.onEmpty,
  });

  /// Reads observable state.
  final List<PinnedEntry> Function() pins;
  final void Function(String msgId) onOpen;

  /// Null when I may not unpin.
  final void Function(String msgId)? onUnpin;
  final ImageProvider? Function(PinnedEntry pin)? imageOf;
  final VoidCallback? onEmpty;

  static Future<void> show(
    BuildContext context, {
    required List<PinnedEntry> Function() pins,
    required void Function(String msgId) onOpen,
    void Function(String msgId)? onUnpin,
    ImageProvider? Function(PinnedEntry pin)? imageOf,
  }) => AppBottomSheet.show<void>(
    context,
    title: AppTexts.pinnedMessages,
    child: Builder(
      builder: (sheet) => PinnedList(
        pins: pins,
        imageOf: imageOf,
        onUnpin: onUnpin,
        onOpen: (id) {
          Navigator.of(sheet).pop();
          onOpen(id);
        },
        onEmpty: () {
          if (ModalRoute.of(sheet)?.isCurrent ?? false) {
            Navigator.of(sheet).pop();
          }
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Obx(() {
    final list = pins();
    if (list.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => onEmpty?.call());
      return const SizedBox.shrink();
    }
    final is24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in list)
          PreviewRow(
            key: ValueKey('pinned-row-${p.msgId}'),
            preview: p.preview,
            sender: p.senderName.isEmpty ? p.pinnedBy : p.senderName,
            image: imageOf?.call(p),
            when: p.ts <= 0
                ? ''
                : '${ChatTime.date(p.ts)}  ${ChatTime.time(p.ts, is24Hour: is24Hour)}',
            onTap: () => onOpen(p.msgId),
            actionIcon: onUnpin == null ? null : Icons.close,
            actionLabel: AppTexts.unpinAction,
            onAction: onUnpin == null ? null : () => onUnpin!(p.msgId),
          ),
        const SizedBox(height: AppSpacing.xs),
      ],
    );
  });
}
