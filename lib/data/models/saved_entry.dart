import 'message.dart';
import 'message_mark.dart';

/// One saved message of the list: its mark, and the message's own row when
/// the phone holds it.
class SavedEntry {
  const SavedEntry({required this.mark, this.message});

  final MessageMark mark;
  final Message? message;

  String get msgId => mark.msgId;
  String get convId => mark.convId.isNotEmpty
      ? mark.convId
      : message?.convId ?? '';
  String get sender => message?.sender ?? mark.sender;
  int get ts => message?.ts ?? mark.msgTs;
}
