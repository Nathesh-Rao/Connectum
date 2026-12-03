import 'package:flutter/widgets.dart';

/// One capture size: the logical size of the frame, the pixel ratio it is
/// exported at, and the system insets it pretends to have (the status bar
/// and the home indicator or navigation area).
class StudioPreset {
  const StudioPreset({
    required this.id,
    required this.label,
    required this.detail,
    required this.size,
    required this.pixelRatio,
    required this.insets,
  });

  final String id;
  final String label;
  final String detail;

  /// Logical size; [Size.zero] means the size of the screen it runs on.
  final Size size;
  final double pixelRatio;
  final EdgeInsets insets;

  bool get isDeviceSize => size == Size.zero;

  static const iphone69 = StudioPreset(
    id: 'iphone69',
    label: 'iPhone 6.9"',
    detail: '430 x 932 @3x = 1290 x 2796',
    size: Size(430, 932),
    pixelRatio: 3,
    insets: EdgeInsets.only(top: 59, bottom: 34),
  );

  static const ipad13 = StudioPreset(
    id: 'ipad13',
    label: 'iPad 13"',
    detail: '1032 x 1376 @2x = 2064 x 2752',
    size: Size(1032, 1376),
    pixelRatio: 2,
    insets: EdgeInsets.only(top: 24, bottom: 20),
  );

  static const android = StudioPreset(
    id: 'android',
    label: 'Android phone',
    detail: '411 x 731 @2.625x = 1080 x 1920',
    size: Size(411, 731),
    pixelRatio: 2.625,
    insets: EdgeInsets.only(top: 24, bottom: 16),
  );

  static const device = StudioPreset(
    id: 'device',
    label: 'Device size',
    detail: 'This screen, no fixed export size',
    size: Size.zero,
    pixelRatio: 0,
    insets: EdgeInsets.zero,
  );

  static const all = [iphone69, ipad13, android, device];

  static StudioPreset byId(String id) =>
      all.firstWhere((p) => p.id == id, orElse: () => iphone69);
}
