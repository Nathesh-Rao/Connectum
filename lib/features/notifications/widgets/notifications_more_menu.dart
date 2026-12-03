import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/widgets/widgets.dart';
import '../notification_texts.dart';

enum NotificationsMenuItem {
  notifyGroups,
  unreadOnly,
  markAllRead,
  markAllResolved,
  clearResolved,
}

/// The three-dot menu of the Notifications screen: the two switches, then the
/// bulk actions.
class NotificationsMoreMenu extends StatelessWidget {
  const NotificationsMoreMenu({
    super.key,
    required this.shouldNotifyGroups,
    required this.isUnreadOnly,
    required this.onSelected,
  });

  final RxBool shouldNotifyGroups;
  final RxBool isUnreadOnly;
  final ValueChanged<NotificationsMenuItem> onSelected;

  @override
  Widget build(BuildContext context) => AppPopupMenu(
    tooltip: NotificationTexts.menu,
    items: menuItems(
      shouldNotifyGroups: shouldNotifyGroups,
      isUnreadOnly: isUnreadOnly,
      onSelected: onSelected,
    ),
  );

  /// The rows of the menu card.
  static List<AppMenuItem> menuItems({
    required RxBool shouldNotifyGroups,
    required RxBool isUnreadOnly,
    required ValueChanged<NotificationsMenuItem> onSelected,
  }) {
    return [
      AppMenuItem(
        icon: Icons.notifications_active_rounded,
        label: NotificationTexts.notifyGroups,
        switchValue: shouldNotifyGroups,
        onTap: () => onSelected(NotificationsMenuItem.notifyGroups),
      ),
      AppMenuItem(
        icon: Icons.mark_email_unread_rounded,
        label: NotificationTexts.unreadOnly,
        switchValue: isUnreadOnly,
        onTap: () => onSelected(NotificationsMenuItem.unreadOnly),
      ),
      AppMenuItem(
        icon: Icons.done_all_rounded,
        label: NotificationTexts.markAllRead,
        hasDividerBefore: true,
        onTap: () => onSelected(NotificationsMenuItem.markAllRead),
      ),
      AppMenuItem(
        icon: Icons.task_alt_rounded,
        label: NotificationTexts.markAllResolved,
        onTap: () => onSelected(NotificationsMenuItem.markAllResolved),
      ),
      AppMenuItem(
        icon: Icons.delete_sweep_rounded,
        label: NotificationTexts.clearResolved,
        isDanger: true,
        onTap: () => onSelected(NotificationsMenuItem.clearResolved),
      ),
    ];
  }
}
