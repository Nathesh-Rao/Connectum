import 'dart:convert';

import '../config/app_config.dart';
import '../network/api_endpoints.dart';
import 'voice_note.dart';
import 'voice_texts.dart';

/// The `[ATTACHMENT:{...}]` text the web chat uses to carry a file. The server
/// never reads it: it is an ordinary message of at most 2000 characters. This
/// is the only place a tag is built or parsed.
class AttachmentTag {
  const AttachmentTag({
    required this.kind,
    required this.name,
    required this.size,
    required this.url,
    required this.type,
    this.e2eKey,
    this.e2eIv,
    this.dur,
  });

  static const maxLength = 2000;
  static const kinds = {'image', 'video', 'audio', 'file'};

  final String kind;
  final String name;

  /// Human readable, "1.2 MB", or empty when unknown.
  final String size;

  /// Relative `/uploads/<name>` as the upload answered it.
  final String url;
  final String type;

  /// Base64url key and iv of an encrypted blob (`e2e` in the tag); both or
  /// neither. They are only ever put in a tag that travels inside an envelope.
  final String? e2eKey;
  final String? e2eIv;

  /// Whole seconds of a voice message: the optional `dur` key
  /// (docs/E2E_ATTACHMENTS.md). The web sends none.
  final int? dur;

  bool get isImage => kind == 'image';

  /// Every audio file is drawn and played as a voice message, as on the web.
  bool get isVoice => kind == VoiceNote.tagKind;

  /// The length of a voice message when the tag says it: `dur`, else the
  /// "(m:ss)" the web puts in the name. Null for any other file.
  int? get seconds => isVoice ? dur ?? VoiceNote.secondsInName(name) : null;

  /// The url points at an encrypted blob that [e2eKey] and [e2eIv] open.
  bool get isEncrypted => e2eKey != null && e2eIv != null;

  /// A blob url without a usable key: it can never be opened.
  bool get isUnreadable => !isEncrypted && url.endsWith('.e2e');

  /// The file's absolute address, only when it is a chat upload on this
  /// server. Any other host is refused rather than fetched.
  String? get resolvedUrl {
    final origin = AppConfig.baseUrl.replaceAll(RegExp(r'/+$'), '');
    if (origin.isEmpty) return null;
    if (_isUploadPath(url)) return '$origin$url';
    if (url.startsWith('$origin/') &&
        _isUploadPath(url.substring(origin.length))) {
      return url;
    }
    return null;
  }

  static bool _isUploadPath(String path) =>
      path.startsWith(ApiEndpoints.uploadsPrefix) &&
      path.length > ApiEndpoints.uploadsPrefix.length &&
      !path.contains('..') &&
      !path.contains('\\');

  /// The tag as the web builds it: key order `kind, name, size, url, type`,
  /// then `e2e` for an encrypted blob.
  /// Throws a [FormatException] when [url] is empty (a tag without a file is
  /// never sent) or the tag cannot fit in [maxLength], even with a shortened
  /// name.
  String build() {
    if (url.isEmpty) throw const FormatException('Attachment has no url');
    var shown = name.replaceAll('}]', '_');
    while (true) {
      final text =
          '[ATTACHMENT:${jsonEncode({
            'kind': kind,
            'name': shown,
            'size': size,
            'url': url,
            'type': type,
            'dur': ?dur,
            if (isEncrypted) 'e2e': {'key': e2eKey, 'iv': e2eIv},
          })}]';
      if (text.length <= maxLength) return text;
      if (shown.length <= 1) {
        throw const FormatException('Attachment tag too long');
      }
      shown = shown.substring(0, shown.length ~/ 2);
    }
  }

  /// "1.2 MB", "340 KB", "12 B".
  static String sizeText(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// One tag's JSON as a file; null when it is not a usable description (not
  /// an object, no address). An unknown or missing kind is a plain file.
  static AttachmentTag? _fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = json['kind'];
    final url = json['url'];
    if (url is! String || url.isEmpty) return null;
    final name = json['name'];
    final size = json['size'];
    final type = json['type'];
    final e2e = json['e2e'];
    final key = e2e is Map ? e2e['key'] : null;
    final iv = e2e is Map ? e2e['iv'] : null;
    final dur = json['dur'];
    final hasKey = key is String && key.isNotEmpty;
    final hasIv = iv is String && iv.isNotEmpty;
    return AttachmentTag(
      kind: kind is String && kinds.contains(kind) ? kind : 'file',
      name: name is String ? name : '',
      size: size is String
          ? size
          : size is num
          ? sizeText(size.toInt())
          : '',
      url: url,
      type: type is String ? type : '',
      e2eKey: hasKey && hasIv ? key : null,
      e2eIv: hasKey && hasIv ? iv : null,
      dur: dur is num && dur.isFinite && dur > 0 ? dur.round() : null,
    );
  }

  /// What a short label says for this one file (chat list, quote, search).
  String get label => switch (kind) {
    'image' => 'Photo',
    'video' => 'Video',
    'audio' => VoiceTexts.listLabel(seconds),
    _ => name.isEmpty ? 'File' : name,
  };
}

