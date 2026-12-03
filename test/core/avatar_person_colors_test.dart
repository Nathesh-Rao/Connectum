import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/avatar_palette.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Pins what the chat list and every avatar draw today: the avatar colours
  // come from AvatarPalette.fromName and the name text must not change them.
  test('the chat list output is unchanged (pinned)', () {
    const pinned = {'Priya Sharma': 9, 'Arjun': 10, 'team-alpha': 11, 'Zed': 1};
    for (final e in pinned.entries) {
      expect(AvatarPalette.indexOf(e.key), e.value, reason: e.key);
    }
    final c = AvatarPalette.fromName('Priya Sharma');
    expect(c, isNot(same(AvatarPalette.neutral)));
    expect(
      c.foreground,
      AvatarPalette.colorsOf(AvatarPalette.hues[9]).foreground,
    );
    expect(
      c.background,
      AvatarPalette.colorsOf(AvatarPalette.hues[9]).background,
    );
  });

  test('one person has the same avatar colours in the list and the bubble', () {
    for (final n in ['Priya Sharma', 'ann', 'Éva', '李雷']) {
      final list = AvatarPalette.fromName(n);
      final bubble = AvatarPalette.forPerson(n);
      expect(bubble.background, list.background, reason: n);
      expect(AvatarPalette.forPerson(n), same(AvatarPalette.forPerson(n)));
    }
  });

  test('the name text reads at 4.5:1 on every bubble surface, every hue', () {
    final surfaces = [
      AppColors.bubbleIn,
      AppColors.primaryTintStrong,
      AppColors.white,
    ];
    final names = <String>[
      for (var i = 0; i < 200; i++)
        'person $i${String.fromCharCode(97 + i % 26)}',
    ];
    final seen = <int>{};
    for (final n in names) {
      seen.add(AvatarPalette.indexOf(n));
      for (final s in surfaces) {
        final ink = AvatarPalette.forPerson(n, surface: s).foreground;
        expect(
          AvatarPalette.contrast(ink, s),
          greaterThanOrEqualTo(AvatarPalette.minNameContrast),
          reason: '$n on $s',
        );
      }
    }
    expect(seen.length, AvatarPalette.hues.length);
  });
}
