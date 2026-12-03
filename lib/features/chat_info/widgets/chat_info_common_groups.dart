import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';

/// "Groups in common (N)": one row per group both people are in, with its
/// avatar, name and member count; a tap opens that chat. Only the groups
/// stored on this phone are known.
class ChatInfoCommonGroups extends StatelessWidget {
  const ChatInfoCommonGroups({
    super.key,
    required this.groups,
    required this.onOpen,
  });

  final List<Conversation> groups;
  final ValueChanged<Conversation> onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Groups in common (${groups.length})', style: AppText.subtitle),
        const SizedBox(height: AppSpacing.xxs),
        for (var i = 0; i < groups.length; i++)
          _GroupRow(
            group: groups[i],
            hasDivider: i > 0,
            onTap: () => onOpen(groups[i]),
          ),
      ],
    );
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow({
    required this.group,
    required this.hasDivider,
    required this.onTap,
  });

  final Conversation group;
  final bool hasDivider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final count = group.memberCount > 0
        ? group.memberCount
        : group.members.length;
    return Semantics(
      button: true,
      label: '${group.title}, $count members',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          decoration: BoxDecoration(
            border: hasDivider
                ? const Border(top: BorderSide(color: AppColors.line))
                : null,
          ),
          child: Row(
            children: [
              conversationAvatarFor(group, size: AppSpacing.avatarSmall),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.readableStrong,
                    ),
                    if (count > 0)
                      Text(
                        '$count members',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
