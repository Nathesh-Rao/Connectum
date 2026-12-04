import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/conversation/conversation.dart';
import '../../../data/voice/voice_player_service.dart';

/// A note of mine in My Work Space: the chat's own bubble, on the right. A
/// note this phone cannot open shows the same locked line as in a chat.
class WorkspaceMessage extends StatelessWidget {
  const WorkspaceMessage({
    super.key,
    required this.message,
    required this.original,
    required this.me,
    this.onRetry,
    this.onLongPress,
    this.onSetUpEncryption,
    this.onOpenUnreadable,
    this.isHighlighted = false,
    this.isSaved = false,
    this.isPinned = false,
    this.voicePlayer,
  });

  /// Plays a voice note among my notes; null draws its name only.
  final VoicePlayerService? voicePlayer;

  final Message message;
  final Message? original;
  final String me;
  final VoidCallback? onRetry;
  final VoidCallback? onLongPress;
  final VoidCallback? onSetUpEncryption;
  final VoidCallback? onOpenUnreadable;
  final bool isHighlighted;
  final bool isSaved;
  final bool isPinned;

  @override
  Widget build(BuildContext context) => MessageBubble(
    item: ChatItem.message(message),
    isDirect: false,
    isHighlighted: isHighlighted,
    isSaved: isSaved,
    isPinned: isPinned,
    original: original,
    onLongPress: onLongPress ?? () {},
    onRetry: onRetry ?? () {},
    reactions: const [],
    onReact: (_) {},
    attachmentOf: (tag) => switch (voicePlayer) {
      final player? when tag.isVoice => VoiceBubble(
        player: player,
        item: VoiceItem(
          key: tag.url,
          conversationId: SelfConversation.id,
          tag: tag,
          seconds: tag.seconds,
        ),
        isMine: true,
        sender: 'you',
      ),
      _ => _FileRow(tag: tag),
    },
    people: MentionPeople(me: me.toLowerCase()),
    onReviewKey: () {},
    onSetUpEncryption: onSetUpEncryption,
    onOpenUnreadable: onOpenUnreadable,
  );
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.tag});

  final AttachmentTag tag;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.attach_file, size: 16, color: AppColors.muted),
      const SizedBox(width: AppSpacing.xxs),
      Flexible(child: Text(tag.name, style: AppText.chatMessage)),
    ],
  );
}
