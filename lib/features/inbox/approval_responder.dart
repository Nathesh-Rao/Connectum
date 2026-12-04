import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import 'approval_texts.dart';
import 'models/approval_rules.dart';

/// The one way an answer to a request is sent from a screen: the Inbox, a
/// chat, My Work Space and a Smart view card. The caller owns the busy marks;
/// [onDone] is what its own screen does after a yes.
class ApprovalResponder {
  ApprovalResponder(this.approvals, {bool Function()? isOnline})
    : _isOnline = isOnline;

  final ApprovalRepository approvals;
  final bool Function()? _isOnline;

  final busy = <int>{}.obs;
  final busyAction = Rxn<ApprovalAction>();

  /// The request that decides record [recordId], when the person has it
  /// (their own list first, else their team's); a waiting one wins. Reads Rx
  /// lists.
  Approval? requestOf(int recordId) =>
      ApprovalRules.requestFor(recordId, [...approvals.all, ...approvals.team]);

  /// The answers the person may give on record [recordId] now. None while the
  /// phone is offline. Reads Rx values.
  List<ApprovalAction> actionsOn(int recordId) {
    final a = requestOf(recordId);
    if (a == null || !(_isOnline?.call() ?? true)) return const [];
    return ApprovalRules.actionsFor(a);
  }

  /// Starts the one list when no screen did yet (idempotent).
  void start() => fireAndLog('approval_responder', approvals.start);

  Future<AnswerResult> respond(
    Approval a,
    ApprovalAction action, {
    String reason = '',
    String comment = '',
    ReturnTarget to = ReturnTarget.initiator,
  }) async {
    if (!(_isOnline?.call() ?? true)) return AnswerResult.failed;
    return send(
      approvals,
      a,
      action,
      busy: busy,
      busyAction: busyAction,
      reason: reason,
      comment: comment,
      to: to,
    );
  }

  /// Sends one answer through [ApprovalRepository.respond]. A refusal shows
  /// the server's words; [AnswerResult.gone] when the request is not there
  /// any more.
  static Future<AnswerResult> send(
    ApprovalRepository approvals,
    Approval a,
    ApprovalAction action, {
    required RxSet<int> busy,
    required Rxn<ApprovalAction> busyAction,
    String reason = '',
    String comment = '',
    ReturnTarget to = ReturnTarget.initiator,
    void Function()? onDone,
  }) async {
    if (busy.contains(a.id)) return AnswerResult.failed;
    final answer = ApprovalRules.answerFor(
      a,
      action,
      reason: reason,
      comment: comment,
      to: to,
    );
    if (answer == null) return AnswerResult.failed;
    busy.add(a.id);
    busyAction.value = action;
    try {
      final done = await approvals.respond(
        a.id,
        action.wire,
        reason: answer.reason,
        comment: answer.comment,
        to: answer.to?.wire,
      );
      if (done.fellBack) AppNotices.warning(ApprovalTexts.fellBack);
      onDone?.call();
      return AnswerResult.done;
    } on SocketCallError catch (e) {
      final problem = CallProblem.of(e, isWrite: true);
      AppNotices.error(ApprovalRules.problemText(e, problem));
      if (problem.shouldRefresh) {
        fireAndLog('approval_responder', approvals.refresh);
      }
      return ApprovalRules.resultOf(problem);
    } finally {
      busy.remove(a.id);
      busyAction.value = null;
    }
  }
}
