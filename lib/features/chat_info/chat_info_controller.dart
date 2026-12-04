import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import 'package:connectum/features/chats/chats.dart';
import 'package:connectum/features/person_profile/person_profile.dart';
import 'package:connectum/features/tickets/tickets.dart';

import '../../core/debug/seed_ui.dart';
import '../../core/routes/app_routes.dart';
import '../../core/routes/conversation_route.dart';
import '../../data/session_store.dart';
import 'models/chat_info.dart';

/// The info page of one conversation. It reads what is already stored (the
/// conversation row and its member list) and, for a record conversation, the
/// ticket through the same short cache the chat cards use: nothing is asked
/// of the server on every open, and a pull reads the ticket again.
class ChatInfoController extends GetxController {
  ChatInfoController({
    required this.conversationId,
    required this.isEncryptedHint,
    required this.conversations,
    required this.tickets,
    required this.store,
    required this.connectivity,
    this.avatars,
    this.inbox,
    this.profiles,
    this.presence,
    this.connections,
  });

  /// My connections: a connected person's page offers Disconnect; null in
  /// tests.
  final ConnectionsRepository? connections;

  /// This is a direct chat with someone I am connected with. Reads Rx values.
  bool get canDisconnect {
    final peer = conversation?.peer;
    return peer != null && (connections?.isConnected(peer) ?? false);
  }

  /// Ends the connection (the person confirmed): the row goes at once and
  /// comes back when the server refuses.
  Future<void> disconnect() async {
    final peer = conversation?.peer;
    final people = connections;
    if (peer == null || people == null) return;
    final problem = await people.disconnect(peer);
    if (problem != null) {
      AppNotices.error(problem);
    } else {
      AppNotices.show(ConnectionTexts.disconnected(peer));
    }
  }

  final String conversationId;

  /// What the conversation screen already knows (a chat with encrypted
  /// history is encrypted even when the stored flag is not set yet).
  final bool isEncryptedHint;
  final ConversationRepository conversations;
  final TicketRepository tickets;
  final SessionStore store;
  final ConnectivityService connectivity;

  /// People's pictures for the member list; null in tests.
  final PeopleAvatars? avatars;

  /// What is known of a person (role) and what they said about themselves
  /// (status), and who is online; null in tests.
  final InboxRepository? inbox;
  final PeopleProfiles? profiles;
  final PresenceRepository? presence;

  /// A person's picture address, or null. Reads an Rx value.
  String? pictureOf(String username) => avatars?.urlOf(username);

  final isTicketLoading = false.obs;
  final hasTicketGap = false.obs;

  String get me => (store.userId ?? '').toLowerCase();

  Conversation? get conversation {
    final rows = SeedUi.isActive
        ? SeedUi.conversations()
        : conversations.conversations;
    for (final c in rows) {
      if (c.convId == conversationId) return c;
    }
    return null;
  }

  /// The ticket number of a record conversation (`rec-ticket-12`), else null.
  int? get ticketId {
    final name = ChatThread.groupName(conversationId);
    return name == null ? null : ChatThread.recordId(name);
  }

  @override
  void onInit() {
    super.onInit();
    if (ticketId != null) {
      fireAndLog('chat_info_controller', () => _readTicket());
    }
    final peer = conversation?.peer;
    if (peer != null && inbox != null) {
      fireAndLog('chat_info_controller', () => inbox!.loadCards([peer]));
    }
  }

  Future<void> _readTicket() async {
    final id = ticketId!;
    isTicketLoading.value = tickets.known(id) == null;
    await tickets.ensure(id);
    isTicketLoading.value = false;
    hasTicketGap.value = tickets.known(id) == null;
  }

  /// Pull to refresh: the ticket is read again whatever the cache says.
  Future<void> refreshTicket() async {
    final id = ticketId;
    if (id == null) return;
    try {
      await tickets.get(id);
      hasTicketGap.value = false;
    } on SocketCallError {
      hasTicketGap.value = tickets.known(id) == null;
    }
  }

