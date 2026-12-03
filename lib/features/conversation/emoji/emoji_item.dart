/// One emoji of the bundled data (`assets/emoji/emoji.json`).
class EmojiItem {
  EmojiItem({
    required this.emoji,
    required this.label,
    required this.tab,
    required this.order,
    String tags = '',
    this.skins,
  }) : labelLower = label.toLowerCase(),
       tagWords = tags.isEmpty ? const [] : tags.toLowerCase().split(' '),
       labelWords = label.toLowerCase().split(RegExp(r'[\s:,]+'));

  final String emoji;
  final String label;

  /// Index into [EmojiData.tabs]: 0 smileys and people ... 7 flags.
  final int tab;

  /// Position in the data (the Unicode order).
  final int order;

  final String labelLower;
  final List<String> labelWords;
  final List<String> tagWords;

  /// The five skin-tone variants (light to dark), or null.
  final List<String>? skins;

  bool get hasTones => skins != null;

  /// The emoji in tone 1..5; the default for 0, an unknown tone or an emoji
  /// without tones.
  String withTone(int tone) {
    final s = skins;
    if (s == null || tone < 1 || tone > s.length) return emoji;
    return s[tone - 1];
  }

  static EmojiItem? tryParse(Object? raw, int order) {
    if (raw is! Map) return null;
    final e = raw['e'];
    final l = raw['l'];
    final g = raw['g'];
    if (e is! String || e.isEmpty || l is! String || g is! int) return null;
    final t = raw['t'];
    final s = raw['s'];
    final skins = s is List && s.length == 5 && s.every((x) => x is String)
        ? s.cast<String>()
        : null;
    return EmojiItem(
      emoji: e,
      label: l,
      tab: g,
      order: order,
      tags: t is String ? t : '',
      skins: skins,
    );
  }
}
