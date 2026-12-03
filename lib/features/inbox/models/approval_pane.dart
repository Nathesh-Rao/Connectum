import 'package:connectum/data/models/models.dart';
import '../approval_texts.dart';
import 'approval_entries.dart';
import 'approval_reducer.dart';

export 'approval_entries.dart' show ApprovalState;

/// The Inbox's Approvals pane, as the web's `ApprovalsPane`: which requests
/// show, their state and tag, the count on the button. Pure.
class ApprovalPane {
  ApprovalPane._();

  static const escalateAfter = Duration(days: 3);

  static const noneText = 'There are no approvals.';
  static const noMatchText = 'No approvals are like that.';
  static const errorText = 'Pull down to try again';

  static const waitingForYou = 'Waiting for you';
  static const waitingForApproval = 'Waiting for approval';
  static const declined = 'Declined';
  static const returned = 'Returned';
  static const approved = 'Approved';

  static ApprovalState stateOf(Approval a) => ApprovalEntries.stateOf(a);

  /// "Waiting for you" is only a request the server lets the person answer.
  static bool isWaitingForMe(Approval a) => a.isPending && a.canRespond;

  /// The tag on a card; empty for a closed one (ignored, withdrawn).
  static String tagOf(Approval a) => switch (stateOf(a)) {
    ApprovalState.pending =>
      isWaitingForMe(a) ? waitingForYou : waitingForApproval,
    ApprovalState.rejected =>
      ApprovalEntries.isReturned(a) ? returned : declined,
    ApprovalState.approved => approved,
    ApprovalState.other => '',
  };

  /// The words of a request's state, also for a closed one (no tag): "Pending",
  /// "Approved", "Declined", "Dismissed", "Closed"...
  static String statusWord(Approval a) {
    final tag = tagOf(a);
    if (tag.isNotEmpty) return tag;
    return switch (a.status.trim().toLowerCase()) {
      'ignored' || 'dismissed' => 'Dismissed',
      'withdrawn' => 'Withdrawn',
      'cancelled' || 'canceled' => 'Cancelled',
      'expired' => 'Expired',
      'returned' => 'Returned',
      _ => 'Closed',
    };
  }

  /// Every request that is waiting, approved, declined or returned. A
  /// dismissed or withdrawn one is not listed anywhere.
  static bool isListed(Approval a) => ApprovalEntries.isListed(a);

  /// The button's number: requests waiting for the person. Requests the
  /// person sent are never counted, whoever they wait on.
  static int countOf(Iterable<Approval> all) =>
      all.where(isWaitingForMe).length;

  /// Waiting for the person for more than [escalateAfter]: now minus
  /// `createdTs`, strictly more.
  static bool isEscalated(Approval a, DateTime now) {
    if (!isWaitingForMe(a) || a.createdTs <= 0) return false;
    final age = now.millisecondsSinceEpoch - a.createdTs;
    return age > escalateAfter.inMilliseconds;
  }

  /// Every listed request, newest first by `createdTs`.
  static List<Approval> listed(Iterable<Approval> all) =>
      ApprovalReducer.sorted(all.where(isListed));

  /// The search text narrows the rows by what a card shows.
  static bool matches(Approval a, String query, {String personName = ''}) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    bool has(String s) => s.toLowerCase().contains(q);
    return has(kindLabel(a)) ||
        has(titleOf(a)) ||
        has(a.fromLabel) ||
        has(a.from) ||
        has(personName) ||
        has(a.subjectName) ||
        has(a.message) ||
        has(a.reason) ||
        has(a.comment) ||
        has(tagOf(a)) ||
        has('${a.id}') ||
        a.lines.any((l) => has(l.caption) || has(l.value));
  }

  /// The listed rows that match [query], newest first.
  static List<Approval> rows(
    Iterable<Approval> all, {
    String query = '',
    String Function(Approval)? nameOf,
  }) => [
    for (final a in listed(all))
      if (matches(a, query, personName: nameOf?.call(a) ?? '')) a,
  ];

  /// "Sign-up", "Connection request", "Form"...
  static String kindLabel(Approval a) => switch (a.type) {
    'onboarding' => 'Sign-up',
    'membership' || 'associate' => 'Connection request',
    'handover' => 'Introduction',
    'group_invite' => 'Group invitation',
    'host_transfer' => 'Transfer',
    'submission' => 'Form',
    _ => 'Request',
  };

  /// The card's title: the form's name for a form, else the kind.
  static String titleOf(Approval a) =>
      a.isSubmission && a.caption.isNotEmpty ? a.caption : kindLabel(a);

  /// The name and value lines of a card: the summary answers and the step of
  /// a form, then who it is from and about and what it says.
  static List<(String, String)> detailRows(Approval a) {
    final out = <(String, String)>[];
    final back = a.cameBack;
    if (back != null && a.isPending) {
      out.add((
        ApprovalTexts.cameBackNote(back.label, ''),
        back.reason.isEmpty ? '-' : back.reason,
      ));
    }
    if (a.isSubmission) {
      for (final l in a.lines) {
        if (l.caption.isNotEmpty || l.value.isNotEmpty) {
          out.add((l.caption, l.value));
        }
      }
      final stage = a.stage;
      final stages = a.stages;
      if (stage != null && stages != null) {
        out.add(('Progress', 'Step $stage of $stages'));
      }
    } else {
      if (a.message.isNotEmpty) out.add(('Message', a.message));
      if (a.subjectName.isNotEmpty && a.subject != a.from) {
        out.add(('About', a.subjectName));
      }
    }
    if (a.fromLabel.isNotEmpty) out.add(('From', a.fromLabel));
    if (a.isOutgoing && a.isPending && a.approvers.isNotEmpty) {
      out.add(('Waiting for', a.approvers.join(', ')));
    }
    if (!a.isPending && a.resolvedByLabel.isNotEmpty) {
      out.add(('Answered by', a.resolvedByLabel));
    }
    if (a.reason.isNotEmpty) out.add(('Reason', a.reason));
    if (a.comment.isNotEmpty) out.add(('Comment', a.comment));
    return out;
  }
}
