import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/socket/socket.dart';
import 'package:connectum/features/conversation/chat_approvals.dart';
import 'package:connectum/features/conversation/conversation.dart';
import 'package:connectum/features/conversation/widgets/chat_approval_card.dart';
import 'package:connectum/features/inbox/inbox.dart';
import 'package:connectum/features/notifications/notifications.dart';
import 'package:connectum/features/workspace/models/requests_notice.dart';
import 'package:connectum/features/workspace/widgets/api_message_card.dart';
import 'package:connectum/features/workspace/widgets/requests_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../inbox/inbox_screen_support.dart';

Map<String, dynamic> _associate(
  int id, {
  String status = 'pending',
  bool outgoing = false,
}) => {
  'id': id,
  'type': 'associate',
  'status': status,
  'from': outgoing ? 'ana' : 'rhea',
  'fromName': outgoing ? 'Ana Iyer' : 'Rhea Venkataraman-Subramanian',
  'subject': outgoing ? 'meg' : 'ana',
  'subjectName': outgoing ? 'Meg Das' : 'Ana Iyer',
  'approvers': [outgoing ? 'meg' : 'ana'],
  'direction': outgoing ? 'outgoing' : 'incoming',
  'canRespond': !outgoing && status == 'pending',
  'createdTs': DateTime(2026, 12, 1, 9, id).millisecondsSinceEpoch,
  if (status != 'pending') 'resolvedBy': outgoing ? 'meg' : 'ana',
  if (status != 'pending') 'resolvedByName': outgoing ? 'Meg Das' : 'Ana Iyer',
  if (status != 'pending')
    'resolvedTs': DateTime(2026, 12, 2).millisecondsSinceEpoch,
  'data': <String, dynamic>{},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InboxRig rig;

  ChatApprovals cards() => ChatApprovals(
    approvals: rig.approvalRepo,
    peer: '',
    isWorkspace: true,
    me: () => 'ana',
    nameOf: (u) => u,
    pictureOf: (_) => null,
    isOnline: () => true,
  );

  Future<void> boot(WidgetTester t, List<Map<String, dynamic>> rows) async {
    rig = InboxRig();
    addTearDown(rig.dispose);
    rig.routes['req.list'] = (_) => {'requests': rows, 'total': rows.length};
    await t.runAsync(() async => rig.approvalRepo.refresh());
  }

  Future<void> host(
    WidgetTester t,
    Widget child, {
    double width = 400,
    double scale = 1,
  }) async {
    t.view.physicalSize = Size(width, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
  }

  const sizes = [(400.0, 1.0), (320.0, 1.3)];

  for (final (width, scale) in sizes) {
    for (final (name, row, title, answers) in [
      ('incoming', _associate(1), 'Connection request', true),
      (
        'accepted',
        _associate(2, status: 'accepted', outgoing: true),
        'Your connection request was approved',
        false,
      ),
      (
        'declined',
        _associate(3, status: 'rejected'),
        "You declined Ana Iyer's connection request",
        false,
      ),
    ]) {
      testWidgets('$name request card at $width / $scale', (t) async {
        await boot(t, [row]);
        final chat = cards();
        await host(
          t,
          ChatApprovalCard(
            approvals: chat,
            request: chat.cards.single,
            isOffline: () => false,
          ),
          width: width,
          scale: scale,
        );
        expect(find.text(title), findsOneWidget);
        expect(
          find.byKey(const ValueKey('approval-action-bar')),
          answers ? findsOneWidget : findsNothing,
        );
        expect(t.takeException(), isNull);
      });
    }

    for (final isAsked in [false, true]) {
      testWidgets('the refused notice, asked=$isAsked, at $width / $scale', (
        t,
      ) async {
        final notice = ConnectNotice.of(
          const [
            Message(
              msgId: 'temp-1',
              convId: 'dm:rhea',
              sender: 'ana',
              isMine: true,
              text: 'hi',
              ts: 1,
              status: MessageStatus.failed,
              failReason: 'not_associated',
            ),
          ],
          peer: 'rhea',
          isConnected: false,
          isAsked: isAsked,
        )!;
        var asked = 0;
        await host(
          t,
          ConnectNoticeRow(
            text: notice.item.label,
            onAsk: notice.item.canAsk ? () => asked++ : null,
          ),
          width: width,
          scale: scale,
        );
        if (isAsked) {
          expect(find.text('Ask to connect'), findsNothing);
          expect(
            find.textContaining('Connection request sent to @rhea'),
            findsOneWidget,
          );
        } else {
          expect(
            find.text("You can't message this person yet."),
            findsOneWidget,
          );
          await t.tap(find.text('Ask to connect'));
          expect(asked, 1);
        }
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('banner, API card, link preview and an unknown kind at '
        '$width / $scale', (t) async {
      var reviewed = 0;
      var resolved = 0;
      await host(
        t,
        Column(
          children: [
            RequestsBanner(
              notice: const RequestsNotice(
                '12 requests waiting for your decision',
                'Open each one to see the details, then approve or decline.',
                'Review',
              ),
              onReview: () => reviewed++,
            ),
            ApiMessageCard(
              item: const FeedItem(
                id: '1',
                category: 'api',
                title: 'A very long title from another system entirely',
                message: 'Done',
                source: 'billing',
                outcome: 'success',
                httpStatus: 200,
                data: {'ok': true},
              ),
              onResolve: () => resolved++,
              onDismiss: () {},
            ),
            const LinkPreviewCard(
              preview: LinkPreview(
                url: 'https://example.com/a/very/long/path',
                title: 'Example title',
                description: 'About it',
              ),
              isMine: false,
            ),
            const UnsupportedMessageCard(time: '10:00', isMine: false),
          ],
        ),
        width: width,
        scale: scale,
      );
      await t.tap(find.text('Review'));
      await t.tap(find.text('Mark resolved'));
      expect((reviewed, resolved), (1, 1));
      expect(find.text('Succeeded · HTTP 200'), findsOneWidget);
      expect(find.text('example.com'), findsOneWidget);
      expect(
        find.textContaining(
          "isn't supported on mobile yet",
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    });
  }

  test('no notice for a connected person or another failure', () {
    const m = Message(
      msgId: '1',
      convId: 'dm:rhea',
      sender: 'ana',
      isMine: true,
      text: 'hi',
      ts: 1,
      status: MessageStatus.failed,
      failReason: 'message too long',
    );
    expect(
      ConnectNotice.of([m], peer: 'rhea', isConnected: false, isAsked: false),
      isNull,
    );
    expect(
      ConnectNotice.of(
        [m.copyWith(failReason: 'not_allowed')],
        peer: 'rhea',
        isConnected: true,
        isAsked: false,
      ),
      isNull,
    );
  });

  testWidgets('a connection answer shows at once and goes back on a refusal', (
    t,
  ) async {
    await boot(t, [_associate(1)]);
    rig.routes['req.respond'] = (_) => throw const SocketCallError('busy');
    final chat = cards();
    final seen = <String>[];
    ever(rig.approvalRepo.all, (all) => seen.add(all.single.status));
    await t.runAsync(
      () => chat.respond(chat.cards.single, ApprovalAction.accept),
    );
    await t.pump(const Duration(seconds: 9));
    expect(seen.first, 'accepted');
    expect(rig.approvalRepo.all.single.status, 'pending');
    expect(rig.approvalRepo.count.value, 1);
  });
}
