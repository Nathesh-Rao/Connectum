import 'package:get/get.dart';

import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/notifications/local_notification_service.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/features/notifications/models/feed_item.dart';
import 'package:connectum/features/notifications/notification_router.dart';
import 'studio_clock.dart';
import 'studio_fakes.dart';

/// The notifications feed of the samples: every kind of item the app shows,
/// newest first, fictional people and places.
class StudioFeedData {
  StudioFeedData._();

  static FeedItem _item(
    String id, {
    required String title,
    required String message,
    required int hour,
    required int minute,
    int daysAgo = 0,
    String priority = 'low',
    String? category,
    String? icon,
    String? actionType,
    String? actionLabel,
    String? chatId,
    bool isRead = false,
    bool isResolved = false,
    int count = 1,
    String? from,
  }) => FeedItem(
    id: id,
    priority: priority,
    category: category,
    title: title,
    message: message,
    ts: StudioClock.at(hour, minute, daysAgo: daysAgo),
    icon: icon,
    isRead: isRead,
    actionType: actionType,
    actionLabel: actionLabel,
    chatId: chatId,
    count: count,
    isResolved: isResolved,
    from: from,
  );

  static List<FeedItem> all() => [
    _item(
      'f1',
      title: 'Priya Nair mentioned you',
      message:
          '@maya can you confirm the Harbor Street delivery window before noon?',
      hour: 9,
      minute: 35,
      priority: 'high',
      icon: 'mention',
      actionType: 'open_message',
      actionLabel: 'Open chat',
      chatId: 'room-operations-team',
      from: 'priya',
    ),
    _item(
      'f2',
      title: 'Approval needed: Purchase request',
      message: 'Daniel Okoye asks you to approve 12 site tablets for 18,400.',
      hour: 9,
      minute: 19,
      priority: 'high',
      category: 'approvals',
      actionType: 'approvals',
      actionLabel: 'Review',
      from: 'daniel',
    ),
    _item(
      'f3',
      title: 'Task assigned: Inspect scaffold, Block C',
      message: 'Sofia Marin assigned it to you. Due Thursday.',
      hour: 8,
      minute: 30,
      priority: 'medium',
      category: 'tasks',
      actionType: 'task',
      actionLabel: 'Open task',
      from: 'sofia',
    ),
    _item(
      'f4',
      title: 'Operations Team',
      message: 'Liam Brooks: Pallets arrived at gate 2, checking them in now.',
      hour: 7,
      minute: 52,
      actionType: 'open_chat',
      chatId: 'room-operations-team',
      count: 6,
    ),
    _item(
      'f5',
      title: 'Expense claim approved',
      message: 'Sofia Marin approved EC-1042 for 86.40.',
      hour: 7,
      minute: 10,
      priority: 'medium',
      category: 'submissions',
      actionType: 'submissions',
      actionLabel: 'View',
      isRead: true,
    ),
    _item(
      'f6',
      title: 'Leave request returned',
      message: 'Hana Sato returned it with a note: please add cover details.',
      hour: 17,
      minute: 20,
      daysAgo: 1,
      priority: 'high',
      category: 'submissions',
      actionType: 'submissions',
      actionLabel: 'Edit and resubmit',
    ),
    _item(
      'f7',
      title: 'Purchase request declined',
      message: 'Daniel Okoye rejected PR-2208: over the quarterly budget.',
      hour: 15,
      minute: 5,
      daysAgo: 1,
      priority: 'high',
      isRead: true,
    ),
    _item(
      'f8',
      title: 'Ticket TK-311 is in progress',
      message: 'Hana Sato picked up "Gate sensor offline".',
      hour: 11,
      minute: 45,
      daysAgo: 1,
      priority: 'medium',
      category: 'tickets',
      actionType: 'tickets',
      isRead: true,
    ),
    _item(
      'f9',
      title: 'Reminder: timesheets close Friday',
      message: 'Submit this week before 17:00 so payroll can run.',
      hour: 9,
      minute: 0,
      daysAgo: 2,
      priority: 'medium',
      category: 'reminders',
      icon: 'reminder',
    ),
    _item(
      'f10',
      title: 'New sign-in on iPhone 15',
      message:
          'Signed in from Lisbon. If this was not you, secure your account.',
      hour: 21,
      minute: 12,
      daysAgo: 3,
      priority: 'high',
      category: 'security',
    ),
    _item(
      'f11',
      title: 'Priya Nair',
      message: 'Sent you the deck for Thursday.',
      hour: 18,
      minute: 40,
      daysAgo: 3,
      actionType: 'open_message',
      chatId: 'user-priya',
      from: 'priya',
      isRead: true,
    ),
    _item(
      'f12',
      title: 'Hana Sato joined Operations Team',
      message: 'Added by Liam Brooks.',
      hour: 10,
      minute: 15,
      daysAgo: 4,
      category: 'team',
      isRead: true,
    ),
    _item(
      'f13',
      title: 'Holiday schedule',
      message: 'The office closes at 13:00 on 24 December. See the calendar.',
      hour: 12,
      minute: 0,
      daysAgo: 6,
      category: 'announcements',
      actionType: 'broadcast',
      isRead: true,
    ),
    _item(
      'f14',
      title: 'Task closed: Site induction',
      message: 'Liam Brooks marked it done.',
      hour: 16,
      minute: 30,
      daysAgo: 5,
      priority: 'resolved',
      category: 'tasks',
      isRead: true,
      isResolved: true,
    ),
    _item(
      'f15',
      title: 'Delivery note signed',
      message: 'Daniel Okoye signed DN-7731 on site.',
      hour: 14,
      minute: 20,
      daysAgo: 7,
      priority: 'resolved',
      isRead: true,
      isResolved: true,
    ),
  ];

  /// The counts the chips show.
  static FeedCounts counts(List<FeedItem> items) => FeedCounts(
    high: items.where((i) => i.priority == 'high').length,
    medium: items.where((i) => i.priority == 'medium').length,
    low: items.where((i) => i.priority == 'low').length,
    resolved: items.where((i) => i.isResolved).length,
    unread: items.where((i) => !i.isRead).length,
    total: items.where((i) => !i.isResolved).length,
  );
}

/// The feed on a socket that never opens: the list is what the scene sets,
/// nothing is read or written.
class StudioFeed extends FeedRepository {
  StudioFeed(StudioSocket socket, StudioStore store, List<FeedItem> list)
    : super(socket, store, _NoE2e()) {
    items.assignAll(list);
    counts.value = StudioFeedData.counts(list);
    isLoading.value = false;
  }

  @override
  Future<void> refresh() async {}

  @override
  Future<void> ensureFilter(String priority, bool isUnreadOnly) async {}

  @override
  Future<void> loadMore(String priority, bool isUnreadOnly) async {}

  @override
  bool hasMore(String priority, bool isUnreadOnly) => false;

  @override
  Future<String?> readableText(FeedItem item) async => item.message;
}

class _NoE2e implements E2eRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// What the notifications screen reads of the notification service: three
/// switches. Nothing is asked of the system.
class StudioNotificationService implements LocalNotificationService {
  StudioNotificationService({bool isEnabled = true}) {
    this.isEnabled.value = isEnabled;
  }

  @override
  final isEnabled = true.obs;

  @override
  final wasAsked = false.obs;

  @override
  final shouldNotifyGroups = true.obs;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class StudioNotificationRouter implements NotificationRouter {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class StudioConversations implements ConversationRepository {
  @override
  final conversations = <Conversation>[].obs;

  @override
  Stream<String> get liveNotices => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
