import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/widgets/widgets.dart';
import '../workspace_controller.dart';

/// The pinned notes under the header: the shared pinned bar and list.
class WorkspacePins extends StatelessWidget {
  const WorkspacePins({super.key, required this.controller});

  final WorkspaceController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    void open(String id) => fireAndLog('workspace_pins', () => c.openNote(id));
    void unpin(String id) =>
        fireAndLog('workspace_pins', () => c.unpinNote(id));
    return Obx(() {
      final pins = c.pinnedEntries;
      return PinnedBar(
        pins: pins,
        index: pins.isEmpty ? 0 : c.pinIndex(pins),
        onTap: () => fireAndLog('workspace_pins', () => c.tapPinnedBar(pins)),
        onOpenList: () => fireAndLog(
          'workspace_pins',
          () => PinnedList.show(
            context,
            pins: () => c.pinnedEntries,
            onOpen: open,
            onUnpin: unpin,
          ),
        ),
        onUnpin: unpin,
      );
    });
  }
}
