import 'dart:io';

import 'package:connectum/data/repositories/emoji_recents_repository.dart';
import 'package:connectum/features/conversation/emoji/emoji_data.dart';
import 'package:connectum/features/conversation/emoji/emoji_suggester.dart';
import 'package:connectum/features/conversation/emoji/emoji_text.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

EmojiData _data() =>
    EmojiData.parse(File('assets/emoji/emoji.json').readAsStringSync());

TextEditingValue _v(String text, [int? caret, int? end]) => TextEditingValue(
  text: text,
  selection: TextSelection(
    baseOffset: caret ?? text.length,
    extentOffset: end ?? caret ?? text.length,
  ),
);

void main() {
  final data = _data();
  final suggester = EmojiSuggester(data);

  group('data', () {
    test('has every tab, skins and no emoji above the version cap', () {
      expect(data.items.length, greaterThan(1500));
      for (var t = 0; t < EmojiData.tabs.length; t++) {
        expect(data.inTab(t), isNotEmpty, reason: EmojiData.tabs[t]);
      }
      expect(data.itemOf('👋')?.hasTones, isTrue);
      expect(data.itemOf('👋🏽')?.emoji, '👋');
      expect(data.itemOf('👋')!.withTone(3), '👋🏽');
      expect(data.itemOf('👋')!.withTone(0), '👋');
      // Emoji 14 and later (melting face, saluting face) are cut.
      expect(data.itemOf('🫠'), isNull);
      expect(data.itemOf('🫡'), isNull);
      // Emoji 13 stays.
      expect(data.itemOf('🥲'), isNotNull);
    });

    test('search matches labels and tags, label first', () {
      final r = data.search('rocket').map((e) => e.emoji);
      expect(r.first, '🚀');
      expect(data.search('zzzzqq'), isEmpty);
      expect(data.search('thumbs up').first.emoji, '👍');
    });
  });

  group('word before the caret', () {
    test('a plain word of two letters or more', () {
      expect(EmojiWord.before('see you lol', 11)?.text, 'lol');
      expect(EmojiWord.before('ok', 2)?.text, 'ok');
      expect(EmojiWord.before('a', 1), isNull);
      expect(EmojiWord.before('see you ', 8), isNull);
    });

    test('never in a URL, e-mail, mention or # command', () {
      for (final t in [
        'https://example.com/lol',
        'www.lol',
        'me@lol',
        '@lol',
        '#lol',
        'lol.com',
        '#leave-request lol',
        '  #tstruct-add lol',
      ]) {
        expect(EmojiWord.before(t, t.length), isNull, reason: t);
      }
    });

    test('not when an emoji or text follows the word right away', () {
      expect(EmojiWord.before('lol😂', 3), isNull);
      expect(EmojiWord.before('lolx', 3), isNull);
      expect(EmojiWord.before('lol 😂', 3)?.text, 'lol');
    });
  });

  group('suggestions', () {
    List<String> top(String word, [List<EmojiUse> recents = const []]) => [
      for (final i in suggester.rank(word, recents: recents)) i.emoji,
    ];

    test('chat words come from the alias map, best first', () {
      expect(top('lol').take(2), ['😂', '🤣']);
      expect(top('thanks').first, '🙏');
      expect(top('love').first, '❤️');
      expect(top('party').first, '🥳');
      expect(top('ok').first, '👌');
    });

    test('an exact label or tag comes before a prefix', () {
      final r = top('rocket');
      expect(r.first, '🚀');
      final prefix = top('rock');
      expect(prefix, isNotEmpty);
      expect(top('pizza').first, '🍕');
    });

    test('a prefix needs three letters, a short word only matches exactly', () {
      expect(top('ro'), isEmpty);
      expect(top('piz').first, '🍕');
    });

    test('function words are quiet', () {
      for (final w in ['the', 'is', 'to', 'with', 'this']) {
        expect(top(w), isEmpty, reason: w);
      }
    });

    test('what I use lifts an emoji inside its tier', () {
      final before = top('lol');
      final used = [EmojiUse(before[1], 6, 1)];
      expect(top('lol', used).first, before[1]);
      // Not across a tier: a heavily used prefix match stays below an alias.
      final heavy = [EmojiUse(top('piz').last, 99, 1)];
      expect(top('lol', heavy).first, '😂');
    });

    test('at most five, the first for the button', () {
      final s = suggester.suggest('so happy', 8)!;
      expect(s.items.length, lessThanOrEqualTo(5));
      expect(s.word.text, 'happy');
      expect(s.word.end, 8);
    });

    test('nothing for a word with no match', () {
      expect(suggester.suggest('qzxv', 4), isNull);
    });
  });

  group('edits', () {
    test('insert at the caret', () {
      final r = EmojiEdit.insert(_v('hello world', 5), '😀');
      expect(r.text, 'hello😀 world');
      expect(r.selection, const TextSelection.collapsed(offset: 7));
    });

    test('insert over a selection', () {
      final r = EmojiEdit.insert(_v('hello world', 6, 11), '🌍');
      expect(r.text, 'hello 🌍');
      expect(r.selection.baseOffset, r.text.length);
    });

    test('no selection adds at the end', () {
      final r = EmojiEdit.insert(const TextEditingValue(text: 'hi'), '👍');
      expect(r.text, 'hi👍');
    });

    test('insert after the word leaves the word', () {
      final r = EmojiEdit.insertAt(_v('lol and more', 3), 3, '😂');
      expect(r.text, 'lol😂 and more');
    });

    test('backspace removes a whole emoji, or the selection', () {
      expect(EmojiEdit.backspace(_v('a👍🏽')).text, 'a');
      expect(EmojiEdit.backspace(_v('ab', 1)).text, 'b');
      expect(EmojiEdit.backspace(_v('abc', 0)).text, 'abc');
      expect(EmojiEdit.backspace(_v('abcd', 1, 3)).text, 'ad');
    });
  });
}
