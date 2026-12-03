import 'dart:async';

import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import 'package:connectum/features/inbox/inbox.dart';

/// The approval cards of one direct chat: which requests show (the web's
/// rule, `ApprovalChatCards`), their open state, and the answer. The list is
/// the Inbox's own ([ApprovalRepository.all]), so an answer given here or
/// there reaches both. Owned by the conversation controller.
class ChatApprovals {
  ChatApprovals({
    required this.approvals,
    required this.peer,
    required this.me,
    required this.nameOf,
    required this.pictureOf,
    required this.isOnline,
  });

  final ApprovalRepository approvals;

  /// The other person of the chat, lower case.
  final String peer;
  final String Function() me;
  final String Function(String user) nameOf;
  final String? Function(String user) pictureOf;
  final bool Function() isOnline;

  final expanded = <int>{}.obs;
  final busy = <int>{}.obs;
  final busyAction = Rxn<ApprovalAction>();

  /// The requests drawn as cards, oldest first. Reads an Rx list.
  List<Approval> get cards =>
      ApprovalChatCards.forPeer(approvals.all, me: me(), peer: peer);

  /// Starts the one list when no screen did yet (idempotent).
  void start() => fireAndLog('chat_approvals', approvals.start);

  void toggle(int id) {
    if (!expanded.remove(id)) expanded.add(id);
  }

  String whoOf(Approval a) {
    final n = nameOf(a.fromUser);
    return n.isNotEmpty && n != a.fromUser ? n : a.fromLabel;
  }

  /// Sends one answer through [ApprovalRepository.respond]. A refusal shows
  /// the server's words; [AnswerResult.gone] when the request is not there
  /// any more.
  Future<AnswerResult> respond(
    Approval a,
    ApprovalAction action, {
    String reason = '',
    String comment = '',
    ReturnTarget to = ReturnTarget.initiator,
  }) async {
    if (busy.contains(a.id) || !isOnline()) return AnswerResult.failed;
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
      return AnswerResult.done;
    } on SocketCallError catch (e) {
      final problem = CallProblem.of(e, isWrite: true);
      AppNotices.error(ApprovalRules.problemText(e, problem));
      if (problem.shouldRefresh) {
        fireAndLog('chat_approvals', approvals.refresh);
      }
      return ApprovalRules.resultOf(problem);
    } finally {
      busy.remove(a.id);
      busyAction.value = null;
    }
  }
}
