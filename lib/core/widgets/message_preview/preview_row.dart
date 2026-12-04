import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import '../app_button.dart';
import 'preview_tile.dart';

/// A row of the pinned and saved lists: the preview's tile, who wrote it (in
/// their colour) and when, the line, and one button at the end.
class PreviewRow extends StatelessWidget {
  const PreviewRow({
    super.key,
    required this.preview,
    required this.sender,
    required this.onTap,
    this.when = '',
    this.where = '',
    this.image,
    this.actionIcon,
    this.actionLabel = '',
    this.onAction,
  });

  final MessagePreview preview;
  final String sender;
  final String when;

  /// "in <chat>", in the saved list.
  final String where;
  final ImageProvider? image;
  final VoidCallback? onTap;
  final IconData? actionIcon;
  final String actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final person = ChatPalette.forSender(sender);
    final meta = AppText.rowCaption;
    return Container(
      constraints: const BoxConstraints(minHeight: AppSpacing.settingRowHeight),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.cardLine)),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: ChatPaletteScope(
                  palette: person,
                  child: Row(
                    children: [
                      PreviewTile(preview: preview, image: image),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      text: sender,
                                      style: AppText.label.copyWith(
                                        color: person.strong,
                                      ),
                                      children: [
                                        if (where.isNotEmpty)
                                          TextSpan(
                                            text: ' $where',
                                            style: meta,
                                          ),
                                      ],
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            PreviewLine(preview: preview),
                            if (when.isNotEmpty)
                              Text(
                                when,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: meta,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (actionIcon != null)
            AppButton.icon(
              icon: actionIcon!,
              semanticLabel: actionLabel,
              onPressed: onAction,
            ),
        ],
      ),
    );
  }
}
