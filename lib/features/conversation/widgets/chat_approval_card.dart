import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/inbox/inbox.dart';
import '../chat_approvals.dart';
import 'bubble_shape.dart';
import 'bubble_shell.dart';

/// One request as a card inside a direct chat or My Work Space, left aligned like a received
/// bubble. It is the Inbox card ([ApprovalCardView]) with the chat's own
/// state: the answer buttons open the same sheets, and an answer is sent
/// through the one repository, so the Inbox and the chat agree. While the
/// phone is offline the buttons are replaced by a hint.
class ChatApprovalCard extends StatelessWidget {
  const ChatApprovalCard({
    super.key,
    required this.approvals,
    required this.request,
    required this.isOffline,
    this.hasTail = true,
    this.gapAbove,
  });

  /// The space above the card (`ChatGaps`); null keeps the old gap.
  final double? gapAbove;

  /// The tail on the first bubble of a run ([BubbleTail]); a request is its
  /// own run.
  final bool hasTail;

  final ChatApprovals approvals;
  final Approval request;

  /// Reads an Rx value: the card is built inside an Obx.
  final bool Function() isOffline;

  @override
  Widget build(BuildContext context) {
    final a = request;
    final me = approvals.me();
    final rows = [
      for (final (n, v) in ApprovalThreadText.rows(a, me))
        InboxCardRow.plain(n, v),
    ];
    final all = ApprovalRules.actionsFor(a);
    final p = ChatPalette.of(context);
    final shape = RecordBubbleFrame.shapeOf(
      p,
      isMine: false,
      hasTail: hasTail,
      isRtl: Directionality.of(context) == TextDirection.rtl,
    );
    return Padding(
      padding: EdgeInsets.only(top: gapAbove ?? AppSpacing.bubbleGap),
      child: LayoutBuilder(
        builder: (context, box) => Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: box.maxWidth * AppSpacing.chatCardWidthFraction,
            ),
            child: Obx(() {
              final offline = isOffline();
              final actions = offline ? const <ApprovalAction>[] : all;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ApprovalCardView(
                    key: ValueKey('approval-card-${a.id}'),
                    bubbleShape: shape,
                    bubbleGutter: RecordBubbleFrame.gutterOf(isMine: false),
                    request: a,
                    title: ApprovalThreadText.title(a, me),
                    name: approvals.whoOf(a),
                    picture: approvals.pictureOf(a.fromUser),
                    actions: actions,
                    word: ApprovalPane.statusWord(a),
                    rows: rows,
                    isOpen: approvals.expanded.contains(a.id),
                    canToggle:
                        rows.length > InboxCardFrame.maxRows ||
                        actions.isNotEmpty,
                    isBusy: approvals.busy.contains(a.id),
                    busyAction: approvals.busyAction.value,
                    onToggle: () {
                      HapticFeedback.selectionClick();
                      approvals.toggle(a.id);
                    },
                    onAnswer: (action) => ApprovalAnswerSheet.showFor(
                      context,
                      a,
                      action,
                      (reason, comment, to) => approvals.respond(
                        a,
                        action,
                        reason: reason,
                        comment: comment,
                        to: to,
                      ),
                    ),
                  ),
                  if (offline && all.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xxs),
                      child: Text(
                        ApprovalTexts.offlineAnswer,
                        style: AppText.caption,
                      ),
                    ),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }
}

/// A message of a kind this app cannot draw yet: the same bubble shell as every
/// message, with a short neutral line and its time. Never hidden.
class UnsupportedMessageCard extends StatelessWidget {
  const UnsupportedMessageCard({
    super.key,
    required this.time,
    required this.isMine,
    this.hasTail = true,
    this.gapAbove,
  });

  /// The space above the card (`ChatGaps`); null keeps the old gap.
  final double? gapAbove;

  static const text = "This message type isn't supported on mobile yet";

  final String time;
  final bool isMine;
  final bool hasTail;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    return Padding(
      padding: EdgeInsets.only(top: gapAbove ?? AppSpacing.bubbleGap),
      child: Align(
        alignment: isMine
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        child: LayoutBuilder(
          builder: (context, box) => ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: ChatBubbleShell.maxWidthOf(box.maxWidth),
            ),
            child: ChatBubbleShell(
              isMine: isMine,
              hasTail: hasTail,
              footer: BubbleFooterSpec(timeLabel: time),
              contentBuilder: (context, reserve) => Text.rich(
                TextSpan(
                  style: AppText.readable.copyWith(
                    color: p.metaFor(isMine: isMine),
                  ),
                  children: [
                    const TextSpan(text: text),
                    if (reserve != null)
                      WidgetSpan(
                        alignment: PlaceholderAlignment.bottom,
                        child: reserve,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
