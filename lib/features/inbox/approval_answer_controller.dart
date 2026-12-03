import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'package:connectum/data/models/models.dart';
import 'models/approval_rules.dart';

/// The sheet that opens before an answer is sent (Approve, Return or
/// Decline) for one request. Made by the sheet opener. Approve takes an
/// optional comment; Decline and Return take a reason (required for a form);
/// Return also takes where it goes. Everything is trimmed and cut to
/// [ApprovalRules.maxText] when sent.
class ApprovalAnswerController {
  ApprovalAnswerController({
    required this.request,
    required this.action,
    required this.onSend,
  });

  final Approval request;
  final ApprovalAction action;

  /// Sends the answer; says how it ended.
  final Future<AnswerResult> Function(
    String reason,
    String comment,
    ReturnTarget to,
  )
  onSend;

  final text = TextEditingController();
  final typed = ''.obs;
  final to = ReturnTarget.initiator.obs;
  final isSending = false.obs;

  bool get isApprove => action == ApprovalAction.accept;
  bool get isReturn => action == ApprovalAction.returnIt;
  bool get isReasonRequired => ApprovalRules.needsReason(request, action);

  /// "To the previous approver" is on offer.
  bool get hasChoice => ApprovalRules.offersPrevious(request, action);

  /// The earlier approver is gone: the choice says it goes to the initiator.
  bool get isFallingBack =>
      hasChoice &&
      to.value == ReturnTarget.previous &&
      ApprovalRules.previousWillFallBack(request);

  bool get canSend =>
      !isSending.value && ApprovalRules.canSend(request, action, typed.value);

  int get length => typed.value.length;

  void onChanged(String value) => typed.value = value;

  void pick(ReturnTarget t) {
    if (!isSending.value) to.value = t;
  }

  Future<AnswerResult> send() async {
    if (!canSend) return AnswerResult.failed;
    isSending.value = true;
    try {
      final words = ApprovalRules.clip(text.text);
      return await onSend(
        isApprove ? '' : words,
        isApprove ? words : '',
        isReturn && hasChoice ? to.value : ReturnTarget.initiator,
      );
    } finally {
      isSending.value = false;
    }
  }

  void dispose() => text.dispose();
}
