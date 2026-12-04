import 'package:connectum/core/utils/utils.dart';

import '../e2e/e2e_texts.dart';
import 'form_card.dart';
import 'link_preview.dart';
import 'message.dart';
import 'message_mark.dart';

/// What a short preview of a message is about.
enum PreviewType {
  text,
  photo,
  video,
  voice,
  file,
  files,
  link,
  form,
  deleted,
  unreadable,
  decrypting,
  unknown,
}

/// A message read once for every place that shows it in a line or two: the
/// pinned bar, the pinned and saved lists, the reply quote and the chat list.
/// Pure; it never carries tags, addresses or keys in its words.
class MessagePreview {
  const MessagePreview({
    required this.type,
    this.words = '',
    this.files = const [],
    this.isForwarded = false,
    this.formTitle = '',
    this.formStatus = '',
    this.linkTitle = '',
  });

  final PreviewType type;

  /// The person's own words (a caption), on one line without formatting
  /// marks; empty when there are none.
  final String words;
  final List<AttachmentTag> files;
  final bool isForwarded;
  final String formTitle;
  final String formStatus;
  final String linkTitle;

  AttachmentTag? get file => files.firstOrNull;

  /// The first picture of the message, for its thumbnail.
  AttachmentTag? get image => files.where((f) => f.isImage).firstOrNull;

  /// The main line. Never empty.
  String get title => switch (type) {
    PreviewType.deleted => AppTexts.previewDeleted,
    PreviewType.unreadable => AppTexts.previewUnreadable,
    PreviewType.decrypting => AppTexts.previewDecrypting,
    PreviewType.text => words.isEmpty ? AppTexts.previewMessage : words,
    PreviewType.photo => words.isEmpty ? AppTexts.previewPhoto : words,
    PreviewType.video => words.isEmpty ? AppTexts.previewVideo : words,
    PreviewType.voice => _audioTitle,
    PreviewType.file =>
      (file?.name ?? '').isEmpty ? AppTexts.previewFile : file!.name,
    PreviewType.files =>
      words.isEmpty ? AttachmentMessage.countLabel(files.length) : words,
    PreviewType.link => linkTitle.isEmpty ? words : linkTitle,
    PreviewType.form => formTitle.isEmpty ? AppTexts.previewForm : formTitle,
    PreviewType.unknown => words.isEmpty ? AppTexts.previewMessage : words,
  };

  /// A recording is "Voice message"; another audio file keeps its name.
  String get _audioTitle {
    final name = file?.name ?? '';
    final isRecording =
        name.isEmpty ||
        name.startsWith('Voice note') ||
        name.toLowerCase().startsWith('voice');
    return isRecording ? VoiceTexts.quoteLabel(null) : name;
  }

  /// The small second fact: a length, a size or a status. Null when none.
  String? get detail {
    final value = switch (type) {
      PreviewType.voice => switch (file?.seconds) {
        final s? => VoiceNote.clock(s),
        null => file?.size ?? '',
      },
      PreviewType.file || PreviewType.video => file?.size ?? '',
      PreviewType.form => formStatus,
      _ => '',
    };
    return value.isEmpty ? null : value;
  }

  static final _bareLink = RegExp(r'^https?://\S+$', caseSensitive: false);

  /// Reads a message's text and the facts around it.
  static MessagePreview of({
    required String text,
    String kind = 'chat',
    LinkPreview? linkPreview,
    FormCardData? form,
    String? formStatus,
    bool isDeleted = false,
    bool isUnreadable = false,
    bool isDecrypting = false,
  }) {
    if (isDeleted) return const MessagePreview(type: PreviewType.deleted);
    if (isDecrypting) return const MessagePreview(type: PreviewType.decrypting);
    if (isUnreadable || text.startsWith('e2e1:')) {
      return const MessagePreview(type: PreviewType.unreadable);
    }
    if (kind == 'form') {
      return MessagePreview(
        type: PreviewType.form,
        formTitle: form?.caption ?? PlainLine.of(text),
        formStatus: formStatus ?? form?.record?.status ?? form?.status ?? '',
        isForwarded: form?.isForwarded ?? false,
      );
    }
    final forwarded = ForwardedText.parse(text);
    final message = AttachmentMessage.parse(forwarded.text);
    final isForwarded = forwarded.isForwarded;
    final isKnown = kind.isEmpty || kind == 'chat';
    if (message.hasFiles) {
      final first = message.files.first;
      // A forwarded file repeats its name as the words, as the web's does.
      final isNameOnly = message.words == first.name;
      final words = isNameOnly ? '' : PlainLine.of(message.words);
      final type = message.files.length > 1
          ? PreviewType.files
          : first.isUnreadable
          ? PreviewType.unreadable
          : switch (first.kind) {
              'image' => PreviewType.photo,
              'video' => PreviewType.video,
              'audio' => PreviewType.voice,
              _ => PreviewType.file,
            };
      return MessagePreview(
        type: type,
        words: words,
        files: message.files,
        isForwarded: isForwarded,
      );
    }
    final words = PlainLine.of(forwarded.text);
    if (!isKnown) {
      return MessagePreview(type: PreviewType.unknown, words: words);
    }
    if (linkPreview != null && _bareLink.hasMatch(forwarded.text.trim())) {
      return MessagePreview(
        type: PreviewType.link,
        words: words,
        linkTitle: PlainLine.of(linkPreview.title),
        isForwarded: isForwarded,
      );
    }
    return MessagePreview(
      type: PreviewType.text,
      words: words,
      isForwarded: isForwarded,
    );
  }

  /// A message that is on the phone. [formStatus] is the record's live status
  /// when the caller knows it.
  static MessagePreview ofMessage(Message m, {String? formStatus}) => of(
    text: m.text,
    kind: m.kind,
    linkPreview: m.linkPreview,
    form: m.kind == 'form' ? FormCardData.fromMessage(m) : null,
    formStatus: formStatus,
    isDeleted: m.isDeleted,
    isUnreadable: m.isEncryptedUnsupported && !m.isDecrypting,
    isDecrypting: m.isDecrypting,
  );

  /// A pinned or saved message the phone does not hold: what the server gave.
  static MessagePreview ofMark(MessageMark mark) {
    if (mark.isSealed) {
      return const MessagePreview(type: PreviewType.unreadable);
    }
    if (mark.preview.isEmpty && mark.body.isEmpty) {
      return const MessagePreview(type: PreviewType.unknown);
    }
    return of(
      text: mark.preview.isEmpty ? mark.body : mark.preview,
      kind: mark.msgKind,
    );
  }

  /// The line a reply quotes of [original].
  static String quoteLine(Message original) {
    if (original.isEncryptedUnsupported) {
      return !original.isDecrypting &&
              UnreadableReason.of(original.unreadableCode) != null
          ? E2eTexts.waitingShort
          : "Can't be read on this device";
    }
    return AttachmentMessage.quoteOf(ForwardedText.parse(original.text).text);
  }
}
