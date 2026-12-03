import 'dart:convert';

/// The name a saved file gets on the phone. A name that came with a message is
/// never trusted: it can't leave the target folder, hide itself or lose its
/// extension. Pure.
class SaveName {
  SaveName._();

  static const maxLength = 80;
  static const maxBytes = 180;
  static const fallback = 'file';

  // Path and shell characters, control characters, and the marks that make a
  // name read backwards ("gpj.exe" shown as "exe.jpg").
  static final _unsafe = RegExp(
    '[\\x00-\\x1F\\x7F<>:"|?*\\u200B-\\u200F\\u202A-\\u202E\\u2066-\\u2069\\uFEFF]',
  );
  static final _extension = RegExp(r'^[A-Za-z0-9]{1,10}$');

  /// [raw] as a plain file name. [fallbackExtension] (from the stored copy) is
  /// added when the name has none.
  static String clean(String raw, {String fallbackExtension = ''}) {
    final last = raw.split(RegExp(r'[/\\]')).last;
    final plain = last
        .replaceAll(_unsafe, '_')
        .replaceAll(RegExp(r'^[.\s]+'), '')
        .replaceAll(RegExp(r'[.\s]+$'), '');
    var (stem, ext) = split(plain);
    if (ext.isEmpty && _extension.hasMatch(fallbackExtension)) {
      ext = fallbackExtension.toLowerCase();
    }
    stem = stem.replaceAll(RegExp(r'[.\s]+$'), '');
    if (stem.isEmpty) stem = fallback;
    return _join(stem, '', ext);
  }

  /// The stem and the extension (without its dot; empty when there is none).
  static (String, String) split(String name) {
    final dot = name.lastIndexOf('.');
    if (dot <= 0) return (name, '');
    final ext = name.substring(dot + 1);
    return _extension.hasMatch(ext)
        ? (name.substring(0, dot), ext)
        : (name, '');
  }

  /// [name], or `name (1)`, `name (2)`... when [taken] holds it. Case does not
  /// tell two names apart.
  static String unique(String name, Iterable<String> taken) {
    final held = {for (final t in taken) t.toLowerCase()};
    if (!held.contains(name.toLowerCase())) return name;
    final (stem, ext) = split(name);
    for (var i = 1; ; i++) {
      final next = _join(stem, ' ($i)', ext);
      if (!held.contains(next.toLowerCase())) return next;
    }
  }

  /// Within the limits, by cutting the stem: the number and the extension stay.
  static String _join(String stem, String number, String ext) {
    final tail = '$number${ext.isEmpty ? '' : '.$ext'}';
    final runes = stem.runes.toList();
    var keep = runes.length;
    String built() => '${String.fromCharCodes(runes.take(keep))}$tail';
    while (keep > 1 &&
        (keep + tail.length > maxLength ||
            utf8.encode(built()).length > maxBytes)) {
      keep--;
    }
    return built();
  }
}
