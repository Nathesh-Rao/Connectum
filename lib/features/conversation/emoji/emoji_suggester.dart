import 'package:connectum/data/repositories/repositories.dart';
import 'emoji_aliases.dart';
import 'emoji_data.dart';
import 'emoji_item.dart';
import 'emoji_text.dart';

/// The emoji offered for the word before the caret: [items] best first (the
/// first goes on the button).
class EmojiSuggestion {
  const EmojiSuggestion(this.word, this.items);

  final EmojiWord word;
  final List<EmojiItem> items;

  EmojiItem get best => items.first;
}

/// Matches the last word to emoji, locally and at once: an alias of the chat
/// words, then an exact label or tag, then a prefix (three letters or more),
/// each tier lifted a little by what I use. No network, nothing stored.
class EmojiSuggester {
  EmojiSuggester(this.data);

  final EmojiData data;

  static const maxItems = 5;
  static const minPrefix = 3;
  static const _flagsTab = 7;

  // The tiers are 100 apart; what I use lifts at most 60 inside a tier.
  static const _alias = 1000.0;
  static const _label = 400.0;
  static const _tag = 350.0;
  static const _labelWord = 300.0;
  static const _labelPrefix = 200.0;
  static const _wordPrefix = 150.0;

  /// The suggestion for the caret in [text], or null (see [EmojiWord.before]).
  /// [recents] is most recent first.
  EmojiSuggestion? suggest(
    String text,
    int caret, {
    List<EmojiUse> recents = const [],
  }) {
    final word = EmojiWord.before(text, caret);
    if (word == null) return null;
    final items = rank(word.text, recents: recents);
    if (items.isEmpty) return null;
    return EmojiSuggestion(word, items);
  }

  List<EmojiItem> rank(String word, {List<EmojiUse> recents = const []}) {
    final q = word.toLowerCase().replaceAll("'", '');
    final scores = <EmojiItem, double>{};

    double lift(EmojiItem i) {
      for (var r = 0; r < recents.length; r++) {
        if (recents[r].emoji == i.emoji ||
            (i.skins?.contains(recents[r].emoji) ?? false)) {
          final count = recents[r].count.clamp(0, 10);
          return count * 3 + (16 - r * 0.5).clamp(0, 16);
        }
      }
      return 0;
    }

    final aliases = kEmojiAliases[q];
    if (aliases != null) {
      for (var a = 0; a < aliases.length; a++) {
        final item = data.itemOf(aliases[a]);
        if (item != null) scores[item] = _alias - a * 10 + lift(item);
      }
    }

    if (!kEmojiStopWords.contains(q)) {
      for (final i in data.items) {
        final base = _tier(i, q);
        if (base == 0) continue;
        final score = base + lift(i);
        final old = scores[i];
        if (old == null || score > old) scores[i] = score;
      }
    }

    final list = scores.entries.toList()
      ..sort((a, b) {
        final c = b.value.compareTo(a.value);
        return c != 0 ? c : a.key.order.compareTo(b.key.order);
      });
    return [for (final e in list.take(maxItems)) e.key];
  }

  static double _tier(EmojiItem i, String q) {
    // A two letter word is often a country code ("us", "it"): no flags then.
    if (i.tab == _flagsTab && q.length < minPrefix) return 0;
    if (i.labelLower == q) return _label;
    if (i.tagWords.contains(q)) return _tag;
    if (i.labelWords.contains(q)) return _labelWord;
    if (q.length < minPrefix) return 0;
    if (i.labelLower.startsWith(q)) return _labelPrefix;
    if (i.labelWords.any((w) => w.startsWith(q)) ||
        i.tagWords.any((w) => w.startsWith(q))) {
      return _wordPrefix;
    }
    return 0;
  }
}
