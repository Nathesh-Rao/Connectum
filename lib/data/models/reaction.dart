import 'dart:convert';

import 'ids.dart';

/// One emoji under a message: how many people used it and whether I did.
class Reaction {
  const Reaction({
    required this.emoji,
    required this.count,
    required this.isMine,
  });

  /// The quick row of the reaction bar, then the ones the web adds.
  static const quick = ['👍', '❤️', '😂', '😮', '😢', '🙏', '👏'];
  static const more = ['🔥', '🎉', '💯', '🚀', '✨', '🤝', '🥰', '🤩', '👀'];

  final String emoji;
  final int count;
  final bool isMine;

  /// The stored `[{user, emoji}]` grouped by emoji, oldest first (the server
  /// lists the newest first). A bad or empty value gives an empty list.
  static List<Reaction> parse(String? json, String me) {
    if (json == null || json.isEmpty || json == '[]') return const [];
    final Object? data;
    try {
      data = jsonDecode(json);
    } on FormatException {
      return const [];
    }
    if (data is! List) return const [];
    final counts = <String, int>{};
    final mine = <String>{};
    for (final item in data.reversed) {
      if (item is! Map) continue;
      final emoji = idText(item['emoji']);
      if (emoji.isEmpty) continue;
      counts[emoji] = (counts[emoji] ?? 0) + 1;
      if (idText(item['user']).toLowerCase() == me) mine.add(emoji);
    }
    return [
      for (final e in counts.entries)
        Reaction(emoji: e.key, count: e.value, isMine: mine.contains(e.key)),
    ];
  }

  /// The emoji [me] holds in the stored `[{user, emoji}]` (one per person
  /// since 27 Nov 2026; older messages may still hold several).
  static Set<String> mineOf(String? json, String me) => {
    for (final item in _items(json))
      if (idText(item['user']).toLowerCase() == me) idText(item['emoji']),
  };

  /// The stored list after my tap on [emoji], as the server keeps it: the
  /// same emoji again removes mine; a different one REPLACES everything I
  /// held; other people's entries are never touched. Newest first.
  static String applyMine(String? json, String me, String emoji) {
    final items = _items(json);
    bool isMine(Map<String, dynamic> i) =>
        idText(i['user']).toLowerCase() == me;
    final isRemoval = items.any(
      (i) => isMine(i) && idText(i['emoji']) == emoji,
    );
    final next = <Map<String, dynamic>>[
      if (!isRemoval) {'user': me, 'emoji': emoji},
      for (final i in items)
        if (!(isMine(i) && (!isRemoval || idText(i['emoji']) == emoji))) i,
    ];
    return jsonEncode(next);
  }

  /// [json] with my entries swapped for exactly [emojis] (what I expect the
  /// server to hold), others untouched.
  static String withMine(String? json, String me, Set<String> emojis) {
    final next = <Map<String, dynamic>>[
      for (final e in emojis) {'user': me, 'emoji': e},
      for (final i in _items(json))
        if (idText(i['user']).toLowerCase() != me) i,
    ];
    return jsonEncode(next);
  }

  static List<Map<String, dynamic>> _items(String? json) {
    if (json == null || json.isEmpty) return const [];
    final Object? data;
    try {
      data = jsonDecode(json);
    } on FormatException {
      return const [];
    }
    if (data is! List) return const [];
    return [
      for (final item in data)
        if (item is Map) item.cast<String, dynamic>(),
    ];
  }
}
