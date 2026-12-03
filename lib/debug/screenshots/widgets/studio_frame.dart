import 'package:flutter/material.dart';

import 'mock_status_bar.dart';

/// The exact-size, frozen frame a scene is drawn in and captured from: a fixed
/// logical size and pixel ratio, text scale 1, light only, reduced motion (no
/// typing dots, cursor, shimmer or entrance), the preset's safe area and an
/// optional mock status bar. The [RepaintBoundary] under [frameKey] is what
/// the export reads.
class StudioFrame extends StatelessWidget {
  const StudioFrame({
    super.key,
    required this.child,
    required this.size,
    required this.pixelRatio,
    required this.insets,
    required this.hasMockStatus,
    this.frameKey,
  });

  final Widget child;
  final Size size;
  final double pixelRatio;
  final EdgeInsets insets;
  final bool hasMockStatus;
  final GlobalKey? frameKey;

  @override
  Widget build(BuildContext context) {
    final data = MediaQueryData(
      size: size,
      devicePixelRatio: pixelRatio,
      textScaler: TextScaler.noScaling,
      padding: insets,
      viewPadding: insets,
      disableAnimations: true,
      platformBrightness: Brightness.light,
    );
    return RepaintBoundary(
      key: frameKey,
      child: SizedBox.fromSize(
        size: size,
        child: MediaQuery(
          data: data,
          child: ClipRect(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Overlay(
                    initialEntries: [OverlayEntry(builder: (_) => child)],
                  ),
                ),
                if (hasMockStatus)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      child: MockStatusBar(height: insets.top),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
