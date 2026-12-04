import 'dart:convert';

/// The server's preview of a link in a message (`previewUrl`, `previewTitle`,
/// `previewDescription`, `previewImage`), in a history item or a
/// `*link_preview` event.
class LinkPreview {
  const LinkPreview({
    required this.url,
    this.title = '',
    this.description = '',
    this.image = '',
  });

  final String url;
  final String title;
  final String description;

  /// The picture's address, kept as received; the app does not fetch it.
  final String image;

  /// The host, for the card's last line.
  String get host => Uri.tryParse(url)?.host ?? '';

  /// Only a web address may be opened.
  bool get canOpen {
    final scheme = Uri.tryParse(url)?.scheme;
    return scheme == 'https' || scheme == 'http';
  }

  /// Null when the map carries no preview (the server sends empty strings).
  static LinkPreview? tryParse(Object? raw) {
    if (raw is! Map) return null;
    String text(Object? v) => v is String ? v.trim() : '';
    final url = text(raw['previewUrl']);
    final title = text(raw['previewTitle']);
    if (url.isEmpty && title.isEmpty) return null;
    return LinkPreview(
      url: url,
      title: title,
      description: text(raw['previewDescription']),
      image: text(raw['previewImage']),
    );
  }

  static LinkPreview? fromColumn(String? json) {
    if (json == null || json.isEmpty) return null;
    try {
      return tryParse(jsonDecode(json));
    } on FormatException {
      return null;
    }
  }

  String toColumn() => jsonEncode({
    'previewUrl': url,
    'previewTitle': title,
    'previewDescription': description,
    'previewImage': image,
  });
}
