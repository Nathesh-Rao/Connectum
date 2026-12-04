import 'package:flutter/material.dart';

import 'package:connectum/data/models/models.dart';
import '../ticket_detail_controller.dart';
import '../widgets/ticket_action_sheet.dart';
import 'card_menu.dart';

/// What a record card of a list offers (the Inbox's record cards and the Smart
/// view's): the server's own actions (`record.actions`: Send, Update status)
/// and History, in that order, and what each does. One place, so the two
/// cannot differ.
class RecordCardCommands {
  RecordCardCommands._();

  static List<CardMenuItem> items(RecordState? state) =>
      CardMenu.build(record: state, canOpenHistory: true);

  /// History opens the record's screen; a record action opens its sheet over
  /// [root].
  static void run(
    BuildContext root,
    CardMenuItem item, {
    required TicketDetailController Function() detail,
    required VoidCallback openRecord,
  }) {
    if (item.id == CardMenuItem.history) {
      openRecord();
    } else if (item.isRecordAction && item.isEnabled && root.mounted) {
      TicketActionSheet.show(root, detail(), item.recordActionId);
    }
  }
}