  /// Reads Rx values (the conversation list, the ticket revision): call it
  /// inside an Obx. Null when the conversation is not stored.
  ChatInfoData? get data {
    final c = conversation;
    if (c == null) return null;
    final id = ticketId;
    if (id != null) tickets.stateOf(id);
    final Ticket? ticket = id == null ? null : tickets.known(id);
    final kind = ChatInfoData.kindOf(c, isTicket: ticket != null);
    final isGroupLike = kind != ChatInfoKind.personal;
    final members = isGroupLike
        ? ChatInfoMember.listOf(c, me: me, nameOf: tickets.nameOf)
        : const <ChatInfoMember>[];
    final owner = c.owner;
    return ChatInfoData(
      kind: kind,
      conversation: c,
      subtitle: ChatInfoData.subtitleOf(c, kind, ticket: ticket, ticketId: id),
      isEncrypted: isEncryptedHint || c.isEncrypted,
      rows: switch (kind) {
        ChatInfoKind.personal => _personRows(c.peer ?? ''),
        ChatInfoKind.ticket => const [],
        _ => [
          TicketDetailRow.of('Type', ChatInfoData.typeLabelOf(c, kind)),
          if (owner.isNotEmpty)
            TicketDetailRow.of(
              'Owner',
              owner.toLowerCase() == me ? 'You' : tickets.nameOf(owner),
            ),
        ],
      },
      members: members,
      hasMembersGap: isGroupLike && c.kind == 'group' && c.members.isEmpty,
      ticket: kind == ChatInfoKind.ticket ? ticket : null,
      ticketRows: kind == ChatInfoKind.ticket && ticket != null
          ? ticketSummaryRows(
              ticket,
              assignedTo: tickets.isMe(ticket.withWhom)
                  ? 'You'
                  : tickets.nameOf(ticket.withWhom),
            )
          : const [],
      isTicketLoading: id != null && ticket == null && isTicketLoading.value,
      hasTicketGap: id != null && ticket == null && hasTicketGap.value,
      photo: kind == ChatInfoKind.personal
          ? (c.avatar ?? pictureOf(c.peer ?? ''))
          : null,
      commonGroups: kind == ChatInfoKind.personal
          ? ChatInfoData.commonGroupsOf(
              conversations.conversations,
              me: me,
              peer: c.peer ?? '',
            )
          : const [],
      canRename: c.canRename && id != null,
      canAddPeople:
          c.kind == 'group' &&
          owner.toLowerCase() == me &&
          store.userId != null,
    );
  }

  /// Only what the app really holds about the person: the username, the role
  /// (`people.cards`), the status they wrote and, while they are online, that.
  /// Nothing else exists in the data (no email, phone, organisation or last
  /// seen), and an empty value adds no row. Reads Rx values.
  List<TicketDetailRow> _personRows(String peer) {
    if (peer.isEmpty) return const [];
    inbox?.cardRevision.value;
    final card = inbox?.cardOf(peer);
    final role = card == null
        ? ''
        : card.designation.isNotEmpty
        ? card.designation
        : card.role;
    final status = profiles?.statusOf(peer)?.trim() ?? '';
    final isOnline = presence?.dotFor(peer) == PresenceDot.online;
    return [
      TicketDetailRow(
        icon: Icons.alternate_email,
        label: 'Username',
        value: peer,
        isCopyable: true,
      ),
      if (role.isNotEmpty)
        TicketDetailRow(
          icon: Icons.badge_outlined,
          label: 'Role',
          value: role,
          isCopyable: true,
        ),
      if (status.isNotEmpty)
        TicketDetailRow(
          icon: Icons.chat_bubble_outline,
          label: 'About',
          value: status,
          isCopyable: true,
        ),
      if (isOnline)
        const TicketDetailRow(
          icon: Icons.circle_outlined,
          label: 'Status',
          value: 'Online',
        ),
    ];
  }

  /// A group in common opens that chat.
  void openGroup(Conversation group) => ConversationRoute.open(group.convId);

  RecordRenameController? get renamer {
    final c = conversation;
    if (c == null) return null;
    return RecordRenameController(
      onRename: (name) => conversations.renameRecord(c, name),
      isOffline: () => connectivity.state.value == AppConnectivity.offline,
    );
  }

  void openTicket() {
    final id = ticketId;
    if (id != null) Get.toNamed(AppRoutes.ticketOf(id));
  }

  void addPeople() => Get.toNamed(
    AppRoutes.newGroup,
    arguments: ConversationRepository.targetOf(conversationId),
  );

  /// A member's avatar: their read-only profile, or my own for me.
  void openMemberProfile(ChatInfoMember member) {
    if (member.isMe) {
      Get.toNamed(AppRoutes.profile);
      return;
    }
    PersonRoute.open(PersonCard(username: member.user, name: member.name));
  }

  /// A person's own chat. Nothing for me.
  void openMember(ChatInfoMember member) {
    if (member.isMe) return;
    ConversationRoute.open('dm:${member.user.toLowerCase()}');
  }
}
