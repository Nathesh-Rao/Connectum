import 'dart:convert';

/// How the first bytes (or the whole file) of a kind are checked, the way the
/// server's `matches_signature` does before it stores an upload.
enum ByteCheck {
  /// Starts with `%PDF-`.
  pdf,

  /// Starts with `PK\3\4` (a docx, xlsx or pptx is a zip archive).
  zip,

  /// The whole file is valid UTF-8 with no NUL byte.
  text,

  /// The picture's own signature (png, jpeg, gif, webp) as the mime lookup
  /// reads it.
  picture,
}

/// One kind of file a chat can send.
class AttachmentKind {
  const AttachmentKind({
    required this.ext,
    required this.mime,
    required this.tagKind,
    required this.maxBytes,
    required this.check,
    required this.label,
  });

  /// Lower case, no dot.
  final String ext;

  /// The content type the upload part carries and the tag shows: one the
  /// server's list takes (`chat_web_upload.erl`, `?ALLOWED_UPLOAD_TYPES`).
  /// Text kinds all go as `text/plain`: the server has no other text type.
  final String mime;

  /// `image` or `file`.
  final String tagKind;
  final int maxBytes;
  final ByteCheck check;

  /// What a person calls it ("Markdown").
  final String label;

  bool get isImage => tagKind == 'image';
}

/// The ONE table of what a chat can send: the picker, the tray, "Share to
/// Connectum" and `AttachmentRepository.describeFile` all read it, so they
/// cannot drift apart. It follows the server (`POST /upload`): documents are
/// pdf, docx, xlsx, pptx and `text/plain`; anything else answers 415. Video and
/// audio are the server's too but are not offered from the phone (their
/// limits are here so the numbers live in one place).
class AttachmentKinds {
  AttachmentKinds._();

  static const mb = 1024 * 1024;

  /// Pictures and sound.
  static const maxImageBytes = 8 * mb;
  static const maxAudioBytes = maxImageBytes;

  /// Documents, text included.
  static const maxDocumentBytes = 20 * mb;
  static const maxVideoBytes = 25 * mb;

  static const _plain = 'text/plain';

  static const _docx =
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
  static const _xlsx =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  static const _pptx =
      'application/vnd.openxmlformats-officedocument.presentationml.presentation';

  static const _documents = [
    AttachmentKind(
      ext: 'pdf',
      mime: 'application/pdf',
      tagKind: 'file',
      maxBytes: maxDocumentBytes,
      check: ByteCheck.pdf,
      label: 'PDF',
    ),
    AttachmentKind(
      ext: 'docx',
      mime: _docx,
      tagKind: 'file',
      maxBytes: maxDocumentBytes,
      check: ByteCheck.zip,
      label: 'Word',
    ),
    AttachmentKind(
      ext: 'xlsx',
      mime: _xlsx,
      tagKind: 'file',
      maxBytes: maxDocumentBytes,
      check: ByteCheck.zip,
      label: 'Excel',
    ),
    AttachmentKind(
      ext: 'pptx',
      mime: _pptx,
      tagKind: 'file',
      maxBytes: maxDocumentBytes,
      check: ByteCheck.zip,
      label: 'PowerPoint',
    ),
    AttachmentKind(
      ext: 'txt',
      mime: _plain,
      tagKind: 'file',
      maxBytes: maxDocumentBytes,
      check: ByteCheck.text,
      label: 'text',
    ),
    AttachmentKind(
      ext: 'md',
      mime: _plain,
      tagKind: 'file',
      maxBytes: maxDocumentBytes,
      check: ByteCheck.text,
      label: 'Markdown',
    ),
    AttachmentKind(
      ext: 'markdown',
      mime: _plain,
      tagKind: 'file',
      maxBytes: maxDocumentBytes,
      check: ByteCheck.text,
      label: 'Markdown',
    ),
    AttachmentKind(
      ext: 'csv',
      mime: _plain,
      tagKind: 'file',
      maxBytes: maxDocumentBytes,
      check: ByteCheck.text,
      label: 'CSV',
    ),
    AttachmentKind(
      ext: 'tsv',
      mime: _plain,
      tagKind: 'file',
      maxBytes: maxDocumentBytes,
      check: ByteCheck.text,
      label: 'TSV',
    ),
    AttachmentKind(
      ext: 'json',
      mime: _plain,
      tagKind: 'file',
      maxBytes: maxDocumentBytes,
      check: ByteCheck.text,
      label: 'JSON',
    ),
    AttachmentKind(
      ext: 'rtf',
      mime: _plain,
      tagKind: 'file',
      maxBytes: maxDocumentBytes,
      check: ByteCheck.text,
      label: 'RTF',
    ),
    AttachmentKind(
      ext: 'log',
      mime: _plain,
      tagKind: 'file',
      maxBytes: maxDocumentBytes,
      check: ByteCheck.text,
      label: 'log',
    ),
    AttachmentKind(
      ext: 'yaml',
      mime: _plain,
      tagKind: 'file',
      maxBytes: maxDocumentBytes,
      check: ByteCheck.text,
      label: 'YAML',
    ),
    AttachmentKind(
      ext: 'yml',
      mime: _plain,
      tagKind: 'file',
      maxBytes: maxDocumentBytes,
      check: ByteCheck.text,
      label: 'YAML',
    ),
  ];

