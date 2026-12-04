import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/features/inbox/approval_responder.dart';
import 'package:connectum/features/inbox/models/approval_rules.dart';
import 'package:connectum/features/inbox/widgets/approval_action_bar.dart';
import 'package:connectum/features/inbox/widgets/approval_answer_sheet.dart';
import 'package:connectum/features/tickets/tickets.dart';

/// The foot of a Smart view record card: the same actions as the Inbox's
/// cards. The approval answers when a request on this record waits for me
/// ([ApprovalActionBar] and its sheet), then, for a form with a status flow,
/// what `record.actions` offers and History ([RecordCardCommands]). With no
/// action nothing is drawn.
class SvRecordActions extends StatelessWidget {
  const SvRecordActions({
    super.key,
    required this.recordId,
    required this.tickets,
    required this.hasStatusFlow,
    required this.detail,
    required this.openRecord,
    this.responder,
    this.summary,
  });

  final int recordId;
  final TicketRepository tickets;

  /// The web offers a row's record actions only for a structure with a status
  /// field that is not built in (`SmartView.jsx`, `rowMenu`).
  final bool hasStatusFlow;
  final TicketDetailController Function() detail;
  final VoidCallback openRecord;

  /// Null where requests are not set up.
  final ApprovalResponder? responder;
  final RecordSummary? summary;

  @override
  Widget build(BuildContext context) {
    // Nothing could ever be offered: no Obx with nothing to watch.
    if (!hasStatusFlow && responder == null) return const SizedBox.shrink();
    final body = Obx(() => _row(context));
    if (!hasStatusFlow) return body;
    return RecordOnScreen(
      recordId: recordId,
      tickets: tickets,
      summary: summary,
      child: body,
    );
  }

  Widget _row(BuildContext context) {
    // Read up front so this rebuilds for either source.
    final r = responder;
    final answers = r?.actionsOn(recordId) ?? const <ApprovalAction>[];
    final request = r?.requestOf(recordId);
    final isBusy = request != null && (r?.busy.contains(request.id) ?? false);
    final action = r?.busyAction.value;
    var items = const <CardMenuItem>[];
    if (hasStatusFlow) {
      tickets.liveOf(recordId).value;
      if (tickets.itemsOf(recordId).isNotEmpty) {
        items = RecordCardCommands.items(tickets.stateOf(recordId));
      }
    }
    if (answers.isEmpty && items.isEmpty) return const SizedBox.shrink();
    return Padding(
      key: ValueKey('sv-actions-$recordId'),
      padding: const EdgeInsets.fromLTRB(
        AppSv.cardPad,
        0,
        AppSv.cardPad,
        AppSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(height: 1, thickness: 1, color: AppSv.hairline),
          const SizedBox(height: AppSpacing.xs),
          if (answers.isNotEmpty && request != null)
            ApprovalActionBar(
              actions: answers,
              isBusy: isBusy,
              busyAction: isBusy ? action : null,
              expansion: const AlwaysStoppedAnimation<double>(0),
              onTap: (a) => ApprovalAnswerSheet.showFor(
                context,
                request,
                a,
                (reason, comment, to) => r!.respond(
                  request,
                  a,
                  reason: reason,
                  comment: comment,
                  to: to,
                ),
              ),
            ),
          if (items.isNotEmpty)
            RecordActionRow(
              items: items,
              onTap: (item) => RecordCardCommands.run(
                Navigator.of(context, rootNavigator: true).context,
                item,
                detail: detail,
                openRecord: openRecord,
              ),
            ),
        ],
      ),
    );
  }
}
