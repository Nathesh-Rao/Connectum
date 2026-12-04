import 'ids.dart';

/// The marks of one message: saved (mine alone) and pinned. What shows is the
/// person's last wish when it has not reached the server yet ([wantSaved],
/// [wantPinned]), else what the server said.
class MessageMark {
  const MessageMark({
    required this.convId,
    required this.msgId,
    this.isConfirmedSaved = false,
    this.isConfirmedPinned = false,
    this.wantSaved,
    this.wantPinned,
    this.pinnedBy = '',
    this.pinnedTs = 0,
    this.savedTs = 0,
    this.preview = '',
    this.sender = '',
    this.msgTs = 0,
    this.msgKind = '',
    this.body = '',
  });

  final String convId;
  final String msgId;
  final bool isConfirmedSaved;
  final bool isConfirmedPinned;

  /// A save or unsave that waits to reach the server (null: none).
  final bool? wantSaved;
  final bool? wantPinned;
  final String pinnedBy;
  final int pinnedTs;
  final int savedTs;

  /// The readable text the server gave with a pin or a saved item (opened
  /// here when it was an envelope; empty when it could not be, or there is
  /// none). The message's own row wins when it is on the phone.
  final String preview;

  /// Who wrote it, when, and its kind, as the server said; empty until a pin
  /// or saved read.
  final String sender;
  final int msgTs;
  final String msgKind;

  /// The text as the server sent it (an envelope stays one).
  final String body;

  /// An envelope this phone could not open.
  bool get isSealed => preview.isEmpty && body.startsWith('e2e1:');

  bool get isSaved => wantSaved ?? isConfirmedSaved;
  bool get isPinned => wantPinned ?? isConfirmedPinned;
  bool get isWaiting => wantSaved != null || wantPinned != null;

  factory MessageMark.fromRow(Map<String, Object?> r) => MessageMark(
    convId: idText(r['conv_id']),
    msgId: idText(r['msg_id']),
    isConfirmedSaved: intOf(r['is_saved']) == 1,
    isConfirmedPinned: intOf(r['is_pinned']) == 1,
    wantSaved: r['want_saved'] == null ? null : intOf(r['want_saved']) == 1,
    wantPinned: r['want_pinned'] == null ? null : intOf(r['want_pinned']) == 1,
    pinnedBy: idText(r['pinned_by']),
    pinnedTs: intOf(r['pinned_ts']),
    savedTs: intOf(r['saved_ts']),
    preview: idText(r['preview']),
    sender: idText(r['sender']),
    msgTs: intOf(r['msg_ts']),
    msgKind: idText(r['msg_kind']),
    body: idText(r['body']),
  );
}