  static const _photos = [
    AttachmentKind(
      ext: 'jpg',
      mime: 'image/jpeg',
      tagKind: 'image',
      maxBytes: maxImageBytes,
      check: ByteCheck.picture,
      label: 'JPEG',
    ),
    AttachmentKind(
      ext: 'jpeg',
      mime: 'image/jpeg',
      tagKind: 'image',
      maxBytes: maxImageBytes,
      check: ByteCheck.picture,
      label: 'JPEG',
    ),
    AttachmentKind(
      ext: 'png',
      mime: 'image/png',
      tagKind: 'image',
      maxBytes: maxImageBytes,
      check: ByteCheck.picture,
      label: 'PNG',
    ),
    AttachmentKind(
      ext: 'webp',
      mime: 'image/webp',
      tagKind: 'image',
      maxBytes: maxImageBytes,
      check: ByteCheck.picture,
      label: 'WebP',
    ),
    AttachmentKind(
      ext: 'gif',
      mime: 'image/gif',
      tagKind: 'image',
      maxBytes: maxImageBytes,
      check: ByteCheck.picture,
      label: 'GIF',
    ),
  ];

  /// Every kind that can be sent, documents then pictures.
  static const all = [..._documents, ..._photos];

  /// The extensions the document picker offers.
  static List<String> get documentExtensions => [
    for (final k in _documents) k.ext,
  ];

  /// The kind of a file name (its last extension), or null.
  static AttachmentKind? ofName(String name) {
    final i = name.lastIndexOf('.');
    if (i < 0 || i == name.length - 1) return null;
    return ofExtension(name.substring(i + 1));
  }

  static AttachmentKind? ofExtension(String ext) {
    final e = ext.toLowerCase();
    for (final k in all) {
      if (k.ext == e) return k;
    }
    return null;
  }

  /// The document kind of [ext] (never a picture), or null.
  static AttachmentKind? documentOf(String ext) {
    final e = ext.toLowerCase();
    for (final k in _documents) {
      if (k.ext == e) return k;
    }
    return null;
  }

  /// The limit of a tag kind (`image`, `audio`, `video`, `file`).
  static int limitOfTagKind(String kind) => switch (kind) {
    'video' => maxVideoBytes,
    'image' || 'audio' => maxImageBytes,
    _ => maxDocumentBytes,
  };

  /// "8 MB", "20 MB".
  static String limitText(String tagKind) =>
      '${limitOfTagKind(tagKind) ~/ mb} MB';

