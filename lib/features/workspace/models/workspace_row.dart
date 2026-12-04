import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/notifications/notifications.dart';
import 'workspace_note.dart';

/// One row of the workspace feed: a submission card, a small row that is not
/// stored, a stored note of mine (a message), or a day label.
class WorkspaceRow {
  const WorkspaceRow.card(FormCardData this.card)
    : label = '',
      note = null,
      message = null,
      approval = null,
      api = null,
      isReceived = false;

  /// A record someone sent to me (`records.mine`), keyed `rec-<id>` like the
  /// web's.
  const WorkspaceRow.received(FormCardData this.card)
    : label = '',
      note = null,
      message = null,
      approval = null,
      api = null,
      isReceived = true;

  const WorkspaceRow.note(WorkspaceNote this.note)
    : label = '',
      card = null,
      message = null,
      approval = null,
      api = null,
      isReceived = false;

  /// A note of mine kept on the server and in SQLite.
  const WorkspaceRow.message(Message this.message)
    : label = '',
      card = null,
      note = null,
      approval = null,
      api = null,
      isReceived = false;

  const WorkspaceRow.day(this.label)
    : card = null,
      note = null,
      message = null,
      approval = null,
      api = null,
      isReceived = false;

  /// A request drawn as a card (a connection, a sign-up, an outcome...).
  const WorkspaceRow.approval(Approval this.approval)
    : label = '',
      card = null,
      note = null,
      message = null,
      api = null,
      isReceived = false;

  /// A message another system sent through the published API.
  const WorkspaceRow.api(FeedItem this.api)
    : label = '',
      card = null,
      note = null,
      message = null,
      approval = null,
      isReceived = false;

  final Approval? approval;
  final FeedItem? api;
  final FormCardData? card;
  final WorkspaceNote? note;
  final Message? message;
  final String label;
  final bool isReceived;

  String get key => card != null
      ? '${isReceived ? 'rec' : 'c'}-${card!.id}'
      : note != null
      ? 'n-${note!.id}'
      : message != null
      ? 'm-${message!.msgId}'
      : approval != null
      ? 'a-${approval!.id}'
      : api != null
      ? 'api-${api!.id}'
      : 'd-$label';
}
