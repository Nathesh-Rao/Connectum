import 'package:flutter/painting.dart';

/// The chat bubble shell's corner radius (dp): every bubble kind reads it.
const double kBubbleRadius = 8;

/// Inner cards of a bubble (file card, quote block, link preview) and media
/// that sits inside the bubble's padding.
const double kBubbleInnerRadius = 6;

/// The border of a record bubble, drawn along the bubble path.
const double kBubbleRecordBorderWidth = 1.5;

class AppRadius {
  AppRadius._();

  static const double xs = 8;
  static const double control = 10;
  static const double md = 12;
  static const double card = 14;
  static const double bubble = 15;
  static const double lg = 16;
  static const double sheet = 20;
  static const double formsSheet = 28;
  static const double pill = 999;
  static const double tile = 11;
  static const double cell = 8;
  static const double segment = 7;
  static const double badge = 4;
  static const double bubbleTail = 4;

  /// The chat bubble shell: one radius for every message kind, and the radius
  /// of media inside it (the outer radius minus the vertical padding).
  static const double chatBubble = kBubbleRadius;
  static const double chatBubbleInner = kBubbleInnerRadius;
  static const double composerPill = 25;
  static const double composerCard = 24;

  static const controlAll = BorderRadius.all(Radius.circular(control));
  static const mdAll = BorderRadius.all(Radius.circular(md));
  static const lgAll = BorderRadius.all(Radius.circular(lg));
  static const cardAll = BorderRadius.all(Radius.circular(card));
  static const pillAll = BorderRadius.all(Radius.circular(pill));
  static const sheetTop = BorderRadius.vertical(top: Radius.circular(sheet));
}