/// A message text read once: the words and every file, in order. This is the
/// only place a received `[ATTACHMENT:{...}]` text is parsed (the web's
/// `readTags`). A tag whose JSON is not usable stays in the words. There is no
/// cap on the number of tags read: the server refuses more than 10, and a
/// message that arrives with more shows all that parse.
class AttachmentMessage {
  const AttachmentMessage({
    required this.words,
    required this.files,
    required this.tags,
  });

  // A match never runs over the start of the next tag, so a broken tag
  // cannot swallow a good one after it.
  static final _pattern = RegExp(
    r'\[ATTACHMENT:(\{(?:(?!\[ATTACHMENT:).)*?\})\]',
  );

  /// What is left of the text after the valid tags are removed, trimmed.
  final String words;

  /// The files, in the order of their tags.
  final List<AttachmentTag> files;

  /// The tags as received, one for each of [files]; an edit sends them again.
  final List<String> tags;

  bool get hasFiles => files.isNotEmpty;

  /// A message with several files (the one an edit may change the words of).
  bool get isMany => files.length > 1;

  /// A file that can never be opened: a blob address without a key.
  bool get hasUnreadable => files.any((f) => f.isUnreadable);

  static const maxFiles = 10;

  /// "3 attachments", "1 attachment".
  static String countLabel(int n) =>
      '$n ${n == 1 ? 'attachment' : 'attachments'}';

  static AttachmentMessage parse(String text) {
    final files = <AttachmentTag>[];
    final tags = <String>[];
    final rest = StringBuffer();
    var from = 0;
    for (final m in _pattern.allMatches(text)) {
      AttachmentTag? file;
      try {
        file = AttachmentTag._fromJson(jsonDecode(m.group(1)!));
      } on FormatException {
        file = null;
      }
      if (file == null) continue;
      files.add(file);
      tags.add(m.group(0)!);
      var piece = text.substring(from, m.start);
      // Removing a tag between two spaces must not leave two.
      if (rest.isNotEmpty && piece.startsWith(RegExp(r'\s'))) {
        final soFar = rest.toString();
        if (soFar.endsWith(' ')) piece = piece.trimLeft();
      }
      rest.write(piece);
      from = m.end;
    }
    if (files.isEmpty) {
      return AttachmentMessage(
        words: text.trim(),
        files: const [],
        tags: const [],
      );
    }
    var tail = text.substring(from);
    if (rest.toString().endsWith(' ') && tail.startsWith(' ')) {
      tail = tail.trimLeft();
    }
    rest.write(tail);
    return AttachmentMessage(
      words: rest.toString().trim(),
      files: List.unmodifiable(files),
      tags: List.unmodifiable(tags),
    );
  }

  /// The short line for a chat row, a reply quote, a notification or a note
  /// bar: the words when there are any, else the one file's label, else "N
  /// attachments". Null when [text] carries no file (the caller shows [text]).
  static String? previewOf(String text) {
    final m = parse(text);
    if (!m.hasFiles) return null;
    if (m.words.isNotEmpty) return m.words;
    return m.files.length == 1
        ? m.files.first.label
        : countLabel(m.files.length);
  }

  /// [text] as a short line: [previewOf] or the text itself.
  static String shortOf(String text) => previewOf(text) ?? text;

  /// The voice message [text] is, when it is nothing else: one audio file
  /// and no words of its own (a forward repeats the file's name as the words,
  /// as the web's does). Its previews carry a microphone.
  static AttachmentTag? voiceOf(String text) {
    final m = parse(text);
    if (m.files.length != 1) return null;
    final file = m.files.first;
    if (!file.isVoice) return null;
    return m.words.isEmpty || m.words == file.name ? file : null;
  }

  /// The line a reply quotes: "Voice message (0:05)" for a voice message,
  /// else [shortOf].
  static String quoteOf(String text) => switch (voiceOf(text)) {
    final v? => VoiceTexts.quoteLabel(v.seconds),
    null => shortOf(text),
  };

  /// What local search may match: the words and the file names, never the
  /// tags, addresses or keys.
  static String searchText(String text) {
    final m = parse(text);
    if (!m.hasFiles) return text;
    return [
      m.words,
      for (final f in m.files) f.name,
    ].where((s) => s.isNotEmpty).join(' ');
  }

  /// What Copy puts on the clipboard: the words only (the text itself when it
  /// has no file). Empty when there is nothing to copy.
  static String copyText(String text) {
    final m = parse(text);
    return m.hasFiles ? m.words : text;
  }

  /// Whether [line] is within the server's length rule: [max] characters, or
  /// longer only when it carries valid tags and its words and each tag are
  /// within [max] (docs/CHAT_PROTOCOL.md, "One message, several files").
  static bool fitsLine(String line, int max) {
    if (line.length <= max) return true;
    final m = parse(line);
    return m.hasFiles &&
        m.words.length <= max &&
        m.tags.every((t) => t.length <= max);
  }

  /// The text of an edit: [newWords] and the same tags again, in the order
  /// received. An edit changes the words, never the files.
  String withWords(String newWords) => compose(newWords, tags);

  /// The text of ONE message: the words (may be empty), then every tag, in
  /// order, with no separator (the web's `wireTextOf`).
  static String compose(String words, List<String> tags) {
    final w = words.trim();
    final all = tags.join();
    return w.isEmpty ? all : '$w $all';
  }
}
