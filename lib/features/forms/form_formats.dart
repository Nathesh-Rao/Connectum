import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'package:connectum/data/models/models.dart';

/// How a typed field behaves: the keyboard, what may be typed, the longest
/// text and the action key. These only keep the input in the shapes the server
/// accepts; the server stays the authority and its messages still show.
class FormFormats {
  FormFormats._();

  /// Longest text the server takes (a smaller field `length` wins).
  static const maxText = 50000;

  /// Longest barcode value the server takes.
  static const maxBarcode = 5000;

  /// A text shows how much of its limit is used from this share of it.
  static const counterShare = 0.9;

  /// The server's own bounds for the digits of a mobile number.
  static const mobileMinDigits = 7;
  static const mobileMaxDigits = 15;

  static TextInputType keyboard(FormFieldDef f) => switch (f.type) {
    'text' => f.isMultiline ? TextInputType.multiline : TextInputType.text,
    'email' => TextInputType.emailAddress,
    'url' => TextInputType.url,
    'mobile' => TextInputType.phone,
    'wholenumber' => TextInputType.numberWithOptions(signed: _isSigned(f)),
    'number' => TextInputType.numberWithOptions(
      decimal: true,
      signed: _isSigned(f),
    ),
    'location' => const TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    ),
    _ => TextInputType.text,
  };

  /// A minus sign is typed only when the field can go below zero.
  static bool _isSigned(FormFieldDef f) => f.min == null || f.min! < 0;

  static List<TextInputFormatter> formatters(FormFieldDef f) =>
      switch (f.type) {
        'email' || 'url' => [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
        'mobile' => [const MobileFormatter()],
        'wholenumber' => [WholeFormatter(isSigned: _isSigned(f))],
        'number' => [DecimalFormatter(isSigned: _isSigned(f))],
        'location' => [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-\s]')),
        ],
        _ => const [],
      };

  /// The most characters a text or barcode field takes: the field's own
  /// `length` when it is set (never above [maxText]), else [maxText]; a
  /// barcode keeps [maxBarcode].
  static int? maxLength(FormFieldDef f) => switch (f.type) {
    'text' => f.length == null ? maxText : f.length!.clamp(1, maxText),
    'barcode' => maxBarcode,
    _ => null,
  };

  /// Typed length from which the counter shows.
  static int counterFrom(int limit) => (limit * counterShare).floor();

  /// How the server counts a text: Unicode code points (an emoji is one, a
  /// family emoji is seven, an accented letter is one or two). UTF-16 units
  /// are never fewer, so a text with fewer units than [limit] always fits
  /// and nothing is counted.
  static int charCount(String text) => text.runes.length;

  /// Does [text] fit [limit] characters the way the server counts?
  static bool fits(String text, int limit) =>
      text.length <= limit || charCount(text) <= limit;

  static TextCapitalization capitalization(FormFieldDef f) =>
      f.type == 'text' ? TextCapitalization.sentences : TextCapitalization.none;

  /// Free-form text keeps the platform's suggestions; codes and addresses do
  /// not.
  static bool hasSuggestions(FormFieldDef f) =>
      f.type == 'text' || f.type == 'selection';

  /// `a mobile number as the server reads it`: digits and a leading plus.
  static String mobileClean(String text) {
    final t = text.trim();
    final digits = t.replaceAll(RegExp(r'\D'), '');
    return t.startsWith('+') ? '+$digits' : digits;
  }

  static int mobileDigits(String text) =>
      text.replaceAll(RegExp(r'\D'), '').length;
}

/// Digits, spaces and dashes, and a plus only as the first character; no more
/// digits than a number can have.
class MobileFormatter extends TextInputFormatter {
  const MobileFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (!RegExp(r'^\+?[0-9 \-]*$').hasMatch(text)) return oldValue;
    if (FormFormats.mobileDigits(text) > FormFormats.mobileMaxDigits) {
      return oldValue;
    }
    return newValue;
  }
}

/// Digits only (and a leading minus when the field can be negative).
class WholeFormatter extends TextInputFormatter {
  const WholeFormatter({required this.isSigned});

  final bool isSigned;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => RegExp(isSigned ? r'^-?\d*$' : r'^\d*$').hasMatch(newValue.text)
      ? newValue
      : oldValue;
}

/// Digits and one point, no thousands commas (and a leading minus when the
/// field can be negative).
class DecimalFormatter extends TextInputFormatter {
  const DecimalFormatter({required this.isSigned});

  final bool isSigned;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) =>
      RegExp(
        isSigned ? r'^-?\d*\.?\d*$' : r'^\d*\.?\d*$',
      ).hasMatch(newValue.text)
      ? newValue
      : oldValue;
}

/// A payment amount: digits and one point, never negative.
class AmountFormatter extends DecimalFormatter {
  const AmountFormatter() : super(isSigned: false);
}

/// Keeps a text to [max] code points, the way the server counts, whether it
/// is typed or pasted. (The platform's own limit counts what a person sees as
/// one character, so a family emoji would take seven of the server's.)
class CodePointLimiter extends TextInputFormatter {
  const CodePointLimiter(this.max);

  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (FormFormats.fits(text, max)) return newValue;
    final cut = String.fromCharCodes(text.runes.take(max));
    final at = math.min(newValue.selection.end, cut.length);
    return TextEditingValue(
      text: cut,
      selection: TextSelection.collapsed(offset: math.max(at, 0)),
    );
  }
}
