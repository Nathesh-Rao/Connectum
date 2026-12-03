/// A text field can hold 50,000 characters. Lists and cards never lay such a
/// text out: they show [card] characters at most. A detail screen shows
/// [preview] characters and a "Show more".
class LongText {
  LongText._();

  /// The most a card, a table cell or a list row prints.
  static const card = 400;

  /// The most a detail screen prints before "Show more".
  static const preview = 1500;

  static const ellipsis = '…';

  /// [text] cut to [max] UTF-16 units and "…" added; never cuts a surrogate
  /// pair in two. A text that fits is returned as it is.
  static String clip(String text, [int max = card]) {
    if (text.length <= max) return text;
    var end = max;
    final unit = text.codeUnitAt(end - 1);
    if (unit >= 0xD800 && unit <= 0xDBFF) end--;
    return '${text.substring(0, end).trimRight()}$ellipsis';
  }

  /// Is [text] longer than a card prints?
  static bool isLong(String text, [int max = card]) => text.length > max;
}
