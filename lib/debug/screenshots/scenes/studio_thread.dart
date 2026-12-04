import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/conversation/conversation.dart';
import '../data/studio_clock.dart';

/// A form or record card in a thread, with what its action area shows.
class StudioForm {
  const StudioForm({
    required this.data,
    required this.isSent,
    this.live = const RecordLive(),
    this.actions = const [],
    this.onEdit = false,
    this.stripLabel,
    this.note,
    this.status = MessageStatus.read,
    this.state = AppFormCardState.sent,
    this.problem,
    this.hasRecord = false,
  });

  final FormCardData data;
  final bool isSent;
  final RecordLive live;
  final List<RecordActionItem> actions;

  /// The strip shows the pencil (the author may edit this card).
  final bool onEdit;
  final String? stripLabel;
  final String? note;
  final MessageStatus status;
  final AppFormCardState state;
  final String? problem;

  /// Draws the record status block and action bar under the fields.
  final bool hasRecord;
}

/// A whole sample conversation, newest first like the real list, with the
/// lookups the bubbles need. Built by [ThreadBuilder].
class StudioThread {
  const StudioThread({
    required this.items,
    required this.originals,
    required this.reactions,
    required this.forms,
    required this.people,
    required this.isDirect,
  });

  final List<ChatItem> items;
  final Map<String, Message> originals;
  final Map<String, List<Reaction>> reactions;
  final Map<String, StudioForm> forms;
  final MentionPeople people;
  final bool isDirect;

  Message? message(String id) {
    for (final i in items) {
      if (i.message?.msgId == id) return i.message;
    }
    return null;
  }
}

/// Builds a [StudioThread] oldest first. Runs (the tail, the sender's name)
/// are worked out the way the real list does: consecutive messages of one
/// sender with no divider between.
class ThreadBuilder {
  ThreadBuilder({
    required this.convId,
    required this.me,
    required this.people,
    this.isDirect = false,
  });

  final String convId;
  final String me;
  final MentionPeople people;
  final bool isDirect;

  final _rows = <_Row>[];
  final _reactions = <String, List<Reaction>>{};
  final _forms = <String, StudioForm>{};

  /// A message, `daysAgo` days back at [hour]:[minute].
  Message msg(
    String id,
    String sender,
    String text,
    int hour,
    int minute, {
    int daysAgo = 0,
    String? replyTo,
    MessageStatus status = MessageStatus.read,
    bool isEdited = false,
    bool isEncrypted = false,
    String? failReason,
    String? decryptState,
    String? unreadableCode,
    List<Reaction> reactions = const [],
  }) {
    final ts = StudioClock.at(hour, minute, daysAgo: daysAgo);
    final m = Message(
      msgId: id,
      convId: convId,
      sender: sender,
      isMine: sender == me,
      text: text,
      ts: ts,
      status: status,
      replyTo: replyTo,
      editedTs: isEdited ? ts + 120000 : null,
      isEncrypted: isEncrypted,
      decryptState: isEncrypted ? (decryptState ?? 'ok') : null,
      unreadableCode: unreadableCode,
      failReason: failReason,
    );
    _rows.add(_Row.message(m));
    if (reactions.isNotEmpty) _reactions[id] = reactions;
    return m;
  }

  /// A form or record card, sent by [sender].
  void form(
    String id,
    String sender,
    StudioForm form,
    int hour,
    int minute, {
    int daysAgo = 0,
    List<Reaction> reactions = const [],
  }) {
    final m = Message(
      msgId: id,
      convId: convId,
      sender: sender,
      isMine: sender == me,
      text: '',
      ts: StudioClock.at(hour, minute, daysAgo: daysAgo),
      status: form.status,
      kind: 'form',
    );
    _rows.add(_Row.message(m));
    _forms[id] = form;
    if (reactions.isNotEmpty) _reactions[id] = reactions;
  }

  /// "Today", "Yesterday" or a weekday, from the day of the next message.
  void day(int daysAgo) {
    final ts = StudioClock.at(12, 0, daysAgo: daysAgo);
    _rows.add(_Row.item(ChatItem.day(ChatTime.day(ts, StudioClock.now))));
  }

  void unread(String label) => _rows.add(_Row.item(ChatItem.unread(label)));

  void system(String label, {String refId = 'sys'}) =>
      _rows.add(_Row.item(ChatItem.system(label, refId: refId)));

  void status(ChatItemKind kind) => _rows.add(_Row.item(ChatItem.status(kind)));

  StudioThread build() {
    final out = <ChatItem>[];
    final byId = <String, Message>{};
    for (final r in _rows) {
      final m = r.message;
      if (m != null) byId[m.msgId] = m;
    }
    for (var i = 0; i < _rows.length; i++) {
      final m = _rows[i].message;
      if (m == null) {
        out.add(_rows[i].item!);
        continue;
      }
      final prev = i > 0 ? _rows[i - 1].message : null;
      final next = i + 1 < _rows.length ? _rows[i + 1].message : null;
      final isFirst = prev == null || prev.sender != m.sender;
      final isLast = next == null || next.sender != m.sender;
      out.add(
        ChatItem.message(
          m,
          isFirstOfRun: isFirst,
          isLastOfRun: isLast,
          showName: !isDirect && !m.isMine && isFirst,
          isGrouped: !isDirect && !m.isMine,
          senderName: !isDirect && !m.isMine ? m.sender : '',
        ),
      );
    }
    return StudioThread(
      items: out.reversed.toList(),
      originals: {
        for (final m in byId.values)
          if (m.replyTo != null && byId[m.replyTo] != null)
            m.replyTo!: byId[m.replyTo]!,
      },
      reactions: _reactions,
      forms: _forms,
      people: people,
      isDirect: isDirect,
    );
  }
}

class _Row {
  const _Row.message(Message this.message) : item = null;
  const _Row.item(ChatItem this.item) : message = null;

  final Message? message;
  final ChatItem? item;
}

/// Small builders for the texts a thread holds.
class StudioText {
  StudioText._();

  /// A picture or file message: one tag per file, then the words.
  static String files(List<AttachmentTag> tags, [String words = '']) =>
      '${tags.map((t) => t.build()).join(' ')}${words.isEmpty ? '' : ' $words'}';

  static AttachmentTag voice(String id, int seconds) => AttachmentTag(
    kind: 'audio',
    name: VoiceNote.nameOf(seconds),
    size: '',
    url: '/uploads/studio-voice-$id.m4a',
    type: VoiceNote.mime,
    dur: seconds,
  );

  static AttachmentTag picture(int seed, {String size = '2.1 MB'}) =>
      AttachmentTag(
        kind: 'image',
        name: 'site-$seed.jpg',
        size: size,
        url: '/uploads/studio-art-$seed.jpg',
        type: 'image/jpeg',
      );

  static AttachmentTag file(String name, String size, String type) =>
      AttachmentTag(
        kind: 'file',
        name: name,
        size: size,
        url: '/uploads/studio-${name.hashCode.abs()}',
        type: type,
      );

  static const pdf = 'application/pdf';
  static const xlsx =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  static const docx =
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document';

  /// The picture seed of an image tag made by [picture].
  static int seedOf(AttachmentTag tag) =>
      int.tryParse(RegExp(r'studio-art-(\d+)').firstMatch(tag.url)?[1] ?? '') ??
      0;

  /// A forwarded message: the line the web writes before the words.
  static String forwarded(String by, String from, String words) =>
      '↪ [Forwarded by $by • from $from]: $words';
}

Reaction react(String emoji, int count, {bool isMine = false}) =>
    Reaction(emoji: emoji, count: count, isMine: isMine);
