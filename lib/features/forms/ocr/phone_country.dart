/// The web's `withCountry` (documentMapper.js) asks libphonenumber, which the
/// app does not carry. Only what can be told without its numbering plans is
/// ported: a number written with "+" (or "00"), and an Indian mobile number
/// written with or without 0 or 91. Anything else stays as the digits, which
/// is also the web's answer for a number no country accepts.
library;

import 'js_compat.dart';

final _written = RegExp(r'(\+?\d[\d\s\-().]{7,}\d)');
final _notDigit = RegExp(r'[^0-9]');
final _indianNational = RegExp(r'^0?([6-9][0-9]{9})$');
final _indianCoded = RegExp(r'^91[6-9][0-9]{9}$');
final _international = RegExp(r'^[1-9][0-9]{7,14}$');

/// The number of [text] with its country code, else [plain].
String withCountry(String text, String plain) {
  final m = _written.firstMatch(text);
  if (m == null) return plain;
  final raw = jsTrim(m[1]!);
  var digits = raw.replaceAll(_notDigit, '');
  var hasPlus = raw.startsWith('+');
  if (!hasPlus && digits.startsWith('00') && digits.length > 2) {
    hasPlus = true;
    digits = digits.substring(2);
  }
  if (hasPlus) {
    final isIndiaWrong = digits.startsWith('91') && digits.length != 12;
    return _international.hasMatch(digits) && !isIndiaWrong
        ? '+$digits'
        : plain;
  }
  final national = _indianNational.firstMatch(digits);
  if (national != null) return '+91${national[1]}';
  return _indianCoded.hasMatch(digits) ? '+$digits' : plain;
}
