import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/tickets/tickets.dart';
import '../models/chat_info.dart';
import 'chat_info_common_groups.dart';
import 'chat_info_members.dart';

/// The info page without its screen: [data] is drawn and nothing else is
/// read, so the debug page can show every variant from sample data.
/// [onRefresh] is given only when something on the page is fetched remotely.
class ChatInfoBody extends StatelessWidget {
  const ChatInfoBody({
    super.key,
    required this.data,
    this.onOpenTicket,
    this.onRename,
    this.onAddPeople,
    this.onOpenMember,
    this.onOpenMemberPhoto,
    this.onOpenPhoto,
    this.onOpenGroup,
    this.onRefresh,
    this.pictureOf,
    this.onDisconnect,
  });

  /// Given only for a connected person: asks, then ends the connection.
  final VoidCallback? onDisconnect;

  static const avatarSize = 72.0;

  final ChatInfoData data;
  final VoidCallback? onOpenTicket;
  final VoidCallback? onRename;
  final VoidCallback? onAddPeople;
  final ValueChanged<ChatInfoMember>? onOpenMember;

  /// A member's avatar opens that person's photo.
  final ValueChanged<ChatInfoMember>? onOpenMemberPhoto;

  /// The header avatar opens the person's (or the group's) photo.
  final VoidCallback? onOpenPhoto;
  final ValueChanged<Conversation>? onOpenGroup;
  final Future<void> Function()? onRefresh;
  final String? Function(String username)? pictureOf;

  @override
  Widget build(BuildContext context) {
    final d = data;
    final ticket = d.ticket;
    final children = <Widget>[
      const SizedBox(height: AppSpacing.md),
      _Header(data: d, onOpenPhoto: onOpenPhoto),
      const SizedBox(height: AppSpacing.md),
      if (ticket != null) ...[
        Text(ticket.title, style: AppText.subtitle),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            TicketPill(
              label: '${TicketsTexts.ticketMarker} #${ticket.id}',
              icon: Icons.confirmation_number_outlined,
              tone: AppTones.slate,
            ),
            TicketStatusPill(ticket: ticket),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        TicketDetailList(rows: d.ticketRows),
      ] else ...[
        TicketDetailList(rows: d.rows),
        if (d.isTicketLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Center(child: AppSpinner()),
          ),
        if (d.hasTicketGap)
          const _Note("The ticket isn't saved on this phone yet."),
      ],
      if (d.canRename && onRename != null)
        AppListRow(
          title: 'Rename conversation',
          minHeight: AppSpacing.settingRowHeight,
          leading: const Icon(
            Icons.edit_outlined,
            size: 20,
            color: AppColors.muted,
          ),
          onTap: onRename,
        ),
      if (d.hasMembers) ...[
        const SizedBox(height: AppSpacing.md),
        if (d.members.isNotEmpty)
          ChatInfoMembers(
            members: d.members,
            hasSearch: d.hasSearch,
            onOpen: onOpenMember ?? (_) {},
            onOpenPhoto: onOpenMemberPhoto,
            onAddPeople: d.canAddPeople ? onAddPeople : null,
            pictureOf: pictureOf,
          )
        else if (d.hasMembersGap)
          const _Note("The member list isn't saved on this phone yet."),
      ],
      if (d.commonGroups.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.md),
        ChatInfoCommonGroups(
          groups: d.commonGroups,
          onOpen: onOpenGroup ?? (_) {},
        ),
      ],
      if (ticket != null && onOpenTicket != null) ...[
        const SizedBox(height: AppSpacing.md),
        AppButton.primary(label: 'Open ticket', onPressed: onOpenTicket),
      ],
      if (onDisconnect != null) ...[
        const SizedBox(height: AppSpacing.md),
        AppButton.secondary(
          label: ConnectionTexts.disconnect,
          leadingIcon: Icons.person_remove_outlined,
          isDanger: true,
          onPressed: onDisconnect,
        ),
      ],
      const SizedBox(height: AppSpacing.xl),
    ];
    final padded = SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      sliver: SliverList(delegate: SliverChildListDelegate(children)),
    );
    final refresh = onRefresh;
    if (refresh != null) {
      return AppRefresh(onRefresh: refresh, slivers: [padded]);
    }
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [padded],
    );
  }
}

/// The Hero tag of the header avatar; the viewer opened from it uses it too.
const chatInfoHeaderHeroTag = 'chat-info-header-avatar';

class _Header extends StatelessWidget {
  const _Header({required this.data, this.onOpenPhoto});

  final ChatInfoData data;
  final VoidCallback? onOpenPhoto;

  Widget _tappable(Widget avatar) {
    final open = onOpenPhoto;
    if (open == null) return avatar;
    return Semantics(
      button: true,
      label: 'Photo',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open,
        child: avatar,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Column(
      children: [
        _tappable(
          AppAvatarPhotoViewer.hero(
            onOpenPhoto == null ? null : chatInfoHeaderHeroTag,
            conversationAvatarFor(
              d.conversation,
              size: ChatInfoBody.avatarSize,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(d.title, textAlign: TextAlign.center, style: AppText.title),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          d.subtitle,
          textAlign: TextAlign.center,
          style: AppText.readable.copyWith(color: AppColors.muted),
        ),
        if (d.isEncrypted) ...[
          const SizedBox(height: AppSpacing.xs),
          const TicketPill(
            label: 'End-to-end encrypted',
            icon: Icons.lock_outline,
            tone: AppTones.green,
          ),
        ],
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    child: Text(text, style: AppText.readable.copyWith(color: AppColors.muted)),
  );
}
