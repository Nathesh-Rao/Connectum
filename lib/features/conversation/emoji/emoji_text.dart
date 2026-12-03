import 'package:flutter/widgets.dart';

/// The word before the caret that may get an emoji suggestion.
class EmojiWord {
  const EmojiWord(this.text, this.start, this.end);

  final String text;
  final int start;

  /// Where an emoji goes: right after the word (the caret).
  final int end;

  static final _plain = RegExp(r"^\p{L}[\p{L}\p{N}']*$", unicode: true);

  /// The word that ends at [caret], or null when no suggestion may be made:
  /// less than two characters, anything but letters, digits and an
  /// apostrophe (so a URL, an e-mail address, an `@mention` or a `#tag`
  /// never matches), a line of a `#` command, a caret inside a word, or an
  /// emoji (or any other character) right after the word.
  static EmojiWord? before(String text, int caret) {
    if (caret < 2 || caret > text.length) return null;
    if (caret < text.length && !_isSpace(text.codeUnitAt(caret))) return null;
    if (text.trimLeft().startsWith('#')) return null;
    var start = caret;
    while (start > 0 && !_isSpace(text.codeUnitAt(start - 1))) {
      start--;
    }
    final word = text.substring(start, caret);
    if (word.length < 2 || !_plain.hasMatch(word)) return null;
    return EmojiWord(word, start, caret);
  }

  static bool _isSpace(int unit) =>
      unit == 0x20 || unit == 0x0A || unit == 0x09 || unit == 0x0D;

  @override
  bool operator ==(Object other) =>
      other is EmojiWord &&
      other.text == text &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(text, start, end);
}

/// Edits of the composer text by emoji, as pure functions.
class EmojiEdit {
  EmojiEdit._();

  /// [emoji] over the selection (or at the caret); the caret ends after it.
  /// With no valid selection it is added at the end.
  static TextEditingValue insert(TextEditingValue value, String emoji) {
    final sel = value.selection;
    final start = sel.isValid
        ? sel.start.clamp(0, value.text.length)
        : value.text.length;
    final end = sel.isValid
        ? sel.end.clamp(0, value.text.length)
        : value.text.length;
    return _replace(value, start, end, emoji);
  }

  /// [emoji] at [offset] (the end of a word), the word untouched.
  static TextEditingValue insertAt(
    TextEditingValue value,
    int offset,
    String emoji,
  ) {
    final at = offset.clamp(0, value.text.length);
    return _replace(value, at, at, emoji);
  }

  /// Deletes the selection, or the one character (emoji included) before
  /// the caret.
  static TextEditingValue backspace(TextEditingValue value) {
    final sel = value.selection;
    if (!sel.isValid) {
      final all = value.text.characters.skipLast(1).toString();
      return TextEditingValue(
        text: all,
        selection: TextSelection.collapsed(offset: all.length),
      );
    }
    if (!sel.isCollapsed) return _replace(value, sel.start, sel.end, '');
    final caret = sel.start.clamp(0, value.text.length);
    if (caret == 0) return value;
    final before = value.text
        .substring(0, caret)
        .characters
        .skipLast(1)
        .toString();
    return _replace(value, before.length, caret, '');
  }

  static TextEditingValue _replace(
    TextEditingValue v,
    int start,
    int end,
    String with_,
  ) {
    final text = v.text.replaceRange(start, end, with_);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + with_.length),
    );
  }
}
