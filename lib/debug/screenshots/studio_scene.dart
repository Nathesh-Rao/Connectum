import 'package:flutter/widgets.dart';

/// One screenshot scene: a frame of the real UI on fake data. Adding a scene
/// is one entry in [StudioRegistry.scenes] (see `docs/screenshot-studio.md`).
class StudioScene {
  const StudioScene({
    required this.id,
    required this.title,
    required this.group,
    required this.builder,
  });

  /// Used in the route (`/debug/screenshots/<id>`) and the PNG file name.
  final String id;
  final String title;

  /// The gallery heading ("Chat", later "Workspace", "Inbox").
  final String group;
  final WidgetBuilder builder;
}
