import 'package:flutter/material.dart';

/// A tool of the photo editor, in the order of the bottom toolbar. Drawing
/// and text join this list later.
enum PhotoEditTool {
  crop(label: 'Crop', icon: Icons.crop);

  const PhotoEditTool({required this.label, required this.icon});

  final String label;
  final IconData icon;
}

/// The shape the crop frame is held to.
enum CropPreset {
  free('Free'),
  original('Original'),
  square('Square', ratio: 1),
  fourThree('4:3', ratio: 4 / 3),
  threeFour('3:4', ratio: 3 / 4),
  sixteenNine('16:9', ratio: 16 / 9),
  nineSixteen('9:16', ratio: 9 / 16);

  const CropPreset(this.label, {this.ratio});

  final String label;

  /// Width divided by height; null for [free] and [original] (which takes
  /// the photo's own).
  final double? ratio;

  bool get isFree => this == free;

  /// The same preset for a photo turned a quarter: 4:3 becomes 3:4.
  CropPreset get turned => switch (this) {
    fourThree => threeFour,
    threeFour => fourThree,
    sixteenNine => nineSixteen,
    nineSixteen => sixteenNine,
    _ => this,
  };
}

/// The eight grips of the crop frame.
enum FrameHandle {
  topLeft(isLeft: true, isTop: true),
  top(isTop: true),
  topRight(isRight: true, isTop: true),
  right(isRight: true),
  bottomRight(isRight: true, isBottom: true),
  bottom(isBottom: true),
  bottomLeft(isLeft: true, isBottom: true),
  left(isLeft: true);

  const FrameHandle({
    this.isLeft = false,
    this.isRight = false,
    this.isTop = false,
    this.isBottom = false,
  });

  final bool isLeft;
  final bool isRight;
  final bool isTop;
  final bool isBottom;

  bool get isCorner => (isLeft || isRight) && (isTop || isBottom);
  bool get movesX => isLeft || isRight;
  bool get movesY => isTop || isBottom;
}
