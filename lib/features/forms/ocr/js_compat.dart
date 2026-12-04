import 'js_lowercase_data.dart';

/// The few places where Dart does not do what the web's JavaScript does. A
/// remembered mapping is shared with the web, so the port must agree.

/// What `String.prototype.trim` removes. Dart's `trim` also removes U+0085.
bool jsIsSpace(int c) =>
    c == 0x20 ||
    (c >= 0x09 && c <= 0x0D) ||
    c == 0xA0 ||
    c == 0x1680 ||
    (c >= 0x2000 && c <= 0x200A) ||
    c == 0x2028 ||
    c == 0x2029 ||
    c == 0x202F ||
    c == 0x205F ||
    c == 0x3000 ||
    c == 0xFEFF;

String jsTrim(String s) {
  var start = 0;
  var end = s.length;
  while (start < end && jsIsSpace(s.codeUnitAt(start))) {
    start++;
  }
  while (end > start && jsIsSpace(s.codeUnitAt(end - 1))) {
    end--;
  }
  return s.substring(start, end);
}

/// `toLowerCase()`. The Dart VM has older tables, turns "İ" into "i" only and
/// knows no final sigma.
String jsLowerCase(String s) {
  var isAscii = true;
  for (var i = 0; i < s.length; i++) {
    if (s.codeUnitAt(i) > 127) {
      isAscii = false;
      break;
    }
  }
  if (isAscii) return s.toLowerCase();
  final runes = s.runes.toList();
  final out = StringBuffer();
  for (var i = 0; i < runes.length; i++) {
    final c = runes[i];
    if (c < 128) {
      out.writeCharCode(c >= 0x41 && c <= 0x5A ? c + 32 : c);
    } else if (c == 0x130) {
      out.write('i̇');
    } else if (c == 0x3A3) {
      out.writeCharCode(_isFinalSigma(runes, i) ? 0x3C2 : 0x3C3);
    } else {
      out.writeCharCode(_lower(c));
    }
  }
  return out.toString();
}

int _lower(int c) {
  var low = 0;
  var high = jsLowerRanges.length ~/ 4 - 1;
  while (low <= high) {
    final mid = (low + high) >> 1;
    final at = mid * 4;
    if (c < jsLowerRanges[at]) {
      high = mid - 1;
    } else if (c > jsLowerRanges[at + 1]) {
      low = mid + 1;
    } else {
      return (c - jsLowerRanges[at]) % jsLowerRanges[at + 2] == 0
          ? c + jsLowerRanges[at + 3]
          : c;
    }
  }
  return c;
}

final _cased = RegExp(r'\p{Cased}', unicode: true);
final _ignorable = RegExp(r'\p{Case_Ignorable}', unicode: true);

/// A capital sigma ends a word: a cased letter before it and none after it,
/// looking past what case ignores.
bool _isFinalSigma(List<int> runes, int at) {
  bool casedFrom(int step) {
    for (var i = at + step; i >= 0 && i < runes.length; i += step) {
      final c = String.fromCharCode(runes[i]);
      if (_ignorable.hasMatch(c)) continue;
      return _cased.hasMatch(c);
    }
    return false;
  }

  return casedFrom(-1) && !casedFrom(1);
}

/// `String(x ?? "")` for what a form definition and a document hold.
String jsString(Object? x) {
  if (x == null) return '';
  if (x is String) return x;
  if (x is num) return jsNumberText(x);
  if (x is List) return x.map(jsString).join(',');
  if (x is Map) return '[object Object]';
  return x.toString();
}

/// `String(n)`: no ".0" on a whole number, and no minus on zero.
String jsNumberText(num n) {
  if (n == 0) return '0';
  final s = n.toString();
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

/// `+x`; NaN when it is no number.
double jsNumber(Object? x) {
  if (x == null) return 0;
  if (x is num) return x.toDouble();
  if (x is bool) return x ? 1 : 0;
  final s = jsTrim(jsString(x));
  if (s.isEmpty) return 0;
  return double.tryParse(s) ?? double.nan;
}

bool jsTruthy(Object? x) =>
    x != null && x != false && x != '' && !(x is num && (x == 0 || x.isNaN));

/// `Array.prototype.sort` keeps the order of equals; `List.sort` need not.
List<T> jsSorted<T>(Iterable<T> items, int Function(T a, T b) compare) {
  final list = items.toList();
  final order = [for (var i = 0; i < list.length; i++) i]
    ..sort((a, b) {
      final by = compare(list[a], list[b]);
      return by != 0 ? by : a - b;
    });
  return [for (final i in order) list[i]];
}
