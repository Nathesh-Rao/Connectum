import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/socket/socket.dart';
import 'package:connectum/features/forms/forms.dart';
import 'package:connectum/core/log/log.dart';
import 'package:connectum/features/tickets/tickets.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/routes/app_routes.dart';
import '../../core/routes/leave_to_home.dart';
import 'conversation_tour.dart';
import 'conversation_controller.dart';
import 'models/chat_item.dart';
import 'models/chat_names.dart';
import 'widgets/connect_notice_row.dart';
import 'widgets/attachment_grid.dart';
import 'widgets/attachment_view.dart';
import 'widgets/bubble_shape.dart';
import 'widgets/chat_approval_card.dart';
import 'widgets/chat_rows.dart';
import 'widgets/chat_thread_list.dart';
import 'widgets/conversation_composer.dart';
import 'widgets/conversation_sample_row.dart';
import 'widgets/conversation_header.dart';
import 'widgets/conversation_selection.dart';
import 'widgets/device_limit_banner.dart';
import 'widgets/e2e_notice.dart';
import 'widgets/e2e_sheets.dart';
import 'widgets/key_change_sheet.dart';
import 'widgets/message_bubble.dart';
import 'widgets/message_status_mark.dart';
import 'widgets/reaction_chips.dart';
import 'widgets/scroll_to_latest_button.dart';
import 'widgets/typing_dots.dart';

/// The conversation screen. It takes its id from its own route and uses the
/// controller put under that id, so two conversations can be open at once.
class ConversationView extends GetView<ConversationController> {
  const ConversationView({super.key, required this.conversationId});

  final String conversationId;

