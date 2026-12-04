import 'package:connectum/core/theme/app_colors.dart';
import 'package:connectum/core/utils/avatar_palette.dart';
import 'package:connectum/core/utils/relative_time.dart';
import 'package:connectum/core/widgets/app_avatar.dart';
import 'package:connectum/core/widgets/app_unread_badge.dart';
import 'package:connectum/data/models/conversation.dart';
import 'package:connectum/data/profile/presence.dart';
import 'package:connectum/data/repositories/people_avatars.dart';
import 'package:connectum/features/chats/chats_controller.dart';
import 'package:connectum/features/chats/widgets/conversation_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _NoAvatars extends Fake implements PeopleAvatars {
  @override
  String? urlOf(String? username) => null;
}

class _FakeChats extends Fake implements ChatsController {
  @override
  final PeopleAvatars avatars = _NoAvatars();

  @override
  final designationTick = 0.obs;

  @override
  String designationOf(Conversation c) => '';

  @override
  final minute = DateTime.now().obs;

  @override
  Presence? moodFor(Conversation c) => null;

  @override
  AppPresenceDot presenceFor(Conversation c) {
    minute.value;
    return AppPresenceDot.none;
  }
}

final _ts = DateTime.now().millisecondsSinceEpoch;

void main() {
  Widget host(Conversation c) => MaterialApp(
    home: Scaffold(
      body: ConversationTile(
        conversation: c,
        controller: _FakeChats(),
        onTap: () {},
      ),
    ),
  );

  Conversation conv({bool isMuted = false}) => Conversation(
    convId: 'group:billing',
    kind: 'group',
    title: 'Billing Team',
    lastTs: _ts,
    unread: 3,
    isMuted: isMuted,
  );

  testWidgets('a voice note previews with a microphone and its length', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      host(
        Conversation(
          convId: 'dm:ann',
          kind: 'dm',
          title: 'Ann',
          lastTs: _ts,
          lastText:
              '[ATTACHMENT:{"kind":"audio","name":"Voice note (0:05)","size":"","url":"/uploads/a.webm","type":"audio/webm"}]',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Voice note (0:05)'), findsOneWidget);
    expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unread badge and time use the avatar colour', (tester) async {
    await tester.pumpWidget(host(conv()));
    await tester.pumpAndSettle();
    final tone = AvatarPalette.fromName('Billing Team').foreground;
    final badge = tester.widget<AppUnreadBadge>(find.byType(AppUnreadBadge));
    expect(badge.color, tone);
    final time = tester.widget<Text>(
      find.text(RelativeTime.label(_ts, DateTime.now())),
    );
    expect(time.style!.color, tone);
    expect(time.style!.fontWeight, FontWeight.w600);
  });

  testWidgets('read title weight is unread weight minus 100', (tester) async {
    FontWeight? weightOf(Conversation c) {
      return tester.widget<Text>(find.text('Billing Team')).style!.fontWeight;
    }

    await tester.pumpWidget(host(conv()));
    await tester.pumpAndSettle();
    final unread = weightOf(conv());
    expect(unread, FontWeight.w700);

    await tester.pumpWidget(
      host(
        Conversation(
          convId: 'group:billing',
          kind: 'group',
          title: 'Billing Team',
          lastTs: _ts,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(weightOf(conv()), FontWeight.w500);
  });

  testWidgets('a muted tile stays grey', (tester) async {
    await tester.pumpWidget(host(conv(isMuted: true)));
    await tester.pumpAndSettle();
    final badge = tester.widget<AppUnreadBadge>(find.byType(AppUnreadBadge));
    expect(badge.isMuted, isTrue);
    final time = tester.widget<Text>(
      find.text(RelativeTime.label(_ts, DateTime.now())),
    );
    expect(time.style!.color, AppColors.muted);
  });

  testWidgets('a waiting approval shows its line and the icon', (tester) async {
    final c =
        Conversation(
          convId: 'dm:ana',
          kind: 'dm',
          title: 'Ana Rao',
          lastTs: _ts,
        ).withWaitingApproval(
          text: 'Leave request waiting for your approval',
          count: 2,
        );
    await tester.pumpWidget(host(c));
    expect(
      find.text('Leave request waiting for your approval'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.fact_check_outlined), findsOneWidget);
    expect(c.unread, 2);
  });
}
