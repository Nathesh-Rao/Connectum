/// The words of the Approvals pane and its cards.
class ApprovalTexts {
  ApprovalTexts._();

  static const approve = 'Approve';
  static const decline = 'Decline';
  static const returnIt = 'Return';
  static const cancel = 'Cancel';

  static const buttonLabel = 'Approvals';

  /// Under a card in a chat while the phone has no connection.
  static const offlineAnswer =
      "You're offline. Connect to answer this request.";

  static const approveRecordTitle = 'Approve this record?';
  static const approveRequestTitle = 'Approve this request?';
  static const declineRecordTitle = 'Decline this record?';
  static const declineRequestTitle = 'Decline this request?';
  static const returnTitle = 'Return this record?';
  static const declineFinal =
      'A decline is final. The author cannot fix it and send it again. To ask '
      'for a fix, return it instead.';
  static const returnExplain =
      'The author can fix it and send it again; the approval starts over.';
  static const reasonLabel = 'Reason';
  static const reasonHint = 'Say why';
  static const reasonOptionalHint = 'Say why (optional)';
  static const reasonRequired = 'A reason is required.';
  static const commentLabel = 'Comment';
  static const commentHint = 'Add a comment (optional)';
  static const toInitiator = 'To the initiator';
  static const returnToLabel = 'Return to';
  static const previousDeparted =
      'is no longer an approver here. It will go to the initiator instead.';

  static String toPrevious(String name) => name.isEmpty
      ? 'To the previous approver'
      : 'To the previous approver ($name)';

  static const escalated = 'Waiting more than 3 days';

  static const busy =
      'Someone is answering this request right now. Try again in a moment.';
  static const fellBack =
      'The previous approver is no longer available, so it went to the '
      'initiator instead.';

  static String cameBackNote(String by, String reason) {
    final who = by.isEmpty ? 'Returned' : 'Returned by $by';
    return reason.isEmpty ? who : '$who: $reason';
  }

  static String counter(int n, int max) => '$n/$max';
}
