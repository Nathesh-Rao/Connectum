import 'approval.dart';

/// A form waiting for my answer, per person who sent it (the web's
/// `waitingFormSenders`): the chat with that person is listed with the badge.
class WaitingSender {
  const WaitingSender({
    required this.username,
    required this.name,
    required this.count,
    required this.caption,
  });

  final String username;
  final String name;
  final int count;
  final String caption;

  /// The chat list preview, as the web writes it.
  String get preview => '$caption waiting for your approval';
}

/// Which requests are drawn as cards inside a direct chat, as the web's
/// `utils/approvalCards.js` decides it. Pure: no state, no UI.
class ApprovalChatCards {
  ApprovalChatCards._();

  /// The newest answered requests that show (the Inbox keeps the rest).
  static const lastOutcomes = 20;

  static String _low(String s) => s.trim().toLowerCase();

  /// Waiting for me: pending and the server lets me answer.
  static bool isWaiting(Approval a) => a.isPending && a.canRespond;

  /// The cards of the direct chat with [peer], oldest first: every request
  /// waiting for me that [peer] raised, then the newest [lastOutcomes]
  /// answered requests between the two of us (I answered theirs, or they
  /// answered mine). A dismissed request is never a card.
  static List<Approval> forPeer(
    Iterable<Approval> requests, {
    required String me,
    required String peer,
  }) {
    final who = _low(me);
    final person = _low(peer);
    if (who.isEmpty || person.isEmpty) return const [];
    final out = <Approval>[
      for (final a in requests)
        if (isWaiting(a) && _low(a.fromUser) == person) a,
    ];
    final done =
        requests.where((a) {
          if (a.isPending || a.status == Approval.ignored) return false;
          final answeredByMe = _low(a.resolvedBy ?? '') == who;
          final sentByMe = _low(a.fromUser) == who;
          return (answeredByMe && _low(a.fromUser) == person) ||
              (sentByMe && _low(a.resolvedBy ?? '') == person);
        }).toList()..sort(
          (a, b) => (b.resolvedTs ?? b.createdTs).compareTo(
            a.resolvedTs ?? a.createdTs,
          ),
        );
    out.addAll(done.take(lastOutcomes));
    out.sort((a, b) => stampOf(a).compareTo(stampOf(b)));
    return out;
  }

  /// I sent it (a sign-up is the person's own when it is about them).
  static bool isSentBy(Approval a, String me) =>
      _low(a.fromUser) == _low(me) ||
      (a.type == 'onboarding' && _low(a.subject) == _low(me));

  /// The cards of My Work Space, oldest first (the web's `approvalCards` with
  /// `workspace: true`): every request waiting for me except a form (that one
  /// waits in its sender's chat), then the newest [lastOutcomes] answered
  /// requests I sent or answered. A form I sent is left out: its outcome shows
  /// on its own record card.
  static List<Approval> forWorkspace(
    Iterable<Approval> requests, {
    required String me,
  }) {
    final who = _low(me);
    if (who.isEmpty) return const [];
    final out = <Approval>[
      for (final a in requests)
        if (isWaiting(a) && !a.isSubmission) a,
    ];
    final done =
        requests.where((a) {
          if (a.isPending || a.status == Approval.ignored) return false;
          final sent = isSentBy(a, who);
          if (a.isSubmission && sent) return false;
          return sent || _low(a.resolvedBy ?? '') == who;
        }).toList()..sort(
          (a, b) => (b.resolvedTs ?? b.createdTs).compareTo(
            a.resolvedTs ?? a.createdTs,
          ),
        );
    out.addAll(done.take(lastOutcomes));
    out.sort((a, b) => stampOf(a).compareTo(stampOf(b)));
    return out;
  }

  /// When a card sits in the thread: its answer time, else its creation.
  static int stampOf(Approval a) =>
      a.isPending ? a.createdTs : (a.resolvedTs ?? a.createdTs);

  /// The people with a form waiting for my answer (lower-case username to
  /// sender).
  static Map<String, WaitingSender> waitingSenders(
    Iterable<Approval> requests,
  ) {
    final out = <String, WaitingSender>{};
    for (final a in requests) {
      if (!a.isSubmission || !isWaiting(a) || a.fromUser.isEmpty) continue;
      final user = _low(a.fromUser);
      final old = out[user];
      out[user] = WaitingSender(
        username: user,
        name: old?.name ?? (a.fromLabel.isEmpty ? a.fromUser : a.fromLabel),
        count: (old?.count ?? 0) + 1,
        caption: old?.caption ?? (a.caption.isEmpty ? 'A form' : a.caption),
      );
    }
    return out;
  }
}
