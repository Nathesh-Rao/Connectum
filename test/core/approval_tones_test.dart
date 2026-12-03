import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const tones = {
    'approve': AppTones.approve,
    'return': AppTones.sendBack,
    'decline': AppTones.decline,
  };

  for (final MapEntry(key: name, value: t) in tones.entries) {
    test('$name: white reads on the icon fill and the sheet fill', () {
      expect(
        ChatPalette.contrast(AppColors.white, t.solid),
        greaterThanOrEqualTo(3),
      );
      expect(
        ChatPalette.contrast(AppColors.white, t.solidOnWhite),
        greaterThanOrEqualTo(4.5),
      );
    });
  }

  test('the three stay apart in hue', () {
    final hues = [
      for (final t in tones.values) HSLColor.fromColor(t.solid).hue,
    ];
    for (var i = 0; i < hues.length; i++) {
      for (var j = i + 1; j < hues.length; j++) {
        final d = (hues[i] - hues[j]).abs();
        expect(d > 180 ? 360 - d : d, greaterThan(30), reason: '$i vs $j');
      }
    }
  });
}
