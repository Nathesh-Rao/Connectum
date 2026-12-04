/// Line by line port of the web's
/// `connectum-plugins/ocr/frontend/documentMapper.js` at tag v0.2.127 (newer
/// than Appendix A of the contract). Pure Dart. Change it only when that file
/// changes: remembered mappings are shared. See docs/ocr-fill-from-document.md.
library;

import 'dart:math' as math;

import '../../../data/models/ocr_template.dart';
import 'js_compat.dart';
import 'phone_country.dart';

export 'phone_country.dart' show withCountry;

/// A field as the mapper reads it: `name`, `caption`, `type`, and when set
/// `aliases`, `min`, `max`, `multi`, `multiline`, `rich`, `options`,
/// `withCountryCode`.
typedef DocField = Map<String, Object?>;

/// Not the web's: set on a list whose choices the definition does not carry,
/// or on the person's own choice, so the shown words (`optionLabels`) count.
/// Without it a list is read exactly as the web reads it.
const byLabels = 'mobileByLabels';

class DocValue {
  const DocValue(this.value, this.sure);

  /// A text, or for a multi choice list a list of texts.
  final Object value;
  final bool sure;

  Map<String, Object> toJson() => {'value': value, 'sure': sure};
}

/// What [valueFor] gives: a value, or the error in words.
class DocChoice {
  const DocChoice({this.value, this.sure = false, this.error});

  final Object? value;
  final bool sure;
  final String? error;

  Map<String, Object?> toJson() =>
      error != null ? {'error': error} : {'value': value, 'sure': sure};
}

class DocMatch {
  const DocMatch({
    required this.name,
    required this.caption,
    required this.type,
    required this.value,
    required this.sure,
    required this.found,
  });

  final String name;
  final String caption;
  final String type;
  final Object value;
  final bool sure;

  /// The text the value came from.
  final String found;

  Map<String, Object> toJson() => {
    'name': name,
    'caption': caption,
    'type': type,
    'value': value,
    'sure': sure,
    'found': found,
  };
}

class DocMapping {
  const DocMapping(this.matches, this.unmatched);

  final List<DocMatch> matches;
  final List<String> unmatched;

  Map<String, Object> toJson() => {
    'matches': [for (final m in matches) m.toJson()],
    'unmatched': unmatched,
  };
}

/// A piece of text a field can be pointed at. [row] and [cell] are null for a
/// matched text that has no place in the document: it is never remembered.
class DocPiece {
  const DocPiece({
    required this.text,
    required this.kind,
    this.row,
    this.cell,
    this.label = '',
  });

  final String text;
  final String kind;
  final int? row;
  final int? cell;
  final String label;

  Map<String, Object?> toJson() => {
    'text': text,
    'kind': kind,
    'row': row,
    'cell': cell,
    'label': label,
  };
}

// Letters, digits and combining marks (the vowel signs of Indian scripts).
final _notLetterDigit = RegExp(r'[^\p{L}\p{N}\p{M}]+', unicode: true);
final _wordBreaks = RegExp(r'[_\-./]+');
final _notWord = RegExp(r'[^\p{L}\p{N}\p{M} ]+', unicode: true);
final _spaces = RegExp(r'\s+');
final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);
final _letter = RegExp(r'\p{L}', unicode: true);
final _mark = RegExp(r'\p{M}', unicode: true);
final _wordChar = RegExp(r'[\p{L}\p{N}\p{M}]', unicode: true);
final _letterOrMark = RegExp(r'[\p{L}\p{M}]', unicode: true);

/// Not the web's: what [norm] and the script test gave during one automatic
/// match, which asks the same of the same short texts thousands of times. It
/// lives only as long as that match: nothing of a document is kept.
class _Memo {
  final norms = <String, String>{};
  final scripts = <String, String>{};
}

_Memo? _memo;

String norm(Object? x) {
  final text = jsString(x);
  String make() => jsLowerCase(text).replaceAll(_notLetterDigit, '');
  return _memo?.norms.putIfAbsent(text, make) ?? make();
}

String words(Object? x) => jsTrim(
  jsLowerCase(jsString(x))
      .replaceAll(_wordBreaks, ' ')
      .replaceAll(_notWord, ' ')
      .replaceAll(_spaces, ' '),
);

final _separated = RegExp(r'[:：=]');
final _sep = RegExp(r'^[\s.]*[:：=\-–—|]+\s*|^\.\s+');

/// Field types a document can fill.
const mappableTypes = {
  'text',
  'number',
  'wholenumber',
  'date',
  'time',
  'email',
  'url',
  'mobile',
  'list',
};

