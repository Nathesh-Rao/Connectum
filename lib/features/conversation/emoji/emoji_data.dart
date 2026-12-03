import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';

import 'package:connectum/core/log/log.dart';
import 'emoji_item.dart';

/// The emoji of the panel, read once from `assets/emoji/emoji.json` (made by
/// `tool/emoji/generate_emoji.mjs`, see `mobile-handoff/emoji.md`).
class EmojiData {
  EmojiData._(this.items) {
    for (final i in items) {
      _byEmoji[i.emoji] = i;
      for (final s in i.skins ?? const <String>[]) {
        _byEmoji[s] = i;
      }
    }
    for (var t = 0; t < tabs.length; t++) {
      _tabs.add([
        for (final i in items)
          if (i.tab == t) i,
      ]);
    }
  }

  static const asset = 'assets/emoji/emoji.json';

  /// The tabs, in order; each emoji's `tab` indexes this.
  static const tabs = [
    'Smileys & people',
    'Animals & nature',
    'Food & drink',
    'Activities',
    'Travel & places',
    'Objects',
    'Symbols',
    'Flags',
  ];

  final List<EmojiItem> items;
  final _byEmoji = <String, EmojiItem>{};
  final _tabs = <List<EmojiItem>>[];

  static EmojiData? _loaded;
  static Future<EmojiData>? _loading;

  /// The data once it is read; null before.
  static EmojiData? get loaded => _loaded;

  /// Reads the asset once; later calls share the result. A failed read is
  /// not kept, so the next call tries again.
  static Future<EmojiData> load([AssetBundle? bundle]) {
    final done = _loaded;
    if (done != null) return Future.value(done);
    return _loading ??= _read(bundle ?? rootBundle).whenComplete(() {
      _loading = null;
    });
  }

  static Future<EmojiData> _read(AssetBundle bundle) async {
    try {
      final data = parse(await bundle.loadString(asset));
      _loaded = data;
      return data;
    } catch (e, st) {
      AppLog.e('emoji_data', e, st, 'load');
      rethrow;
    }
  }

  @visibleForTesting
  static void reset() {
    _loaded = null;
    _loading = null;
  }

  /// Parses the asset text; an entry that is not valid is skipped.
  static EmojiData parse(String text) {
    final root = jsonDecode(text);
    final list = root is Map ? root['emoji'] : null;
    final items = <EmojiItem>[];
    if (list is List) {
      for (var i = 0; i < list.length; i++) {
        final item = EmojiItem.tryParse(list[i], i);
        if (item != null) items.add(item);
      }
    }
    return EmojiData._(items);
  }

  /// Builds data from items (tests).
  factory EmojiData.of(List<EmojiItem> items) => EmojiData._(items);

  List<EmojiItem> inTab(int tab) =>
      tab >= 0 && tab < _tabs.length ? _tabs[tab] : const [];

  /// The item of [emoji], whether it is the base or one of its tones.
  EmojiItem? itemOf(String emoji) => _byEmoji[emoji];

  /// What the panel's search shows: every word of [query] must start a word
  /// of the label or a tag (or sit inside the label); label matches first.
  List<EmojiItem> search(String query) {
    final words = query.toLowerCase().split(RegExp(r'\s+'))
      ..removeWhere((w) => w.isEmpty);
    if (words.isEmpty) return items;
    final scored = <(int, EmojiItem)>[];
    for (final i in items) {
      var score = 0;
      var isMatch = true;
      for (final w in words) {
        final s = _score(i, w);
        if (s == 0) {
          isMatch = false;
          break;
        }
        score += s;
      }
      if (isMatch) scored.add((score, i));
    }
    scored.sort((a, b) {
      final c = b.$1.compareTo(a.$1);
      return c != 0 ? c : a.$2.order.compareTo(b.$2.order);
    });
    return [for (final s in scored) s.$2];
  }

  static int _score(EmojiItem i, String w) {
    if (i.labelLower == w) return 100;
    if (i.labelWords.contains(w)) return 80;
    if (i.tagWords.contains(w)) return 70;
    if (i.labelLower.startsWith(w)) return 60;
    if (i.labelWords.any((x) => x.startsWith(w))) return 50;
    if (i.tagWords.any((x) => x.startsWith(w))) return 40;
    if (w.length >= 3 && i.labelLower.contains(w)) return 20;
    return 0;
  }
}
