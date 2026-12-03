import 'package:flutter/painting.dart';

import 'app_colors.dart';

/// A solid colour, its tint (the solid at 13 % over white), a stronger tint
/// (20 %) and a darker shade of the same hue for text on the tints. The solid
/// reads at least 3:1 on its own tint; [strong] reads at least 4.5:1 on both
/// tints.
class AppTone {
  const AppTone(this.solid, this.strong);

  final Color solid;
  final Color strong;

  /// The solid as a fill under white text: the solid itself when white reads
  /// on it at 4.5:1, else the solid moved a quarter of the way to [strong]
  /// (same hue, a touch darker).
  Color get solidOnWhite =>
      _contrastOnWhite(solid) >= 4.5 ? solid : Color.lerp(solid, strong, 0.25)!;

  static double _contrastOnWhite(Color c) =>
      1.05 / (c.computeLuminance() + 0.05);

  Color get tint =>
      Color.alphaBlend(solid.withValues(alpha: 0.13), AppColors.white);

  /// Halfway between [tint] and [tintStrong]: the band of an Inbox card.
  Color get tintMedium => Color.lerp(tint, tintStrong, 0.5)!;

  Color get tintStrong =>
      Color.alphaBlend(solid.withValues(alpha: 0.20), AppColors.white);
}

/// A fixed pair for one info container: a pale warm container and a dark amber
/// on-colour (8.5:1 or more). Not tied to any chat's accent.
class AppInfoTone {
  const AppInfoTone(this.container, this.onContainer);

  final Color container;
  final Color onContainer;
}

/// The default palette of the notification icons and priority pills, by
/// meaning.
class AppTones {
  AppTones._();

  static const red = AppTone(Color(0xFFC62828), Color(0xFF8E1B1B));
  static const green = AppTone(Color(0xFF15803D), Color(0xFF115E2D));

  /// Amber: the one yellow of the app. It means "waiting for you" on an Inbox
  /// record and nothing else.
  static const yellow = AppTone(Color(0xFFB45F06), Color(0xFF7A3F04));

  /// Gold amber: lighter and yellower than [yellow].
  static const amber = AppTone(Color(0xFFA66A00), Color(0xFF6B4300));
  static const blue = AppTone(AppColors.primaryBright, AppColors.primaryStrong);
  static const violet = AppTone(AppColors.violet, AppColors.violetStrong);
  static const purple = AppTone(AppColors.purple, Color(0xFF4A2897));
  static const sky = AppTone(Color(0xFF0369A1), Color(0xFF075985));
  static const teal = AppTone(Color(0xFF0F766E), Color(0xFF0B5651));
  static const indigo = AppTone(AppColors.primaryStrong, Color(0xFF001F5C));

  /// The primary as a tone: the soft style of a main action.
  static const primary = AppTone(
    AppColors.primaryBright,
    AppColors.primaryStrong,
  );

  /// The three answers of an approval (Approve, Return, Decline): solid fills
  /// under a white icon (3:1 or more).
  static const approve = AppTone(Color(0xFF1E8645), Color(0xFF115E2D));
  static const sendBack = AppTone(Color(0xFFAC720B), Color(0xFF6B4300));
  static const decline = AppTone(Color(0xFFCB3A3A), Color(0xFF8E1B1B));

  /// The end-to-end notice at the top of an encrypted chat, and nothing else.
  static const notice = AppInfoTone(Color(0xFFFFF4D1), Color(0xFF4F3A00));
  static const slate = AppTone(Color(0xFF475569), Color(0xFF334155));
}
