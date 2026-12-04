import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/socket/socket.dart';
import '../approval_texts.dart';

/// The three answers of a request, in the order the buttons show. A request
/// is never dismissed from the app.
enum ApprovalAction {
  accept('accept', ApprovalTexts.approve),
  returnIt('return', ApprovalTexts.returnIt),
  reject('reject', ApprovalTexts.decline);

  const ApprovalAction(this.wire, this.label);

  /// The `action` the server expects.
  final String wire;

  /// The tooltip and the screen reader's words (the buttons have no text).
  final String label;
}

/// Where a return goes (`to` of `req.respond`).
enum ReturnTarget {
  initiator('initiator'),
  previous('previous');

  const ReturnTarget(this.wire);

  final String wire;
}

/// How an answer ended, for the sheet that sent it: [done] and [gone] close
/// it (the request is answered or no longer there), [failed] keeps it open so
/// the person can try again.
enum AnswerResult { done, failed, gone }

/// What one `req.respond` carries. Built only by [ApprovalRules.answerFor].
class ApprovalAnswer {
  const ApprovalAnswer(this.action, {this.reason, this.comment, this.to});

  final ApprovalAction action;
  final String? reason;
  final String? comment;

  /// Only on a return.
  final ReturnTarget? to;
}

/// Which buttons a request shows and what each answer needs. The server stays
/// the judge (`canRespond`) and its text is shown when it refuses.
class ApprovalRules {
  ApprovalRules._();

  /// `reason` and `comment` are trimmed text of at most this many characters.
  static const maxText = 500;

  /// The request of record [recordId] among [requests]: the waiting one, else
  /// the first found.
  static Approval? requestFor(int recordId, Iterable<Approval> requests) {
    Approval? found;
    for (final a in requests) {
      if (a.submissionId != recordId || !a.isSubmission) continue;
      if (a.isPending) return a;
      found ??= a;
    }
    return found;
  }

  /// Nothing when the person cannot answer: the request is then read-only.
  /// Approve, Return (forms only) and Decline, in that order.
  static List<ApprovalAction> actionsFor(Approval r) {
    if (!r.canRespond || !r.isPending) return const [];
    return [
      ApprovalAction.accept,
      if (r.isSubmission) ApprovalAction.returnIt,
      ApprovalAction.reject,
    ];
  }

  /// The server refuses to decline or return a form without a reason. A
  /// sign-up or a connection may be declined without one.
  static bool needsReason(Approval r, ApprovalAction a) => switch (a) {
    ApprovalAction.returnIt => true,
    ApprovalAction.reject => r.isSubmission,
    ApprovalAction.accept => false,
  };

  /// "To the previous approver" is offered only when the server said so.
  static bool offersPrevious(Approval r, ApprovalAction a) =>
      a == ApprovalAction.returnIt && r.isSubmission && r.mayReturnToPrevious;

  /// The previous approver is gone: a return to them goes to the initiator.
  static bool previousWillFallBack(Approval r) =>
      r.mayReturnToPrevious && !r.previousApproverActive;

  static bool canSend(Approval r, ApprovalAction a, String reason) =>
      !needsReason(r, a) || clip(reason).isNotEmpty;

  /// Trimmed and cut to [maxText].
  static String clip(String text) {
    final t = text.trim();
    return t.length <= maxText ? t : t.substring(0, maxText).trimRight();
  }

  /// The answer to send, or null when a needed reason is missing. Approve
  /// carries only a comment; `to` goes only with a return, and `previous`
  /// only when it is offered.
  static ApprovalAnswer? answerFor(
    Approval r,
    ApprovalAction a, {
    String reason = '',
    String comment = '',
    ReturnTarget to = ReturnTarget.initiator,
  }) {
    if (!canSend(r, a, reason)) return null;
    final why = clip(reason);
    final note = clip(comment);
    final hasReason = a != ApprovalAction.accept;
    return ApprovalAnswer(
      a,
      reason: hasReason && why.isNotEmpty ? why : null,
      comment: note.isEmpty ? null : note,
      to: a == ApprovalAction.returnIt
          ? (to == ReturnTarget.previous && !offersPrevious(r, a)
                ? ReturnTarget.initiator
                : to)
          : null,
    );
  }

  /// A refusal that means the request is no longer there to answer: the
  /// sheet closes and the list is read again. Anything else (a busy request,
  /// the server's words about an invalid answer, a dropped connection) keeps
  /// the sheet open to try again.
  static AnswerResult resultOf(CallProblem p) => switch (p.kind) {
    CallProblemKind.forbidden ||
    CallProblemKind.alreadyResolved ||
    CallProblemKind.notFound ||
    CallProblemKind.stale => AnswerResult.gone,
    _ => AnswerResult.failed,
  };

  /// The words for a refused answer: the server's own, except for `busy`
  /// when it sent none.
  static String problemText(SocketCallError e, CallProblem p) =>
      p.kind == CallProblemKind.busy && e.message.isEmpty
      ? ApprovalTexts.busy
      : p.text;
}