  /// The sentence for a kind that is not on the list.
  static const onlyDocuments =
      'Only PDF, Word, Excel, PowerPoint (.docx, .xlsx, .pptx), Markdown, CSV, JSON or text files can be sent.';

  /// The reason a file kind that is NOT sent is refused, as the end of the
  /// sentence `"<name>" <reason>`; null for an extension nothing is known about
  /// (the caller uses [onlyDocuments]). These stay refused even if a server
  /// were to take them: they can run code or open as a web page.
  static String? refusalOf(String ext) {
    final e = ext.toLowerCase();
    if (_code.contains(e)) {
      return "can run code on a phone or computer, so it can't be sent";
    }
    if (_webPage.contains(e)) {
      return 'opens as a web page, which the app never shows, so it '
          "can't be sent";
    }
    if (_archives.contains(e)) {
      return "is an archive, and the server doesn't take archives";
    }
    if (_oldOffice.contains(e)) {
      return "is an old Office file; the server takes only .docx, .xlsx and .pptx (save it in the newer format)";
    }
    if (_media.contains(e)) {
      return "is a video or sound file, which can't be attached from the phone's files";
    }
    return null;
  }

  static const _code = {
    'apk',
    'aab',
    'xapk',
    'exe',
    'msi',
    'bat',
    'cmd',
    'com',
    'sh',
    'bash',
    'zsh',
    'jar',
    'dmg',
    'app',
    'pkg',
    'ipa',
    'deb',
    'rpm',
    'scr',
    'ps1',
    'vbs',
    'js',
    'mjs',
    'wsf',
    'lnk',
    'dll',
    'so',
    'bin',
    'run',
    'command',
    'py',
    'pl',
    'rb',
    'php',
    'jsp',
    'swf',
  };
  static const _webPage = {
    'html',
    'htm',
    'xhtml',
    'shtml',
    'svg',
    'xml',
    'mhtml',
  };
  static const _archives = {
    'zip',
    'rar',
    '7z',
    'tar',
    'gz',
    'tgz',
    'bz2',
    'xz',
    'iso',
  };
  static const _oldOffice = {
    'doc',
    'dot',
    'xls',
    'xlt',
    'ppt',
    'pps',
    'odt',
    'ods',
    'odp',
    'pages',
    'numbers',
    'key',
  };
  static const _media = {
    'mp4',
    'mov',
    'm4v',
    'webm',
    'mkv',
    'avi',
    'mp3',
    'm4a',
    'wav',
    'ogg',
    'aac',
    'flac',
  };

  /// Whether the first bytes [head] fit [check] for the kinds that are read
  /// from the head alone (`pdf`, `zip`). `text` needs the whole file: see
  /// [isPlainText] and [isPlainTextStream]. `picture` is judged by the mime
  /// lookup, not here.
  static bool headFits(ByteCheck check, List<int> head) {
    bool starts(List<int> magic) =>
        head.length >= magic.length &&
        [
          for (var i = 0; i < magic.length; i++) head[i] == magic[i],
        ].every((b) => b);
    return switch (check) {
      ByteCheck.pdf => starts([0x25, 0x50, 0x44, 0x46, 0x2D]),
      ByteCheck.zip => starts([0x50, 0x4B, 0x03, 0x04]),
      ByteCheck.text => !head.contains(0),
      ByteCheck.picture => true,
    };
  }

  /// The server's text rule on bytes held in memory: valid UTF-8, no NUL.
  static bool isPlainText(List<int> bytes) {
    if (bytes.contains(0)) return false;
    try {
      utf8.decode(bytes);
      return true;
    } on FormatException {
      return false;
    }
  }

  /// The same rule on a file read in pieces (a text file may be 20 MB).
  static Future<bool> isPlainTextStream(Stream<List<int>> chunks) async {
    try {
      await chunks
          .map((c) {
            if (c.contains(0)) throw const FormatException('NUL');
            return c;
          })
          .transform(utf8.decoder)
          .drain<void>();
      return true;
    } on FormatException {
      return false;
    }
  }
}
