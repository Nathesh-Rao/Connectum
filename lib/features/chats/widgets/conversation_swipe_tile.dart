import 'package:flutter/material.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import '../chats_controller.dart';
import 'conversation_tile.dart';
import 'record_rename_sheet.dart';

/// A conversation row with its quick actions behind its end: pin, mute, and
/// rename for a record conversation I saved the record of.
class ConversationSwipeTile extends StatelessWidget {
  const ConversationSwipeTile({
    super.key,
    required this.swipeId,
    required this.conversation,
    required this.controller,
    required this.onTap,
    this.anchorKey,
  });

  final String swipeId;
  final Conversation conversation;
  final ChatsController controller;
  final VoidCallback onTap;
  final Key? anchorKey;

  /// Pin and mute are kept on the server: a problem is told in plain words.
  void _change(Future<String?> Function() action) =>
      fireAndLog('conversation_swipe_tile', () async {
        final problem = await action();
        if (problem != null) AppNotices.info(problem);
      });

  @override
  Widget build(BuildContext context) {
    final c = conversation;
    // A connection with no chat yet has nothing to pin or mute.
    if (c.isConnectionOnly) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
        child: ConversationTile(
          conversation: c,
          controller: controller,
          onTap: onTap,
          hasDivider: false,
        ),
      );
    }
    final navigator = Navigator.of(context);
    return AppSwipeTile(
      id: swipeId,
      controller: controller.swipe,
      inset: AppSpacing.page,
      anchorKey: anchorKey,
      actions: [
        AppSwipeAction(
          icon: c.isPinned ? Icons.push_pin_outlined : Icons.push_pin,
          label: c.isPinned ? 'Unpin' : 'Pin',
          onTap: () => _change(() => controller.togglePin(c)),
        ),
        AppSwipeAction(
          icon: c.isMuted ? Icons.volume_up_outlined : Icons.volume_off,
          label: c.isMuted ? 'Unmute' : 'Mute',
          onTap: () => _change(() => controller.toggleMute(c)),
        ),
        if (c.canRename)
          AppSwipeAction(
            icon: Icons.edit_outlined,
            label: 'Rename',
            onTap: () =>
                RecordRenameSheet.show(navigator.context, controller, c),
          ),
      ],
      child: ConversationTile(
        conversation: c,
        controller: controller,
        onTap: onTap,
        hasDivider: false,
      ),
    );
  }
}
