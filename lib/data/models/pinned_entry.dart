import 'message_preview.dart';

/// One pinned message as the bar and the list show it.
class PinnedEntry {
  const PinnedEntry({
    required this.msgId,
    required this.preview,
    required this.pinnedBy,
    this.senderName = '',
    this.ts = 0,
  });

  final String msgId;
  final MessagePreview preview;

  /// Who pinned it, as shown ("You" or a name); empty when unknown.
  final String pinnedBy;
  final String senderName;
  final int ts;
}
