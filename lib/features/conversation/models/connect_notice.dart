import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import 'chat_item.dart';

/// The web's refused-message notice: under my newest direct message the rules
/// refused, while the other person is not a connection. Once a request of mine
/// is out it says so and offers nothing. Pure.
class ConnectNotice {
  const ConnectNotice(this.after, this.item);

  /// The refused message the row sits under.
  final String after;
  final ChatItem item;

  /// The codes the server refuses a direct message with.
  static const refusals = {'not_associated', 'not_allowed'};

  /// A request of [me] to [peer] still waits.
  static bool isRequested(
    Iterable<Approval> requests, {
    required String me,
    required String peer,
  }) => requests.any(
    (a) =>
        a.type == 'associate' &&
        a.isPending &&
        a.from.toLowerCase() == me.toLowerCase() &&
        a.subject.toLowerCase() == peer.toLowerCase(),
  );

  static ConnectNotice? of(
    List<Message> asc, {
    required String peer,
    required bool isConnected,
    required bool isAsked,
  }) {
    if (peer.isEmpty || isConnected) return null;
    final m = asc.reversed
        .where(
          (m) =>
              m.isMine &&
              m.status == MessageStatus.failed &&
              refusals.contains(m.failReason),
        )
        .firstOrNull;
    if (m == null) return null;
    return ConnectNotice(
      m.msgId,
      ChatItem.connect(
        isAsked
            ? ConnectionTexts.requestSentNotice(peer)
            : ConnectionTexts.cannotMessageYet,
        refId: m.msgId,
        canAsk: !isAsked,
      ),
    );
  }
}
