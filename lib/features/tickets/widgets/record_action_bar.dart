import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import '../../inbox/models/approval_rules.dart';
import '../../inbox/widgets/approval_action_bar.dart';
import '../../inbox/widgets/approval_answer_sheet.dart';
import '../models/ticket_action_style.dart';
import '../ticket_detail_controller.dart';
import '../tickets_texts.dart';
import 'ticket_action_sheet.dart';

/// The sticky bar at the foot of the record screen: only what applies to this
/// kind of record and this person. The answers of an approval (Approve,
/// Return, Decline, as pills), the server's menu (`record.actions`: Send,
/// Update status) and Edit. It never takes more than 45% of the screen; past
/// that it scrolls.
class RecordActionBar extends StatelessWidget {
  const RecordActionBar({super.key, required this.controller});

  final TicketDetailController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Obx(() {
      final isBusy = c.isBusy.value || c.isCooling.value;
      final isOpen =
          c.viewState.value == AppViewState.content &&
          !c.isGone.value &&
          !c.isUnopenable.value;
      final answers = isOpen ? c.approvalActions : const <ApprovalAction>[];
      final items = isOpen ? c.items : const <RecordActionItem>[];
      final canEdit = isOpen && c.canEdit;
      if (answers.isEmpty && items.isEmpty && !canEdit) {
        return const SizedBox.shrink();
      }
      return DecoratedBox(
        key: const ValueKey('record-action-bar'),
        decoration: const BoxDecoration(
          color: AppColors.white,
          border: Border(top: BorderSide(color: AppColors.cardLine)),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.45,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (answers.isNotEmpty)
                  ApprovalActionBar(
                    actions: answers,
                    isBusy: isBusy,
                    busyAction: c.busyAction.value,
                    onTap: (a) => _answer(context, a),
                  ),
                if (answers.isNotEmpty && (items.isNotEmpty || canEdit))
                  const SizedBox(height: AppSpacing.xs),
                if (items.isNotEmpty) ...[
                  AppActionBar(
                    items: actionItemsOf(items),
                    layout: AppActionLayout.full,
                    isEnabled: !isBusy,
                    onTap: (item) =>
                        TicketActionSheet.show(context, c, item.id),
                  ),
                  for (final i in items)
                    if (!i.isEnabled && i.why.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xxs),
                        child: Text(
                          '${i.label}: ${i.why}',
                          style: AppText.readable.copyWith(
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                ],
                if (canEdit) ...[
                  if (items.isNotEmpty) const SizedBox(height: AppSpacing.xs),
                  AppButton.secondary(
                    label: c.canFix
                        ? TicketsTexts.fixAndSend
                        : TicketsTexts.edit,
                    icon: Icons.edit_outlined,
                    onPressed: isBusy ? null : c.edit,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    });
  }

  void _answer(BuildContext context, ApprovalAction a) {
    final request = controller.approval;
    if (request == null) return;
    ApprovalAnswerSheet.showFor(
      context,
      request,
      a,
      (reason, comment, to) =>
          controller.respond(a, reason: reason, comment: comment, to: to),
    );
  }
}