  @override
  String? get tag => conversationId;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    AppStateImage.precache(context, const [
      AppStateImageKind.emptyChats,
      AppStateImageKind.locked,
    ], size: AppSpacing.stateImageSmall);
    return AppScaffold(
      isScrollable: false,
      padding: EdgeInsets.zero,
      body: Obx(() {
        // A home reload takes this screen down first, then closes its
        // controller: nothing below may be mounted by then.
        if (c.isRetired.value) return const SizedBox.shrink();
        return PopScope(
          canPop:
              !c.selection.isActive &&
              !c.isTourActive &&
              LeaveToHome.hasScreenBelow(context),
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (c.isTourActive) {
              c.cancelTour();
            } else if (c.selection.isActive) {
              c.selection.clear();
            } else {
              LeaveToHome.leave(context);
            }
          },
          child: Column(
            children: [
              SelectionHeaderSwitcher(
                isSelecting:
                    c.selection.isActive ||
                    (c.tour?.demo.selection.isActive ?? false),
                selectionBar: KeyedSubtree(
                  key: c.tour?.selectionBarKey,
                  child: _selectionBar(c),
                ),
                header: KeyedSubtree(
                  key: c.tour?.headerKey,
                  child: Obx(() {
                    // The sample data has no Rx behind the title; the loaded flag
                    // keeps this Obx observing something.
                    final isReady = c.isLoaded.value;
                    final conv = c.avatarConversation;
                    return ConversationHeader(
                      title: c.title,
                      status: isReady ? c.status : null,
                      avatar: conversationAvatarFor(
                        conv,
                        presence: c.presenceDot,
                        mood: c.mood,
                        learned: c.isDirect ? c.pictureOf(c.target) : null,
                      ),
                      isEncrypted: c.isLocked.value || c.isBlocked.value,
                      onInfoTap: () => Get.toNamed(
                        AppRoutes.chatInfoOf(c.conversationId),
                        arguments: c.isLocked.value || c.isBlocked.value,
                      ),
                      onAvatarTap: c.personUsername == null
                          ? null
                          : c.openPersonProfile,
                      onBack: () => LeaveToHome.leave(context),
                    );
                  }),
                ),
              ),
              const AppOfflineBar(),
              Obx(
                () => c.isDeviceLimit.value
                    ? DeviceLimitBanner(onTap: c.openDeviceLimit)
                    : const SizedBox.shrink(),
              ),
              Expanded(
                child: ChatPaletteScope(
                  palette: c.palette,
                  child: ColoredBox(
                    color: c.palette.background,
                    child: Column(
                      children: [
                        _PinnedBar(controller: c),
                        Expanded(
                          child: KeyedSubtree(
                            key: c.tour?.areaKey,
                            child: _MessageArea(controller: c),
                          ),
                        ),
                        Obx(() {
                          final label = c.typingLabel;
                          return AnimatedSize(
                            duration: AppDurations.fast,
                            curve: AppCurves.out,
                            alignment: Alignment.topLeft,
                            child: label == null
                                ? const SizedBox(width: double.infinity)
                                : Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      AppSpacing.lg,
                                      AppSpacing.xs,
                                      AppSpacing.lg,
                                      AppSpacing.xs,
                                    ),
                                    child: TypingDots(label: label),
                                  ),
                          );
                        }),
                        KeyedSubtree(
                          key: c.tour?.composerKey,
                          child: ConversationComposer(controller: c),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

/// The selection bar: the chat's own, or the sample's while the tour shows
/// sample messages.
Widget _selectionBar(ConversationController c) => Obx(() {
  final demo = c.tour?.demo;
  final isSample = demo != null && demo.isOn.value;
  final bar = ConversationSelectionBar(
    controller: c,
    sample: isSample ? demo : null,
  );
  return isSample ? IgnorePointer(child: bar) : bar;
});

class _MessageArea extends StatelessWidget {
  const _MessageArea({required this.controller});

  final ConversationController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Stack(
      children: [
        Positioned.fill(
          child: Obx(() {
            if (!c.isLoaded.value) return const _SkeletonBubbles();
            final items = c.items;
            final tour = c.tour;
            final demo = tour?.demo;
            final samples = demo != null && demo.isOn.value
                ? demo.items
                : const <ChatItem>[];
            // The tour presses and holds one of my messages, and slides one
            // that can be replied to.
            final holdId = tour == null
                ? null
                : ConversationTour.holdMessage(items, c.targetOf)?.msgId;
            final swipeId = tour == null
                ? null
                : ConversationTour.swipeMessage(items, c.targetOf)?.msgId;
            if (items.isEmpty && samples.isEmpty) {
              return const _EmptyConversation();
            }
            if (samples.isEmpty &&
                items.length == 1 &&
                items.first.kind == ChatItemKind.e2eNotice) {
              return Stack(
                children: [
                  const _EmptyConversation(),
                  Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.chatSidePad,
                      ),
                      child: E2eNotice(
                        onTap: () => E2eNoticeSheet.show(context),
                      ),
                    ),
                  ),
                ],
              );
            }
            final hasNotice =
                items.isNotEmpty && items.last.kind == ChatItemKind.e2eNotice;
            final count = items.length - (hasNotice ? 1 : 0);
            return ChatThreadList(
              scrollKey: c.listKey,
              controller: c.scroll,
              itemCount: samples.length + count,
              notice: hasNotice
                  ? E2eNotice(onTap: () => E2eNoticeSheet.show(context))
                  : null,
              itemBuilder: (context, index) {
                if (index < samples.length) {
                  return ConversationSampleRow(
                    key: ValueKey(samples[index].message?.msgId),
                    tour: tour!,
                    item: samples[index],
                    isDirect: c.isDirect,
                  );
                }
                index -= samples.length;
                final item = items[index];
                final id = item.message?.msgId;
                return _row(
                  context,
                  c,
                  item,
                  gap: ChatGaps.above(
                    index + 1 < items.length ? items[index + 1] : null,
                    item,
                  ),
                  tourKey: id != null && id == holdId ? tour?.messageKey : null,
                  swipeKey: id != null && id == swipeId ? tour?.swipeKey : null,
                );
              },
            );
          }),
        ),
        Positioned.fill(
          child: Obx(() {
            final demo = c.tour?.demo;
            final isSample = demo != null && demo.isOn.value;
            return ConversationReactionOverlay(
              controller: c,
              barKey: c.tour?.reactionKey,
              sample: isSample ? demo : null,
            );
          }),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: AppSpacing.xs,
          child: Align(
            alignment: Alignment.bottomCenter,
            heightFactor: 1,
            child: Obx(
              () => ScrollToLatestButton(
                isVisible: c.isAway.value,
                count: c.newAway.value,
                onPressed: c.scrollToLatest,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    ConversationController c,
    ChatItem item, {
    required double gap,
    GlobalKey? tourKey,
    GlobalKey<SwipeToReplyState>? swipeKey,
  }) {
    final child = switch (item.kind) {
      ChatItemKind.message => SelectableRow(
        selection: c.selection,
        bleed: AppSpacing.chatSidePad,
        id: item.message?.msgId ?? '',
        onSwipeReply: _swipeReplyOf(c, item.message),
        swipeKey: swipeKey,
        child: tourKey == null
            ? _message(context, c, item, gap)
            : KeyedSubtree(
                key: tourKey,
                child: _message(context, c, item, gap),
              ),
      ),
      ChatItemKind.approval => _approvalCard(c, item, gap),
      ChatItemKind.day => DayDivider(label: item.label, gapAbove: gap),
      ChatItemKind.unread => UnreadDivider(label: item.label, gapAbove: gap),
      ChatItemKind.system => SystemRow(text: item.label, gapAbove: gap),
      ChatItemKind.connect => ConnectNoticeRow(
        text: item.label,
        onAsk: item.canAsk
            ? () => fireAndLog('conversation_view', c.askToConnect)
            : null,
        gapAbove: gap,
      ),
      ChatItemKind.loadingOlder => const LoadingOlderRow(),
      ChatItemKind.olderError => OlderErrorRow(onRetry: c.retryOlder),
      ChatItemKind.start => const StartRow(),
      ChatItemKind.e2eNotice => E2eNotice(
        onTap: () => E2eNoticeSheet.show(context),
      ),
    };
    return KeyedSubtree(
      key: item.kind == ChatItemKind.unread ? c.unreadKey : c.keyFor(item),
      child: child,
    );
  }
}

/// The swipe starts the same reply as the selection bar, under the same rule.
VoidCallback? _swipeReplyOf(ConversationController c, Message? m) {
  if (m == null || !c.targetOf(m).canReply) return null;
  return () => c.startReply(m);
}

Widget _approvalCard(ConversationController c, ChatItem item, double gap) {
  final cards = c.approvals;
  final request = item.approval;
  if (cards == null || request == null) return const SizedBox.shrink();
  return ChatApprovalCard(
    approvals: cards,
    request: request,
    gapAbove: gap,
    isOffline: () => c.connectivity.state.value == AppConnectivity.offline,
  );
}

Widget _message(
  BuildContext context,
  ConversationController c,
  ChatItem item,
  double gap,
) {
  final m = item.message!;
  if (!m.isKnownKind) {
    return UnsupportedMessageCard(
      time: ChatTime.time(
        m.ts,
        is24Hour: MediaQuery.alwaysUse24HourFormatOf(context),
      ),
      isMine: m.isMine,
      hasTail: BubbleTail.hasTail(item),
      gapAbove: gap,
    );
  }
  if (m.kind != 'form') return _bubble(context, c, item, gap);
  // Reads the stored submission and the highlight, so the card follows both.
  return Obx(() {
    final card = c.formCardOf(m);
    if (card == null) return _bubble(context, c, item, gap);
    final isSent = c.isSentForm(card);
    final state = c.formStateOf(m);
    final reactions = c.reactionsOf(m);
    // The side's colours: mine and a direct chat take the chat's, a person in
    // a group or thread takes their own.
    final side = item.isGrouped && !m.isMine
        ? ChatPalette.forSender(item.senderName)
        : ChatPalette.of(context);
    return Padding(
      padding: EdgeInsets.only(top: gap),
      child: Column(
        crossAxisAlignment: m.isMine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          AppFormCard(
            data: card,
            isSent: isSent,
            palette: side,
            bubbleShape: RecordBubbleFrame.shapeOf(
              side,
              isMine: m.isMine,
              hasTail: BubbleTail.hasTail(item),
              isRtl: Directionality.of(context) == TextDirection.rtl,
            ),
            bubbleGutter: RecordBubbleFrame.gutterOf(isMine: m.isMine),
            senderName: !isSent && item.showName ? m.sender : null,
            isFresh: item.isFresh,
            state: state,
            problem: state == AppFormCardState.failed
                ? c.formProblemOf(m)
                : null,
            isHighlighted: c.highlighted.contains(m.msgId),
            stripLabel: c.isLegacyForm(m) ? 'Not sent' : c.recordMarkerOf(card),
            actions: c.isLegacyForm(m)
                ? Builder(
                    builder: (context) => LegacyFormActions(
                      onReview: () => fireAndLog(
                        'conversation_view',
                        () => c.reviewForm(m),
                      ),
                      onDiscard: () => fireAndLog(
                        'conversation_view',
                        () async {
                          if (await LegacyFormActions.confirmDiscard(context)) {
                            await c.discardForm(m);
                          }
                        },
                      ),
                    ),
                  )
                : c.recordIdOf(card) != null
                ? RecordCardActions(
                    recordId: c.recordIdOf(card)!,
                    tickets: c.tickets,
                    summary: card.record,
                    onAction: (context, id) {
                      final detail = c.ticketDetailOf(card);
                      if (detail != null) {
                        TicketActionSheet.show(context, detail, id);
                      }
                    },
                  )
                : null,
            statusMark: m.isMine
                ? MessageStatusMark(status: m.status, isDirect: c.isDirect)
                : null,
            onTap: () => c.tapForm(m, card),
            onEdit: c.canEditForm(m, card) ? () => c.editForm(m, card) : null,
            onLongPress: () => c.onMessageLongPress(m),
          ),
          ReactionChips(
            reactions: reactions,
            onToggle: (emoji) => c.toggleReaction(m, emoji),
          ),
        ],
      ),
    );
  });
}

Widget _bubble(
  BuildContext context,
  ConversationController c,
  ChatItem item,
  double gap,
) {
  final m = item.message!;
  // Reads the highlight, so the bubble flashes when opened from a quote.
  return Obx(
    () => _bubbleOf(context, c, item, c.highlighted.contains(m.msgId), gap),
  );
}

Widget _bubbleOf(
  BuildContext context,
  ConversationController c,
  ChatItem item,
  bool isHighlighted,
  double gap,
) {
  final m = item.message!;
  return MessageBubble(
    gapAbove: gap,
    isHighlighted: isHighlighted,
    onOpenOriginal: m.replyTo == null ? null : () => c.openOriginal(m.replyTo!),
    item: item,
    isDirect: c.isDirect,
    original: c.originalOf(m),
    onLongPress: () => c.onMessageLongPress(m),
    isSaved: c.isSavedMessage(m),
    isPinned: c.isPinnedMessage(m),
    onRetry: () => c.retry(m),
    reactions: c.reactionsOf(m),
    onReact: (emoji) => c.toggleReaction(m, emoji),
    attachmentOf: (tag) => AttachmentView(
      tag: tag,
      controller: c,
      isMine: m.isMine,
      sender: m.isMine ? 'you' : ChatNames.senderOf(m),
    ),
    imagesOf: (images) => AttachmentPictures(tags: images, controller: c),
    people: c.mentionPeople,
    myNames: c.myNames,
    onReviewKey: () {
      c.keyChangeMember = m.sender.toLowerCase();
      KeyChangeSheet.open(context, c);
    },
    onOpenUnreadable: () => UnreadableMessageSheet.show(
      context,
      code: m.unreadableCode,
      hasRecovery: c.hasRecoveryStep,
      onOpenDevices: c.openEncryptionSetup,
    ),
    senderPicture: item.isGrouped ? c.pictureOf(m.sender) : null,
    onOpenSender: item.isGrouped
        ? () => AppAvatarPhotoViewer.open(
            context,
            name: item.senderName,
            picture: c.pictureOf(m.sender),
            heroTag: MessageBubble.heroTagOf(m),
          )
        : null,
  );
}

/// The pinned messages under the header; nothing where there are none.
class _PinnedBar extends StatelessWidget {
  const _PinnedBar({required this.controller});

  final ConversationController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (!c.hasPins) return const SizedBox.shrink();
    return Obx(() {
      final pins = c.isLoaded.value ? c.pinnedEntries : const <PinnedEntry>[];
      final index = pins.isEmpty ? 0 : c.pinIndex(pins);
      // Reads the loaded pictures, so a thumbnail replaces its icon.
      final image = pins.isEmpty ? null : c.pinImage(pins[index]);
      return PinnedBar(
        pins: pins,
        index: index,
        imageOf: (_) => image,
        onTap: () =>
            fireAndLog('conversation_view', () => c.tapPinnedBar(pins)),
        onOpenList: () => _openPinned(context, c),
        onUnpin: (id) =>
            fireAndLog('conversation_view', () => c.unpinMessage(id)),
      );
    });
  }
}

void _openPinned(BuildContext context, ConversationController c) => fireAndLog(
  'conversation_view',
  () => PinnedList.show(
    context,
    pins: () => c.pinnedEntries,
    imageOf: c.pinImage,
    onOpen: (id) => fireAndLog('conversation_view', () => c.showMessage(id)),
    onUnpin: (id) => fireAndLog('conversation_view', () => c.unpinMessage(id)),
  ),
);

class _SkeletonBubbles extends StatelessWidget {
  const _SkeletonBubbles();

  @override
  Widget build(BuildContext context) {
    const rows = [(false, 180.0), (true, 140.0), (false, 220.0), (true, 100.0)];
    return AppSkeletonScope(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            for (final (isMine, width) in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Align(
                  alignment: isMine
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: AppSkeleton(
                    width: width,
                    height: 44,
                    radius: AppRadius.bubble,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyConversation extends StatelessWidget {
  const _EmptyConversation();

  @override
  Widget build(BuildContext context) => const Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppStateImage(
          kind: AppStateImageKind.emptyChats,
          size: AppSpacing.stateImageSmall,
        ),
        SizedBox(height: AppSpacing.sm),
        Text('Say hello', style: AppText.readable),
      ],
    ),
  );
}
