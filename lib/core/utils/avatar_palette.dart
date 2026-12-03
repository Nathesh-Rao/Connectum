import 'package:flutter/painting.dart';

import 'package:connectum/core/theme/theme.dart';

/// The colours of an avatar: [foreground] for the letter or icon and a very
/// light [background] of the same hue.
class AvatarColors {
  const AvatarColors(this.foreground, this.background);

  final Color foreground;
  final Color background;
}

class AvatarHue {
  const AvatarHue(
    this.name,
    this.hue,
    this.foregroundSaturation,
    this.foregroundLightness,
  );

  final String name;
  final double hue;
  final double foregroundSaturation;
  final double foregroundLightness;
}

/// Picks the colours of an avatar from a name, the same on every device and
/// launch: first letter, last letter and length choose one of [hues].
class AvatarPalette {
  AvatarPalette._();

  static const double backgroundSaturation = 0.75;
  static const double backgroundLightness = 0.94;

  /// Brand family (cyan, blue, indigo, violet, purple) plus teal, rose and
  /// slate. No red (that is the error colour) and nothing between about 10
  /// and 55 degrees (the warm range).
  static const hues = [
    AvatarHue('teal', 178, 0.45, 0.32),
    AvatarHue('cyan', 195, 0.85, 0.30),
    AvatarHue('sky blue', 207, 0.85, 0.32),
    AvatarHue('blue', 218, 0.85, 0.36),
    AvatarHue('cobalt', 228, 0.75, 0.38),
    AvatarHue('indigo', 244, 0.60, 0.40),
    AvatarHue('violet', 262, 0.60, 0.40),
    AvatarHue('purple', 276, 0.60, 0.40),
    AvatarHue('plum', 296, 0.55, 0.40),
    AvatarHue('rose', 338, 0.75, 0.40),
    AvatarHue('slate', 215, 0.25, 0.38),
    AvatarHue('ocean', 200, 0.90, 0.30),
  ];

  static const neutral = AvatarColors(AppColors.avatarText, AppColors.avatarBg);

  static int indexOf(String name) {
    final runes = name.trim().toLowerCase().runes.toList();
    if (runes.isEmpty) return -1;
    return (runes.first * 31 + runes.last * 17 + runes.length * 13) %
        hues.length;
  }

  static AvatarColors fromName(String name) {
    final hue = hueOf(name);
    return hue == null ? neutral : colorsOf(hue);
  }

  /// The hue [fromName] draws from, or null for a name with no letters (the
  /// neutral avatar). The one derivation behind every avatar and chat colour.
  static AvatarHue? hueOf(String name) {
    final index = indexOf(name);
    return index < 0 ? null : hues[index];
  }

  static const minNameContrast = 4.5;
  static final _inkCache = <String, AvatarColors>{};

  /// The colours of one person everywhere they show: the avatar's background
  /// and letter come from [fromName]; [AvatarColors.foreground] of the result
  /// is also the person's name text on [surface], darkened step by step until
  /// it reads at [minNameContrast]. Cached per name and surface.
  static AvatarColors forPerson(
    String name, {
    Color surface = AppColors.bubbleIn,
  }) {
    final key = '${surface.toARGB32()}|${name.trim().toLowerCase()}';
    return _inkCache[key] ??= readable(fromName(name), surface);
  }

  /// [c] with its letter colour darkened until it reads at [minNameContrast]
  /// on [surface]; the one rule behind a person's name colour.
  static AvatarColors readable(AvatarColors c, Color surface) {
    var ink = c.foreground;
    var hsl = HSLColor.fromColor(ink);
    for (var i = 0; i < 12 && contrast(ink, surface) < minNameContrast; i++) {
      hsl = hsl.withLightness((hsl.lightness - 0.03).clamp(0.0, 1.0));
      ink = hsl.toColor();
    }
    return AvatarColors(ink, c.background);
  }

  static AvatarColors colorsOf(AvatarHue hue) => AvatarColors(
    HSLColor.fromAHSL(
      1,
      hue.hue,
      hue.foregroundSaturation,
      hue.foregroundLightness,
    ).toColor(),
    HSLColor.fromAHSL(
      1,
      hue.hue,
      backgroundSaturation,
      backgroundLightness,
    ).toColor(),
  );

  /// WCAG contrast ratio of two opaque colours.
  static double contrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final hi = la > lb ? la : lb;
    final lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }
}
