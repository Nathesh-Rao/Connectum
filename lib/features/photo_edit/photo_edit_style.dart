import 'package:connectum/core/theme/theme.dart';

/// The sizes and colours of the photo editor's stage and crop frame.
class PhotoEditStyle {
  PhotoEditStyle._();

  /// The touch target of one grip, and what is drawn of it.
  static const handleHit = AppSpacing.minTapTarget;
  static const handleSize = AppSpacing.xl;
  static const handleStroke = 4.0;

  /// The veil over the photo outside the frame (light: no dark mode).
  static const scrimAlpha = 0.72;

  static const stageColor = AppColors.fill;
  static const lineColor = AppColors.primary;
  static const handleColor = AppColors.primary;
  static const handleHalo = AppColors.white;

  /// Large text grows the bars and labels only this far, so the stage keeps
  /// the room it needs to be worked with a thumb.
  static const maxTextScale = 1.2;
}
