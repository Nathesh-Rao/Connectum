import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import '../approval_answer_controller.dart';
import '../approval_texts.dart';
import '../inbox_approvals_controller.dart';
import '../models/approval_rules.dart';
import 'approval_action_bar.dart';

/// What opens when an answer button is tapped, before anything is sent:
/// Approve asks for an optional comment, Decline for a reason and says it is
/// final, Return for a reason and where it goes.
class ApprovalAnswerSheet extends StatelessWidget {
  const ApprovalAnswerSheet({super.key, required this.form});

  final ApprovalAnswerController form;

  static Future<void> show(
    BuildContext context,
    InboxApprovals controller,
    Approval request,
    ApprovalAction action,
  ) => showFor(
    context,
    request,
    action,
    (reason, comment, to) => controller.respond(
      request,
      action,
      reason: reason,
      comment: comment,
      to: to,
    ),
  );

  /// The sheet for any sender of the answer (the record screen too).
  static Future<void> showFor(
    BuildContext context,
    Approval request,
    ApprovalAction action,
    Future<AnswerResult> Function(
      String reason,
      String comment,
      ReturnTarget to,
    )
    onSend,
  ) {
    final form = ApprovalAnswerController(
      request: request,
      action: action,
      onSend: onSend,
    );
    return AppBottomSheet.show<void>(
      context,
      title: titleOf(request, action),
      child: ApprovalAnswerSheet(form: form),
      onDispose: form.dispose,
    );
  }

  static String titleOf(Approval r, ApprovalAction a) => switch (a) {
    ApprovalAction.accept =>
      r.isSubmission
          ? ApprovalTexts.approveRecordTitle
          : ApprovalTexts.approveRequestTitle,
    ApprovalAction.returnIt => ApprovalTexts.returnTitle,
    ApprovalAction.reject =>
      r.isSubmission
          ? ApprovalTexts.declineRecordTitle
          : ApprovalTexts.declineRequestTitle,
  };

  @override
  Widget build(BuildContext context) {
    final f = form;
    final r = f.request;
    final limit = [LengthLimitingTextInputFormatter(ApprovalRules.maxText)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (f.action == ApprovalAction.reject && r.isSubmission) ...[
          const Text(ApprovalTexts.declineFinal, style: AppText.readable),
          const SizedBox(height: AppSpacing.md),
        ],
        if (f.isReturn) ...[
          const Text(ApprovalTexts.returnExplain, style: AppText.readable),
          const SizedBox(height: AppSpacing.md),
        ],
        Obx(
          () => AppTextField(
            controller: f.text,
            label: f.isApprove
                ? ApprovalTexts.commentLabel
                : ApprovalTexts.reasonLabel,
            hint: f.isApprove
                ? ApprovalTexts.commentHint
                : f.isReasonRequired
                ? ApprovalTexts.reasonHint
                : ApprovalTexts.reasonOptionalHint,
            minLines: 2,
            maxLines: 5,
            inputFormatters: limit,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            enabled: !f.isSending.value,
            onChanged: f.onChanged,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xxs),
          child: Obx(
            () => Text(
              ApprovalTexts.counter(f.length, ApprovalRules.maxText),
              key: const ValueKey('approval-counter'),
              textAlign: TextAlign.end,
              style: AppText.label.copyWith(color: AppColors.muted),
            ),
          ),
        ),
        if (f.hasChoice) ...[
          const SizedBox(height: AppSpacing.sm),
          Obx(
            () => _Choice(
              label: ApprovalTexts.toInitiator,
              isOn: f.to.value == ReturnTarget.initiator,
              onTap: () => f.pick(ReturnTarget.initiator),
            ),
          ),
          Obx(
            () => _Choice(
              label: ApprovalTexts.toPrevious(r.previousApproverName),
              isOn: f.to.value == ReturnTarget.previous,
              onTap: () => f.pick(ReturnTarget.previous),
            ),
          ),
          Obx(
            () => f.isFallingBack
                ? Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xxs),
                    child: Text(
                      r.previousApproverName.isEmpty
                          ? ApprovalTexts.previousDeparted
                          : '${r.previousApproverName} '
                                '${ApprovalTexts.previousDeparted}',
                      key: const ValueKey('approval-fallback'),
                      style: AppText.readable.copyWith(color: AppColors.muted),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Obx(
          () => AppButton.toned(
            label: f.action.label,
            toneColor: ApprovalButton.toneOf(f.action),
            isLoading: f.isSending.value,
            onPressed: f.canSend ? () => _send(context) : null,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Obx(
          () => AppButton.neutral(
            label: ApprovalTexts.cancel,
            semanticLabel: ApprovalTexts.cancel,
            onPressed: f.isSending.value
                ? null
                : () => Navigator.of(context).pop(),
          ),
        ),
      ],
    );
  }

  Future<void> _send(BuildContext context) async {
    final result = await form.send();
    if (result != AnswerResult.failed && context.mounted) {
      Navigator.of(context).pop();
    }
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.isOn, required this.onTap});

  final String label;
  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: isOn,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Row(
            children: [
              Icon(
                isOn
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: isOn ? AppColors.primaryBright : AppColors.muted,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text(label, style: AppText.readable)),
            ],
          ),
        ),
      ),
    );
  }
}
