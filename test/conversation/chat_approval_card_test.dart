import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/features/conversation/chat_approvals.dart';
import 'package:connectum/features/conversation/widgets/bubble_shape.dart';
import 'package:connectum/features/conversation/widgets/chat_approval_card.dart';
import 'package:connectum/features/inbox/inbox.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../inbox/inbox_screen_support.dart';

Map<String, dynamic> raw(
  int id, {
  String status = 'pending',
  bool canRespond = true,
  String? resolvedBy,
  String caption = 'Leave request',
  List<Map<String, String>> summary = const [
    {'caption': 'Days', 'value': '3'},
  ],
}) => {
  'id': id,
  'type': 'submission',
  'status': status,
  'from': 'rhea',
  'fromName': 'Rhea Rao',
  'approvers': ['ana'],
  'direction': canRespond ? 'incoming' : 'outgoing',
  'canRespond': canRespond,
  'createdTs': DateTime(2026, 11, 20, 9, id).millisecondsSinceEpoch,
  'resolvedBy': ?resolvedBy,
  'resolvedTs': status == 'pending'
      ? null
      : DateTime(2026, 11, 21).millisecondsSinceEpoch,
  'data': {'caption': caption, 'tstruct': 'leave', 'summary': summary},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InboxRig rig;
  late ChatApprovals chat;
  final offline = false.obs;

  Future<void> boot(WidgetTester t, List<Map<String, dynamic>> rows) async {
    rig = InboxRig();
    addTearDown(rig.dispose);
    rig.routes['req.list'] = (_) => {'requests': rows, 'total': rows.length};
    rig.routes['req.respond'] = (args) => {
      'request': {
        ...rows.firstWhere((r) => r['id'] == args['id']),
        'status': args['action'] == 'accept' ? 'accepted' : 'rejected',
        'canRespond': false,
        'resolvedBy': 'ana',
        'resolvedTs': DateTime(2026, 11, 22).millisecondsSinceEpoch,
      },
    };
    chat = ChatApprovals(
      approvals: rig.approvalRepo,
      peer: 'rhea',
      me: () => 'ana',
      nameOf: (u) => u == 'rhea' ? 'Rhea Rao' : u,
      pictureOf: (_) => null,
      isOnline: () => !offline.value,
    );
    await t.runAsync(() async {
      await rig.approvalRepo.refresh();
    });
  }

  Future<void> show(
    WidgetTester t, {
    double width = 320,
    double scale = 1.3,
  }) async {
    t.view.physicalSize = Size(width, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: Obx(
                () => Column(
                  children: [
                    for (final a in chat.cards)
                      ChatApprovalCard(
                        approvals: chat,
                        request: a,
                        isOffline: () => offline.value,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  testWidgets(
    'a waiting request has its three answers, no overflow at 320 / 1.3',
    (t) async {
      offline.value = false;
      await boot(t, [
        raw(1, caption: 'A very long leave request form caption that goes on'),
      ]);
      await show(t);
      expect(find.byKey(const ValueKey('approval-action-bar')), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('answering updates the Inbox list and count (one state)', (
    t,
  ) async {
    offline.value = false;
    await boot(t, [raw(1)]);
    await show(t);
    expect(rig.approvalRepo.count.value, 1);
    await t.runAsync(
      () => chat.respond(chat.cards.first, ApprovalAction.accept),
    );
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(seconds: 2));
    expect(rig.approvalRepo.count.value, 0);
    expect(rig.approvalRepo.all.first.status, 'accepted');
    expect(find.byKey(const ValueKey('approval-action-bar')), findsNothing);
    expect(find.text('Approved'), findsWidgets);
  });

  testWidgets('answered on the web: the live event clears the buttons', (
    t,
  ) async {
    offline.value = false;
    await boot(t, [raw(1)]);
    await show(t);
    rig.approvalRepo.onEvent({
      'type': 'sd_event',
      'event': 'request_resolved',
      'data': {
        'request': raw(
          1,
          status: 'rejected',
          canRespond: false,
          resolvedBy: 'sam',
        ),
      },
    });
    await t.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('approval-action-bar')), findsNothing);
    expect(rig.approvalRepo.count.value, 0);
  });

  testWidgets('the same event twice leaves one card', (t) async {
    offline.value = false;
    await boot(t, [raw(1)]);
    final created = {
      'type': 'sd_event',
      'event': 'request_created',
      'data': {'request': raw(2)},
    };
    rig.approvalRepo.onEvent(created);
    rig.approvalRepo.onEvent(created);
    expect(chat.cards.map((a) => a.id), [1, 2]);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('a request I sent has no buttons', (t) async {
    offline.value = false;
    await boot(t, [
      raw(1, canRespond: false, status: 'accepted', resolvedBy: 'ana'),
    ]);
    await show(t);
    expect(find.byKey(const ValueKey('approval-action-bar')), findsNothing);
  });

  testWidgets('offline: no buttons and a hint', (t) async {
    await boot(t, [raw(1)]);
    offline.value = true;
    addTearDown(() => offline.value = false);
    await show(t);
    expect(find.byKey(const ValueKey('approval-action-bar')), findsNothing);
    expect(find.text(ApprovalTexts.offlineAnswer), findsOneWidget);
    expect(
      await t.runAsync(
        () => chat.respond(chat.cards.first, ApprovalAction.accept),
      ),
      AnswerResult.failed,
    );
  });

  testWidgets('a card with no fields still draws', (t) async {
    offline.value = false;
    await boot(t, [raw(1, summary: const [])]);
    await show(t);
    expect(t.takeException(), isNull);
  });

  testWidgets('a request card is a record bubble: tail, small radius, border '
      'in the strong colour of the chat', (t) async {
    offline.value = false;
    await boot(t, [raw(1)]);
    await show(t);
    final shape =
        t
                .widget<Material>(
                  find
                      .descendant(
                        of: find.byKey(const ValueKey('approval-card-1')),
                        matching: find.byType(Material),
                      )
                      .first,
                )
                .shape
            as BubbleShape;
    expect(shape.hasTail, isTrue);
    expect(shape.isTailOnRight, isFalse);
    expect(shape.radius, kBubbleRadius);
    expect(shape.borderWidth, kBubbleRecordBorderWidth);
    expect(
      shape.borderColor,
      ChatPalette.neutral.recordBorderFor(isMine: false),
    );
  });

  testWidgets('unsupported kind card shows its text and time', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: UnsupportedMessageCard(time: '9:30 AM', isMine: false),
        ),
      ),
    );
    expect(
      find.textContaining(UnsupportedMessageCard.text, findRichText: true),
      findsOneWidget,
    );
    expect(find.text('9:30 AM'), findsOneWidget);
  });
}
