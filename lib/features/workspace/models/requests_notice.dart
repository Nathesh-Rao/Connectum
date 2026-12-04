import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';

/// The words of the requests banner for what waits for me, or null when
/// nothing does. Only entry requests (sign-ups, connections) get the web's
/// entry words. Pure.
class RequestsNotice {
  const RequestsNotice(this.title, this.subtitle, this.action);

  final String title;
  final String subtitle;
  final String action;

  static const _entry = {'onboarding', 'membership'};

  static RequestsNotice? of(Iterable<Approval> all) {
    final waiting = all.where(ApprovalChatCards.isWaiting).toList();
    final n = waiting.length;
    if (n == 0) return null;
    return waiting.every((a) => _entry.contains(a.type))
        ? RequestsNotice(
            ConnectionTexts.entriesWaiting(n),
            ConnectionTexts.entriesWaitingSub,
            ConnectionTexts.reviewEntry,
          )
        : RequestsNotice(
            ConnectionTexts.requestsWaiting(n),
            ConnectionTexts.requestsWaitingSub,
            ConnectionTexts.review,
          );
  }
}
