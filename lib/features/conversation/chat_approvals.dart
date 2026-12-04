import 'dart:async';

import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/features/inbox/inbox.dart';

/// The approval cards of one direct chat or of My Work Space: which requests show (the web's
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
    this.isWorkspace = false,
  });

  final ApprovalRepository approvals;

  /// The other person of the chat, lower case; empty in My Work Space.
  final String peer;

  /// My Work Space's own set of cards (`ApprovalChatCards.forWorkspace`).
  final bool isWorkspace;
  final String Function() me;
  final String Function(String user) nameOf;
  final String? Function(String user) pictureOf;
  final bool Function() isOnline;

  final expanded = <int>{}.obs;
  final busy = <int>{}.obs;
  final busyAction = Rxn<ApprovalAction>();

  /// The requests drawn as cards, oldest first. Reads an Rx list.
  List<Approval> get cards => isWorkspace
      ? ApprovalChatCards.forWorkspace(approvals.all, me: me())
      : ApprovalChatCards.forPeer(approvals.all, me: me(), peer: peer);

  /// Starts the one list when no screen did yet (idempotent).
  void start() => fireAndLog('chat_approvals', approvals.start);

  void toggle(int id) {
    if (!expanded.remove(id)) expanded.add(id);
  }

  String whoOf(Approval a) {
    final n = nameOf(a.fromUser);
    return n.isNotEmpty && n != a.fromUser ? n : a.fromLabel;
  }

  /// Sends one answer the way every screen does ([ApprovalResponder.send]).
  /// Nothing while the phone is offline.
  Future<AnswerResult> respond(
    Approval a,
    ApprovalAction action, {
    String reason = '',
    String comment = '',
    ReturnTarget to = ReturnTarget.initiator,
  }) async {
    if (!isOnline()) return AnswerResult.failed;
    return ApprovalResponder.send(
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
}
