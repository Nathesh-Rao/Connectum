import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/features/notifications/models/feed_item.dart';
import 'package:connectum/features/notifications/notification_style.dart';
import 'package:connectum/features/notifications/notification_texts.dart';
import 'package:connectum/features/notifications/notifications_controller.dart';
import 'package:connectum/features/notifications/notifications_view.dart';
import 'package:connectum/features/notifications/widgets/feed_tile.dart';
import 'package:connectum/features/notifications/widgets/notification_permission_sheet.dart';
import 'package:connectum/features/notifications/widgets/notifications_more_menu.dart';
import '../data/studio_feed.dart';
import '../data/studio_fakes.dart';
import '../studio_scope_binding.dart';
import '../widgets/studio_sheet.dart';

enum NotificationsMode { all, actions, swipe, empty, permissionRow, permission }

/// The real Notifications screen on a feed that is set in memory. [mode]
/// picks the frame: the full list, the three-dot menu open, a swipe in
/// progress, the empty state, the "notifications are off" row, or the
/// permission explainer over the list.
class NotificationsScene extends StatelessWidget {
  const NotificationsScene({super.key, required this.mode});

  final NotificationsMode mode;

  NotificationsController _make() {
    final store = StudioStore();
    final connectivity = StudioConnectivity();
    final socket = StudioSocket(store, connectivity);
    final items = mode == NotificationsMode.empty
        ? <FeedItem>[]
        : StudioFeedData.all();
    return NotificationsController(
      feed: StudioFeed(socket, store, items),
      router: StudioNotificationRouter(),
      notifications: StudioNotificationService(
        isEnabled: mode != NotificationsMode.permissionRow,
      ),
      connectivity: connectivity,
      conversations: StudioConversations(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return StudioScope<NotificationsController>(
      create: _make,
      builder: (context, _) => Stack(
        children: [
          const Positioned.fill(child: NotificationsView()),
          if (mode == NotificationsMode.actions)
            Positioned(
              top: top + AppSpacing.xxs + AppSpacing.badgedIconHit,
              right: AppSpacing.popupMenuMargin,
              width: AppSpacing.popupMenuMaxWidth,
              child: AppPopupMenuCard(
                items: NotificationsMoreMenu.menuItems(
                  shouldNotifyGroups: true.obs,
                  isUnreadOnly: false.obs,
                  onSelected: (_) {},
                ),
              ),
            ),
          if (mode == NotificationsMode.swipe) const _SwipeOverlay(),
          if (mode == NotificationsMode.permission) const _PermissionOverlay(),
        ],
      ),
    );
  }
}

/// A tile dragged half way: what a swipe reveals (the real background and
/// tile) over the second row of the list.
class _SwipeOverlay extends StatelessWidget {
  const _SwipeOverlay();

  @override
  Widget build(BuildContext context) {
    final item = StudioFeedData.all()[1];
    final style = styleFor(item);
    final top = MediaQuery.paddingOf(context).top;
    return Positioned(
      top: top + 266,
      left: 0,
      right: 0,
      child: Material(
        color: AppColors.white,
        child: Stack(
          children: [
            Positioned.fill(child: FeedSwipeBackground(style: style)),
            Transform.translate(
              offset: const Offset(-64, 0),
              child: Material(
                color: AppColors.white,
                child: FeedTile(
                  item: item,
                  readText: (i) async => i.message,
                  onTap: () {},
                  onMenu: (_) {},
                  onDismissed: () {},
                  topPadding: AppSpacing.sm,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The explainer before the system prompt, drawn in the frame (a sheet route
/// would be outside the capture).
class _PermissionOverlay extends StatelessWidget {
  const _PermissionOverlay();

  @override
  Widget build(BuildContext context) => const StudioSheet(
    title: NotificationTexts.permissionTitle,
    maxHeightFraction: 0.6,
    child: NotificationPermissionSheet(),
  );
}