final _cellBreak = RegExp(r'\s{2,}|\t+');

/// The rows of a text, each a list of cells (two or more spaces or a tab
/// apart).
List<List<String>> rowsOf(Object? text) => [
  for (final line in jsString(text).replaceAll('\r', '').split('\n'))
    if (jsTrim(line.replaceAll(' ', ' ')) case final String l when l.isNotEmpty)
      [
        for (final c in l.split(_cellBreak))
          if (jsTrim(c).isNotEmpty) jsTrim(c),
      ],
];

int levenshtein(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = [for (var i = 0; i <= b.length; i++) i];
  for (var i = 1; i <= a.length; i++) {
    final cur = [i];
    for (var j = 1; j <= b.length; j++) {
      cur.add(
        math.min(
          math.min(prev[j] + 1, cur[j - 1] + 1),
          prev[j - 1] + (a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1),
        ),
      );
    }
    prev = cur;
  }
  return prev[b.length];
}

// ---- values ------------------------------------------------------------------

const _months = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'sept': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

int? _monthNo(String w) {
  final k = jsLowerCase(w);
  return _months[k] ?? _months[k.length > 3 ? k.substring(0, 3) : k];
}

String _pad(int n) => '$n'.padLeft(2, '0');

String? _validDate(int y, int m, int d) {
  if (y < 1900 || y > 2200 || m < 1 || m > 12 || d < 1) return null;
  final dt = DateTime.utc(y, m, d);
  return dt.year == y && dt.month == m && dt.day == d
      ? '$y-${_pad(m)}-${_pad(d)}'
      : null;
}

int _year4(String y) {
  final n = int.parse(y);
  return y.length == 2 ? (n > 50 ? 1900 + n : 2000 + n) : n;
}

final _dateIso = RegExp(r'\b(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})\b');
final _dateNumbers = RegExp(
  r'\b(\d{1,2})[-/.\s](\d{1,2})[-/.\s](\d{4}|\d{2})\b',
);
final _dateDayMonth = RegExp(
  r'\b(\d{1,2})(?:st|nd|rd|th)?[\s\-./,]*([A-Za-z]{3,9})\.?[\s\-./,]*(\d{4}|\d{2})\b',
);
final _dateMonthDay = RegExp(
  r'\b([A-Za-z]{3,9})\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})\b',
);

