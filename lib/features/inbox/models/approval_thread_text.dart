import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import 'approval_pane.dart';

/// The title and rows of a request drawn in a chat or in My Work Space, as the
/// web's `approvalCards.js` writes them. A form that waits keeps the app's own
/// title and rows; a connection, sign-up, introduction or invitation gets the
/// web's sentence, and an answered request says how it ended.
class ApprovalThreadText {
  ApprovalThreadText._();

  static String title(Approval a, String me) {
    if (a.isPending) return ApprovalPane.titleOf(a);
    final mine = ApprovalChatCards.isSentBy(a, me);
    final verb = switch (ApprovalPane.stateOf(a)) {
      ApprovalState.approved => 'approved',
      ApprovalState.rejected => a.isReturned ? 'returned' : 'declined',
      _ => 'closed',
    };
    if (a.type == 'onboarding' && mine) return 'Your registration was $verb';
    final kind = a.isSubmission && a.caption.isNotEmpty
        ? a.caption.toLowerCase()
        : ApprovalPane.kindLabel(a).toLowerCase();
    return mine ? 'Your $kind was $verb' : "You $verb ${_other(a)}'s $kind";
  }

  static List<(String, String)> rows(Approval a, String me) {
    if (a.isSubmission) return ApprovalPane.detailRows(a);
    final sentence = request(a);
    if (a.isPending) {
      return [
        if (a.fromLabel.isNotEmpty) ('From', a.fromLabel),
        if (sentence.isNotEmpty) ('Request', sentence),
      ];
    }
    final mine = ApprovalChatCards.isSentBy(a, me);
    final who = mine ? a.resolvedByLabel : _other(a);
    return [
      if (who.isNotEmpty) (mine ? 'By' : 'For', who),
      if (sentence.isNotEmpty) ('Request', sentence),
      if (a.reason.isNotEmpty) ('Reason', a.reason),
    ];
  }

  /// What the request asks, in words (the web's `mapServerRequests` details).
  static String request(Approval a) => switch (a.type) {
    'associate' => ConnectionTexts.wantsToConnect(a.fromLabel),
    'membership' => ConnectionTexts.asksToBeConnected(
      a.fromLabel,
      a.membershipLabel,
    ),
    'handover' => ConnectionTexts.introduce(a.fromLabel, a.toName),
    'group_invite' =>
      a.canRespond || !a.isPending
          ? ConnectionTexts.invitesToGroup(a.fromLabel, a.group)
          : ConnectionTexts.waitingForInvitee(
              a.subjectName.isEmpty ? a.subject : a.subjectName,
              a.group,
            ),
    _ => a.message,
  };

  static String _other(Approval a) {
    final name = a.isSubmission
        ? a.fromLabel
        : a.subjectName.isNotEmpty
        ? a.subjectName
        : a.fromLabel;
    return name.isEmpty ? 'someone' : name;
  }
}
