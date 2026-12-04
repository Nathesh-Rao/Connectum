import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/features/chats/chats_controller.dart';
import 'package:connectum/features/chats/chats_view.dart';
import 'package:connectum/features/conversation/chat_approvals.dart';
import 'package:connectum/features/conversation/conversation.dart';
import 'package:connectum/features/conversation/widgets/chat_approval_card.dart';
import 'package:connectum/features/home_shell/home_tab.dart';
import 'package:connectum/features/workspace/models/requests_notice.dart';
import 'package:connectum/features/workspace/widgets/requests_banner.dart';
import '../data/studio_chats.dart';
import '../data/studio_clock.dart';
import '../data/studio_fakes.dart';
import '../data/studio_feed.dart';
import '../studio_scope_binding.dart';
import '../widgets/studio_home.dart';

/// Connection requests seen by Maya: waiting, approved and declined.
List<Approval> _requests({required String waitingFrom}) => [
  Approval(
    id: 41,
    type: 'associate',
    from: waitingFrom,
    fromUser: waitingFrom,
    fromName: 'Priya Raman',
    subject: 'maya',
    subjectName: 'Maya Chen',
    direction: Approval.incoming,
    canRespond: true,
    createdTs: StudioClock.at(9, 10),
  ),
  Approval(
    id: 38,
    type: 'associate',
    status: Approval.accepted,
    from: 'maya',
    fromUser: 'maya',
    fromName: 'Maya Chen',
    subject: 'daniel',
    subjectName: 'Daniel Okafor',
    createdTs: StudioClock.at(11, 0, daysAgo: 1),
    resolvedTs: StudioClock.at(11, 30, daysAgo: 1),
    resolvedBy: 'daniel',
    resolvedByName: 'Daniel Okafor',
  ),
  Approval(
    id: 35,
    type: 'associate',
    status: Approval.rejected,
    from: 'hana',
    fromUser: 'hana',
    fromName: 'Hana Sato',
    subject: 'maya',
    subjectName: 'Maya Chen',
    createdTs: StudioClock.at(15, 0, daysAgo: 2),
    resolvedTs: StudioClock.at(15, 20, daysAgo: 2),
    resolvedBy: 'maya',
    resolvedByName: 'Maya Chen',
  ),
];

ChatApprovals _cards({String peer = '', bool isWorkspace = false}) {
  final store = StudioStore();
  final socket = StudioSocket(store, StudioConnectivity());
  final repo = ApprovalRepository(
    socket,
    store,
    StudioFeed(socket, store, const []),
  )..all.assignAll(_requests(waitingFrom: 'priya'));
  return ChatApprovals(
    approvals: repo,
    peer: peer,
    isWorkspace: isWorkspace,
    me: () => 'maya',
    nameOf: (u) => u,
    pictureOf: (_) => null,
    isOnline: () => true,
  );
}

class _Screen extends StatelessWidget {
  const _Screen({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AppScaffold(
    isScrollable: false,
    padding: EdgeInsets.zero,
    body: Column(
      children: [
        ConversationHeader(
          title: title,
          status: null,
          avatar: AppAvatar(name: title),
          onBack: () {},
          trailing: const [],
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            children: children,
          ),
        ),
      ],
    ),
  );
}

/// Requests as cards in My Work Space, under the banner.
class ConnectionRequestWorkspaceScene extends StatelessWidget {
  const ConnectionRequestWorkspaceScene({super.key});

  @override
  Widget build(BuildContext context) {
    final chat = _cards(isWorkspace: true);
    return _Screen(
      title: 'My Work Space',
      children: [
        RequestsBanner(
          notice: RequestsNotice.of(chat.approvals.all)!,
          onReview: () {},
        ),
        for (final a in chat.cards)
          ChatApprovalCard(approvals: chat, request: a, isOffline: () => false),
      ],
    );
  }
}

/// A direct chat with a waiting request, then the refused-message line.
class ConnectionRequestChatScene extends StatelessWidget {
  const ConnectionRequestChatScene({super.key});

  @override
  Widget build(BuildContext context) {
    final chat = _cards(peer: 'priya');
    return _Screen(
      title: 'Priya Raman',
      children: [
        for (final a in chat.cards)
          ChatApprovalCard(approvals: chat, request: a, isOffline: () => false),
        const SizedBox(height: AppSpacing.lg),
        ConnectNoticeRow(
          text: "You can't message this person yet.",
          onAsk: () {},
        ),
      ],
    );
  }
}

/// The chat list with a waiting form's row and connections with no chat yet.
class ChatListWithRequestsScene extends StatelessWidget {
  const ChatListWithRequestsScene({super.key});

  static List<Conversation> _rows() {
    final sample = StudioChatsRig.sample();
    return [
      sample.first.withWaitingApproval(
        text: 'Leave request waiting for your approval',
        count: 2,
      ),
      ...sample.skip(1),
      const Conversation(
        convId: 'dm:liam',
        kind: 'dm',
        title: 'Liam Brooks',
        lastText: 'Finance manager',
        lastKind: Conversation.kConnection,
      ),
      const Conversation(
        convId: 'dm:sofia',
        kind: 'dm',
        title: 'Sofia Rossi',
        lastText: 'Tap to chat in workspace',
        lastKind: Conversation.kConnection,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => StudioScope<ChatsController>(
    create: () => StudioChatsRig.create(rows: _rows()).controller,
    builder: (context, _) =>
        const StudioHome(tab: HomeTab.chats, child: ChatsView()),
  );
}