/// A written date as "YYYY-MM-DD", or null. Day first when ambiguous.
String? parseDate(Object? s) {
  final t = jsTrim(jsString(s));
  var m = _dateIso.firstMatch(t);
  if (m != null) {
    return _validDate(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }
  m = _dateNumbers.firstMatch(t);
  if (m != null) {
    final a = int.parse(m[1]!), b = int.parse(m[2]!), y = _year4(m[3]!);
    return _validDate(y, b, a) ??
        (a <= 12 && b > 12 ? _validDate(y, a, b) : null);
  }
  m = _dateDayMonth.firstMatch(t);
  if (m != null && _monthNo(m[2]!) != null) {
    return _validDate(_year4(m[3]!), _monthNo(m[2]!)!, int.parse(m[1]!));
  }
  m = _dateMonthDay.firstMatch(t);
  if (m != null && _monthNo(m[1]!) != null) {
    return _validDate(int.parse(m[3]!), _monthNo(m[1]!)!, int.parse(m[2]!));
  }
  return null;
}

final _time = RegExp(r'\b(\d{1,2})[:.](\d{2})\s*([AaPp]\.?[Mm]\.?)?');
final _pm = RegExp('p', caseSensitive: false);

String? parseTime(Object? s) {
  final m = _time.firstMatch(jsString(s));
  if (m == null) return null;
  var h = int.parse(m[1]!);
  final min = int.parse(m[2]!);
  if (min > 59) return null;
  final half = m[3];
  if (half != null) {
    if (h < 1 || h > 12) return null;
    h = (h % 12) + (_pm.hasMatch(half) ? 12 : 0);
  }
  return h > 23 ? null : '${_pad(h)}:${_pad(min)}';
}

final _number = RegExp(r'[-+(]?\d[\d,]*(?:\.\d+)?\)?');
final _numberMarks = RegExp(r'[(),+\-]');

/// A number as people write it, or null.
String? parseNumber(Object? s, [bool whole = false]) {
  final t = jsString(s).replaceAll(RegExp(r'\s'), '');
  final m = _number.firstMatch(t);
  if (m == null) return null;
  var raw = m[0]!;
  final neg = raw.startsWith('-') || (raw.startsWith('(') && raw.endsWith(')'));
  raw = raw.replaceAll(_numberMarks, '');
  if (raw.isEmpty || raw.startsWith('.')) return null;
  var n = double.tryParse(raw.replaceAll(',', ''));
  if (n == null || !n.isFinite) return null;
  if (neg) n = -n;
  if (whole && n != n.truncateToDouble()) return null;
  return jsNumberText(n);
}

final _email = RegExp(r"[A-Za-z0-9._%+'-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+");
final _url = RegExp(r'\b(?:https?:\/\/|www\.)[^\s,;]+', caseSensitive: false);
final _mobile = RegExp(r'(\+?\d[\d\s\-().]{7,}\d)');

String? parseMobile(Object? s, [bool withCountryCode = false]) {
  final m = _mobile.firstMatch(jsString(s));
  if (m == null) return null;
  final plus = jsTrim(m[1]!).startsWith('+');
  final digits = m[1]!.replaceAll(RegExp(r'\D'), '');
  if (digits.length < 8 || digits.length > 15) return null;
  if (withCountryCode) {
    return plus
        ? '+$digits'
        : digits.length == 10
        ? '+91$digits'
        : '+$digits';
  }
  final last10 = digits.length > 10
      ? digits.substring(digits.length - 10)
      : digits;
  return plus && digits.length > 10
      ? last10
      : digits.length > 10 && digits.startsWith('0')
      ? last10
      : digits;
}

/// Which of the field's own options does this text mean? Exact, then
/// contained, then a near spelling.
DocValue? matchOption(Object? text, Object? options) {
  final opts = options is List
      ? [for (final o in options) jsString(o)]
      : const <String>[];
  final n = norm(text);
  if (n.isEmpty || opts.isEmpty) return null;
  for (final o in opts) {
    if (norm(o) == n) {
      if (o.isNotEmpty) return DocValue(o, true);
      break;
    }
  }
  final inText = jsSorted(
    opts.where((o) => norm(o).length >= 2 && n.contains(norm(o))),
    (a, b) => norm(b).length - norm(a).length,
  );
  if (inText.length == 1 ||
      (inText.length > 1 && norm(inText[0]).length > norm(inText[1]).length)) {
    return DocValue(inText[0], true);
  }
  if (inText.length > 1) return null;
  final inOpt = opts
      .where((o) => n.length >= 3 && norm(o).contains(n))
      .toList();
  if (inOpt.length == 1) return DocValue(inOpt[0], false);
  String? best;
  var bestD = 99;
  for (final o in opts) {
    final d = levenshtein(n, norm(o));
    final lim = math.max(1, math.max(n.length, norm(o).length) ~/ 5);
    if (d <= lim && d < bestD) {
      best = o;
      bestD = d;
    } else if (d == bestD && d <= lim) {
      best = null;
    }
  }
  return best != null && best.isNotEmpty ? DocValue(best, false) : null;
}

/// Which choice of a list [text] means, as the value the form stores. Beyond
/// the web's mapper (whose [matchOption] it uses unchanged): a list whose
/// choices are shown under other words than they are stored as
/// (`optionLabels`) is matched on both. The stored value counts when it is
/// written exactly; then the shown words; then a value with letters in it, as
/// the web would. A list shown as it is stored behaves exactly as the web's.
DocValue? matchChoice(Object? text, DocField field) {
  final options = field['options'];
  final labels = field['optionLabels'];
  if (options is! List || labels is! Map) return matchOption(text, options);
  final values = [for (final o in options) jsString(o)];
  final shown = [
    for (final v in values)
      labels[v] == null || jsString(labels[v]).isEmpty
          ? v
          : jsString(labels[v]),
  ];
  var isRelabelled = false;
  for (var i = 0; i < values.length; i++) {
    if (values[i] != shown[i]) isRelabelled = true;
  }
  if (!isRelabelled) return matchOption(text, options);
  final n = norm(text);
  if (n.isEmpty) return null;
  for (final v in values) {
    if (v.isNotEmpty && norm(v) == n) return DocValue(v, true);
  }
  final byLabel = matchOption(text, shown);
  if (byLabel != null) {
    final meant = [
      for (var i = 0; i < values.length; i++)
        if (shown[i] == byLabel.value) values[i],
    ];
    // Two choices under the same words: the person has to pick.
    return meant.length == 1 ? DocValue(meant.single, byLabel.sure) : null;
  }
  // A code of digits found inside a longer text would mean nothing.
  return matchOption(text, [
    for (final v in values)
      if (_hasLetter.hasMatch(v)) v,
  ]);
}

final _hasLetter = RegExp(r'\p{L}', unicode: true);

final _listParts = RegExp(r'[,;/|]+|\band\b', caseSensitive: false);
final _www = RegExp(r'^www\.', caseSensitive: false);

String _clip(String t, int max) => t.length > max ? t.substring(0, max) : t;

const _zeros = [
  0x660, 0x6f0, 0x966, 0x9e6, 0xa66, 0xae6, 0xb66, //
  0xbe6, 0xc66, 0xce6, 0xd66, 0xe50, 0xf20, 0xff10,
];
final _anyDigit = RegExp(r'\p{Nd}', unicode: true);

/// The digits of other scripts as 0-9.
String latinDigits(Object? s) => jsString(s).replaceAllMapped(_anyDigit, (m) {
  final c = m[0]!.runes.first;
  for (final z in _zeros) {
    if (c >= z && c < z + 10) return '${c - z}';
  }
  return m[0]!;
});

const _numeric = {'date', 'time', 'number', 'wholenumber', 'mobile'};
final _trailingMarks = RegExp(r'[\s,;.:]+$', unicode: true);

/// The text as this field takes it, or null when it cannot be this kind of
/// value.
DocValue? coerce(DocField field, Object? text) {
  final t = jsTrim(
    _numeric.contains(field['type']) ? latinDigits(text) : jsString(text),
  );
  if (t.isEmpty) return null;
  switch (field['type']) {
    case 'date':
      final d = parseDate(t);
      if (d == null) return null;
      final min = field['min'], max = field['max'];
      if ((min is String && min.isNotEmpty && d.compareTo(min) < 0) ||
          (max is String && max.isNotEmpty && d.compareTo(max) > 0)) {
        return null;
      }
      return DocValue(d, true);
    case 'time':
      final v = parseTime(t);
      return v != null ? DocValue(v, true) : null;
    case 'wholenumber' || 'number':
      final v = parseNumber(t, field['type'] == 'wholenumber');
      if (v == null) return null;
      final min = field['min'], max = field['max'];
      if ((min != null && jsNumber(v) < jsNumber(min)) ||
          (max != null && jsNumber(v) > jsNumber(max))) {
        return null;
      }
      return DocValue(v, t.length <= 24);
    case 'email':
      final m = _email.firstMatch(t);
      return m != null ? DocValue(jsLowerCase(m[0]!), true) : null;
    case 'url':
      final m = _url.firstMatch(t);
      if (m == null) return null;
      return DocValue(_www.hasMatch(m[0]!) ? 'https://${m[0]}' : m[0]!, true);
    case 'mobile':
      final v = parseMobile(t, jsTruthy(field['withCountryCode']));
      return v != null ? DocValue(withCountry(t, v), true) : null;
    case 'list':
      DocValue? choice(Object? part) => field[byLabels] == true
          ? matchChoice(part, field)
          : matchOption(part, field['options']);
      if (jsTruthy(field['multi'])) {
        final parts = [
          for (final x in t.split(_listParts))
            if (jsTrim(x).isNotEmpty) jsTrim(x),
        ];
        final hits = <String>{
          for (final p in parts)
            if (choice(p) case final DocValue h) h.value as String,
        }.toList();
        return hits.isNotEmpty
            ? DocValue(hits, hits.length == parts.length)
            : null;
      }
      return choice(t);
    case 'text':
      final isLong = jsTruthy(field['multiline']) || jsTruthy(field['rich']);
      // The comma or full stop a line was printed with goes; one stray mark or
      // character is not a value.
      final v = isLong ? t : t.replaceFirst(_trailingMarks, '');
      if (_letterOrDigit.allMatches(v).length < 2) return null;
      return DocValue(_clip(v, isLong ? 4000 : 500), true);
    default:
      return null;
  }
}

// ---- finding the value next to a label ---------------------------------------

List<String> _labelsOf(DocField f) {
  final aliases = f['aliases'];
  final out = <String>{
    for (final x in [f['caption'], f['name'], if (aliases is List) ...aliases])
      if (words(x) case final String w when w.isNotEmpty) w,
  };
  return jsSorted(out, (a, b) => b.length - a.length);
}

/// Does [cell] start with [label] (as whole words)? The text after it, or null.
String? _afterLabel(String cell, String label) {
  final target = norm(label);
  if (target.isEmpty) return null;
  for (var i = 1; i <= cell.length; i++) {
    final got = norm(cell.substring(0, i));
    if (got.length > target.length) return null;
    if (got != target) continue;
    // The label's last word goes on ("Date" inside "Dates").
    if (_wordChar.hasMatch(i < cell.length ? cell[i] : '')) return null;
    return jsTrim(cell.substring(i).replaceFirst(_sep, ''));
  }
  return null;
}

/// Scripts a document can mix on one line.
final _scripts = [
  for (final name in const [
    'Latin', 'Devanagari', 'Tamil', 'Telugu', 'Kannada', 'Malayalam', //
    'Bengali', 'Gujarati', 'Gurmukhi', 'Oriya', 'Arabic', 'Cyrillic',
    'Greek', 'Han', 'Hiragana', 'Katakana', 'Hangul', 'Thai',
  ])
    (name, RegExp('\\p{Script=$name}', unicode: true)),
];

String _scriptOf(String ch) =>
    _memo?.scripts.putIfAbsent(ch, () => _findScript(ch)) ?? _findScript(ch);

String _findScript(String ch) {
  for (final (name, re) in _scripts) {
    if (re.hasMatch(ch)) return name;
  }
  return '';
}

/// The label in the middle of a cell, only where a label can begin: after a
/// separator, a digit or symbol, or text of another script.
String? _afterLabelInside(String cell, String label) {
  for (var i = 1; i < cell.length; i++) {
    final here = cell[i], prev = cell[i - 1];
    if (!_wordChar.hasMatch(here) || _mark.hasMatch(here)) continue;
    var j = i - 1;
    while (j >= 0 && _spaces.hasMatch(cell[j])) {
      j--;
    }
    final before = j >= 0 ? cell[j] : '';
    // Inside a word.
    if (_wordChar.hasMatch(prev) &&
        !_mark.hasMatch(prev) &&
        _scriptOf(prev) == _scriptOf(here)) {
      continue;
    }
    // After a word of the same script.
    if (before.isNotEmpty &&
        _letterOrMark.hasMatch(before) &&
        _scriptOf(before) == _scriptOf(here)) {
      continue;
    }
    final rest = _afterLabel(cell.substring(i), label);
    if (rest != null) return rest;
  }
  return null;
}

String? _labelIn(String cell, String label) =>
    _afterLabel(cell, label) ?? _afterLabelInside(cell, label);

const _multilineRows = 6;

bool _beginsWithLabel(String cell, Set<String> allLabels) =>
    allLabels.any((l) => _afterLabel(cell, l) != null);

/// A multi-line value: all the rows under its label, up to the first that
/// begins with another label. A row naming a label in its middle stays in the
/// value and is not marked as used.
_Hit? _rowsBelow(
  List<List<String>> rows,
  int r,
  Set<String> allLabels,
  _Hit? Function(String txt, List<String> keys) tryVal,
) {
  final got = <String>[];
  final keys = <String>[];
  for (var nr = r + 1; nr < rows.length && got.length < _multilineRows; nr++) {
    if (_beginsWithLabel(rows[nr][0], allLabels)) break;
    got.add(rows[nr].join(' '));
    final isNaming = rows[nr].any(
      (x) => allLabels.any((l) => _labelIn(x, l) != null),
    );
    if (!isNaming) {
      keys.addAll([for (var i = 0; i < rows[nr].length; i++) '$nr:$i']);
    }
  }
  return got.isEmpty ? null : tryVal(got.join('\n'), keys);
}

final _asciiDigit = RegExp(r'\d');
final _lowerThenUpper = RegExp(r'\p{Ll}\p{Lu}', unicode: true);
final _startsWithDigit = RegExp(r'^\d');

bool _isGarbledWord(String w) {
  if (_letterOrDigit.allMatches(w).length < 2) return true;
  final letters = _letter.allMatches(w).length;
  final digits = _asciiDigit.allMatches(w).length;
  return (letters >= 3 && digits >= 1) ||
      _lowerThenUpper.allMatches(w).length >= 2 ||
      (letters >= 3 && _startsWithDigit.hasMatch(w));
}

/// Text the reader could not read: more than half of its words look broken. It
/// is never proposed by itself.
bool looksGarbled(Object? t) {
  final all = [
    for (final w in jsString(t).split(_spaces))
      if (w.isNotEmpty) w,
  ];
  return all.isNotEmpty && all.where(_isGarbledWord).length * 2 > all.length;
}

/// One of the form's labels, alone or followed by a value.
bool _isAnyLabel(String cell, Set<String> allLabels) {
  final n = norm(cell);
  if (n.isEmpty) return false;
  for (final l in allLabels) {
    if (norm(l) == n) return true;
  }
  if (!_separated.hasMatch(cell)) return false;
  for (final l in allLabels) {
    if (_afterLabel(cell, l) != null) return true;
  }
  return false;
}

class _Hit {
  const _Hit(this.value, this.found, this.keys);

  final DocValue value;
  final String found;
  final List<String> keys;
}

/// A list's options as value and label: a text is both; the web also takes
/// `{value, label}`. [byLabels] adds the shown words of loaded choices.
List<({Object? value, Object? label})> _namedOptions(DocField f) {
  final options = f['options'];
  if (options is! List) return const [];
  final labels = f[byLabels] == true ? f['optionLabels'] : null;
  return [
    for (final o in options)
      if (o is String)
        (value: o, label: labels is Map ? labels[o] ?? o : o)
      else if (o is Map)
        (value: o['value'], label: o['label'] ?? o['value']),
  ];
}

/// The automatic match. Fields that cannot be filled from a document are left
/// out of both lists.
DocMapping mapDocumentToFields(Object? text, List<DocField> fields) {
  _memo = _Memo();
  try {
    return _map(text, fields);
  } finally {
    _memo = null;
  }
}

DocMapping _map(Object? text, List<DocField> fields) {
  final rows = rowsOf(text);
  final list = [
    for (final f in fields)
      if (mappableTypes.contains(f['type'])) f,
  ];
  final labels = {for (final f in list) f: _labelsOf(f)};
  final allLabels = <String>{for (final f in list) ...labels[f]!};
  final taken = <String>{};

  int longest(DocField f) =>
      labels[f]!.fold(0, (m, l) => math.max(m, l.length));
  // Longest labels first, so "Date of birth" is claimed before "Date".
  final order = jsSorted(list, (a, b) => longest(b) - longest(a));
  final done = <Object?, DocMatch>{};

  DocMatch match(DocField f, Object value, bool sure, String found) {
    final caption = f['caption'];
    return DocMatch(
      name: jsString(f['name']),
      caption: jsString(jsTruthy(caption) ? caption : f['name']),
      type: jsString(f['type']),
      value: value,
      sure: sure,
      found: found,
    );
  }

  for (final f in order) {
    _Hit? hit;
    _Hit? tryVal(String txt, List<String> keys) {
      if (txt.isEmpty ||
          _isAnyLabel(txt, allLabels) ||
          (f['type'] == 'text' && looksGarbled(txt))) {
        return null;
      }
      final k = coerce(f, txt);
      return k != null ? _Hit(k, txt, keys) : null;
    }

    for (final label in labels[f]!) {
      for (var r = 0; r < rows.length && hit == null; r++) {
        final cells = rows[r];
        for (var c = 0; c < cells.length && hit == null; c++) {
          if (taken.contains('$r:$c')) continue;
          final rest = _labelIn(cells[c], label);
          if (rest == null) continue;
          // 1. same cell: "Name: Asha Rao"
          if (rest.isNotEmpty) hit = tryVal(rest, ['$r:$c']);
          // 2. the next cell of the row (a table)
          if (hit == null && rest.isEmpty) {
            for (var k = c + 1; k < cells.length && hit == null; k++) {
              if (_isAnyLabel(cells[k], allLabels)) break;
              hit = tryVal(cells[k].replaceFirst(_sep, ''), ['$r:$k']);
              if (hit != null) break;
            }
          }
          // A multi-line field takes all the rows under its label.
          if (hit == null &&
              f['type'] == 'text' &&
              jsTruthy(f['multiline']) &&
              rest.isEmpty) {
            hit = _rowsBelow(rows, r, allLabels, tryVal);
          }
          // 4. under the label
          if (hit == null && rest.isEmpty && c == 0) {
            for (
              var nr = r + 1;
              nr <= r + 2 && nr < rows.length && hit == null;
              nr++
            ) {
              if (rows[nr].isEmpty) break;
              final at = math.min(c, rows[nr].length - 1);
              final below = rows[nr][at];
              if (below.isEmpty || _isAnyLabel(below, allLabels)) break;
              if (rows[nr].every((x) => _isAnyLabel(x, allLabels))) break;
              hit = tryVal(below, ['$nr:$at']);
              if (hit == null && f['type'] != 'text') break;
            }
          }
          if (hit != null) taken.addAll(hit.keys);
        }
      }
      if (hit != null) break;
    }
    if (hit != null) {
      done[f['name']] = match(f, hit.value.value, hit.value.sure, hit.found);
    }
  }

  // A lone e-mail or web address can only mean the one field of that kind.
  // (The web looks for no lone mobile number here, whatever its comment says.)
  final joined = rows.map((r) => r.join('  ')).join('\n');
  for (final type in ['email', 'url', 'mobile']) {
    final open = [
      for (final f in list)
        if (f['type'] == type && !done.containsKey(f['name'])) f,
    ];
    if (open.length != 1 || type == 'mobile') continue;
    final re = type == 'email' ? _email : _url;
    final found = <String>{for (final m in re.allMatches(joined)) m[0]!};
    if (found.length == 1) {
      final k = coerce(open[0], found.first);
      if (k != null) {
        done[open[0]['name']] = match(open[0], k.value, false, found.first);
      }
    }
  }

  // A choice with no label: the one option all of whose words are words of
  // the text. Never a multi choice; two such options and nothing is guessed.
  final textWords = words(joined).split(' ').toSet();
  for (final f in list) {
    if (f['type'] != 'list' ||
        jsTruthy(f['multi']) ||
        done.containsKey(f['name'])) {
      continue;
    }
    final hits = [
      for (final o in _namedOptions(f))
        if (words(o.label) case final String w
            when w.isNotEmpty && w.split(' ').every(textWords.contains))
          o,
    ];
    if (hits.length == 1) {
      done[f['name']] = match(
        f,
        hits.single.value ?? '',
        false,
        jsString(hits.single.label),
      );
    }
  }

  final matches = <DocMatch>[];
  final unmatched = <String>[];
  for (final f in list) {
    final m = done[f['name']];
    if (m != null) {
      matches.add(m);
    } else {
      unmatched.add(jsString(f['name']));
    }
  }
  return DocMapping(matches, unmatched);
}

// ---- choosing by hand, and remembering it ------------------------------------

const _u32 = 0xFFFFFFFF;

/// `Math.imul`, kept as the unsigned 32 bits (a Dart int wraps at 64, which
/// keeps the low 32 exact).
int _imul(int a, int b) => (a * b) & _u32;

/// A fast 53-bit hash over the UTF-16 code units.
int hash53(String str, [int seed = 0]) {
  var h1 = (0xdeadbeef ^ seed) & _u32;
  var h2 = (0x41c6ce57 ^ seed) & _u32;
  for (var i = 0; i < str.length; i++) {
    final ch = str.codeUnitAt(i);
    h1 = _imul(h1 ^ ch, 2654435761);
    h2 = _imul(h2 ^ ch, 1597334677);
  }
  h1 = _imul(h1 ^ (h1 >> 16), 2246822507) ^ _imul(h2 ^ (h2 >> 13), 3266489909);
  h2 = _imul(h2 ^ (h2 >> 16), 2246822507) ^ _imul(h1 ^ (h1 >> 13), 3266489909);
  return 4294967296 * (2097151 & h2) + h1;
}

int hashOf(Object? t) {
  final n = norm(t);
  return n.isEmpty ? 0 : hash53(n);
}

final _threeDigits = RegExp(r'\d{3,}');

final _labelParts = RegExp(r'[/|]');

/// A label is known by what follows its last "/" or "|".
String labelKey(Object? t) {
  final text = jsString(t);
  final tail = text.split(_labelParts).last;
  return _letter.hasMatch(tail) ? tail : text;
}

int _labelHash(String t) => hashOf(labelKey(t));

final _upper = RegExp(r'\p{Lu}', unicode: true);
final _lowerOrOther = RegExp(r'\p{Ll}|\p{Lo}', unicode: true);
// No unicode flag, as on the web: code units, so an emoji is never squeezed.
final _run = RegExp(r'(.)\1+');

/// What a piece looks like: capitals, small letters and digits, runs squeezed.
String shapeOf(Object? t) => jsString(t)
    .replaceAll(_upper, 'A')
    .replaceAll(_lowerOrOther, 'a')
    .replaceAll(_asciiDigit, '9')
    .replaceAllMapped(_run, (m) => m[1]!);

int _shapeHash(String t) => hash53('shape:${shapeOf(t)}');

bool looksLikeLabel(String t) =>
    _letter.hasMatch(t) && t.length <= 40 && !_threeDigits.hasMatch(t);

final _colon = RegExp(r'^([^:：=]{1,60})[:：=]\s*(.+)$');

/// The pieces of text a person can point a field at, in reading order.
List<DocPiece> piecesOf(Object? text) {
  final out = <DocPiece>[];
  final seen = <String>{};
  void add(String t, String kind, int row, int cell, String label) {
    final v = jsTrim(t);
    final key = '$kind:$row:$cell:$v';
    if (v.isEmpty || v.length > 300 || !seen.add(key)) return;
    out.add(DocPiece(text: v, kind: kind, row: row, cell: cell, label: label));
  }

  final rows = rowsOf(text);
  for (var row = 0; row < rows.length; row++) {
    final cells = rows[row];
    for (var cell = 0; cell < cells.length; cell++) {
      final c = cells[cell];
      final colon = _colon.firstMatch(c);
      // The first cell under a one-cell row is named by it.
      final before = cell > 0
          ? cells[cell - 1]
          : (row > 0 && rows[row - 1].length == 1 ? rows[row - 1][0] : '');
      add(c, 'cell', row, cell, looksLikeLabel(before) ? before : '');
      if (colon != null) add(colon[2]!, 'after', row, cell, colon[1]!);
    }
    if (cells.length > 1) add(cells.join(' '), 'row', row, 0, '');
  }
  return out;
}

/// What kind of document this is, as numbers.
List<int> fingerprintOf(List<DocPiece> pieces) {
  final set = <int>{};
  for (final p in pieces) {
    if (p.kind == 'cell' && looksLikeLabel(p.text)) {
      final h = hashOf(p.text);
      if (h != 0) set.add(h);
    }
  }
  return (set.toList()..sort()).take(60).toList();
}

double similarity(List<int> a, List<int> b) {
  if (a.isEmpty || b.isEmpty) return 0;
  final bs = b.toSet();
  var both = 0;
  for (final x in a) {
    if (bs.contains(x)) both++;
  }
  return both / (a.length + b.length - both);
}

/// How alike two documents' printed words must be to count as the same kind.
const sameKind = 0.5;

/// The remembered mapping that suits this document best; a later one wins a
/// tie.
DocTemplate? bestTemplate(List<DocTemplate> templates, List<int> fp) {
  DocTemplate? best;
  var top = sameKind;
  for (final t in templates) {
    final s = similarity(t.fp, fp);
    if (s >= top) {
      best = t;
      top = s;
    }
  }
  return best;
}

/// Only for a piece that has a place ([DocPiece.row] set).
DocLocator locatorOf(DocPiece p) => DocLocator(
  k: p.kind,
  l: p.label.isEmpty ? _shapeHash(p.text) : _labelHash(p.label),
  r: p.row ?? 0,
  c: p.cell ?? 0,
);

/// The piece a remembered locator points at: the same label first, then the
/// same look (nearest to the old row), then the same place. Its index, or -1.
int locate(List<DocPiece> pieces, DocLocator loc) {
  if (loc.l != 0) {
    final i = pieces.indexWhere(
      (p) =>
          p.kind == loc.k &&
          p.label.isNotEmpty &&
          (_labelHash(p.label) == loc.l || hashOf(p.label) == loc.l),
    );
    if (i >= 0) return i;
    // A piece with no row is NaN away, as in JavaScript: nothing is nearer
    // than it, and it is nearer than nothing.
    double away(DocPiece p) =>
        p.row == null ? double.nan : (p.row! - loc.r).abs().toDouble();
    var best = -1;
    for (var n = 0; n < pieces.length; n++) {
      final p = pieces[n];
      if (p.kind == loc.k &&
          _shapeHash(p.text) == loc.l &&
          (best < 0 || away(p) < away(pieces[best]))) {
        best = n;
      }
    }
    if (best >= 0) return best;
  }
  return pieces.indexWhere(
    (p) => p.kind == loc.k && p.row == loc.r && p.cell == loc.c,
  );
}

/// The mapping to remember from what the person chose (field -> piece).
DocTemplate templateFrom(
  DocTemplate? existing,
  List<int> fp,
  Map<String, DocPiece> choice,
) {
  final map = {
    for (final e in choice.entries)
      if (e.value.row != null) e.key: locatorOf(e.value),
  };
  final id = existing?.id ?? '';
  return DocTemplate(
    id: id.isNotEmpty ? id : '${hash53(fp.join(','))}',
    fp: fp,
    map: map,
  );
}

const _notThisKind = {
  'date': 'That is not a date this field accepts.',
  'time': 'That is not a time.',
  'number': 'That is not a number this field accepts.',
  'wholenumber': 'That is not a whole number this field accepts.',
  'email': 'That is not an e-mail address.',
  'url': 'That is not a web address.',
  'mobile': 'That is not a mobile number.',
  'list': "That does not match any of this field's options.",
};

/// The text chosen for a field as its value, or the error in words.
DocChoice valueFor(DocField field, Object? text) {
  final k = coerce(field, text);
  return k != null
      ? DocChoice(value: k.value, sure: k.sure)
      : DocChoice(
          error: _notThisKind[field['type']] ?? 'That cannot go in this field.',
        );
}
