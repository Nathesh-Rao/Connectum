import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/e2e/e2e_texts.dart';
import 'package:connectum/data/models/conversation.dart';
import 'package:connectum/data/models/message.dart';
import 'package:connectum/features/chats/chats_controller.dart';
import 'package:connectum/features/chats/widgets/conversation_tile.dart';
import 'package:connectum/features/conversation/models/chat_item.dart';
import 'package:connectum/features/conversation/widgets/e2e_sheets.dart';
import 'package:connectum/features/conversation/widgets/message_bubble.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

Message _locked({
  String? code = 'not_for_this_device',
  bool isMine = false,
  String id = '1',
}) => Message(
  msgId: id,
  convId: 'dm:priya',
  sender: isMine ? 'me' : 'priya',
  isMine: isMine,
  text: 'e2e1:{}',
  ts: DateTime(2026, 11, 20, 10).millisecondsSinceEpoch,
  status: MessageStatus.sent,
  isEncrypted: true,
  decryptState: 'cant_decrypt',
  unreadableCode: code,
);

class _FakeChats extends Fake implements ChatsController {
  @override
  final designationTick = 0.obs;

  @override
  String designationOf(Conversation c) => '';

  @override
  final minute = DateTime.now().obs;

  @override
  AppPresenceDot presenceFor(Conversation c) => AppPresenceDot.none;
}

void main() {
  Future<void> pumpBubble(
    WidgetTester t,
    Message m, {
    Message? original,
    double width = 320,
    double scale = 1.3,
    VoidCallback? onOpen,
    TextDirection direction = TextDirection.ltr,
  }) async {
    t.view.physicalSize = Size(width, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final replying = original == null
        ? m
        : Message(
            msgId: '2',
            convId: m.convId,
            sender: 'priya',
            isMine: false,
            text: 'reply',
            ts: m.ts,
            status: MessageStatus.sent,
            replyTo: original.msgId,
          );
    await t.pumpWidget(
      MaterialApp(
        builder: (context, c) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: Directionality(textDirection: direction, child: c!),
        ),
        home: Scaffold(
          body: ListView(
            children: [
              MessageBubble(
                item: ChatItem.message(replying, isGrouped: false),
                isDirect: true,
                original: original,
                onLongPress: () {},
                onRetry: () {},
                reactions: const [],
                onReact: (_) {},
                attachmentOf: (_) => const SizedBox(),
                people: const MentionPeople(me: 'me'),
                onReviewKey: () {},
                onOpenUnreadable: onOpen,
              ),
            ],
          ),
        ),
      ),
    );
  }

  group('the placeholder in the bubble', () {
    testWidgets('short line, Learn more, no long text, no lock emoji', (
      t,
    ) async {
      await pumpBubble(t, _locked());
      expect(find.textContaining('Waiting for this message.'), findsOneWidget);
      expect(find.text('Learn more'), findsOneWidget);
      expect(find.textContaining('Sent before this phone'), findsNothing);
      expect(find.textContaining('🔒'), findsNothing);
      expect(find.byKey(const ValueKey('unreadable-icon')), findsOneWidget);
    });

    testWidgets('a tap on the bubble and on the link opens the sheet', (
      t,
    ) async {
      var opened = 0;
      await pumpBubble(t, _locked(), onOpen: () => opened++);
      await t.tap(find.textContaining('Waiting for this message.'));
      expect(opened, 1);
      await t.tap(find.text('Learn more'));
      expect(opened, 2);
    });

    testWidgets('Learn more is a link for a screen reader', (t) async {
      final handle = t.ensureSemantics();
      await pumpBubble(t, _locked(), onOpen: () {});
      final data = t.getSemantics(
        find.byKey(const ValueKey('unreadable-learn-more')),
      );
      expect(data.flagsCollection.isLink, isTrue);
      expect(data.label, contains('Learn more'));
      handle.dispose();
    });

    testWidgets('mine sits on the right, theirs on the left', (t) async {
      await pumpBubble(t, _locked(isMine: true));
      final mine = t.getTopRight(find.byType(MessageBubble)).dx;
      expect(mine, 320);
      final bubble = t.getRect(find.byType(DecoratedBox).first);
      expect(bubble.right, lessThanOrEqualTo(320));
    });

    testWidgets('fits 320 px at 1.3 text scale and in RTL', (t) async {
      await pumpBubble(t, _locked(isMine: true));
      expect(t.takeException(), isNull);
      await pumpBubble(t, _locked(), direction: TextDirection.rtl);
      expect(t.takeException(), isNull);
      final box = t.renderObject<RenderBox>(find.byType(MessageBubble));
      expect(box.size.width, lessThanOrEqualTo(320));
    });

    testWidgets('a real failure keeps its own text, not the waiting line', (
      t,
    ) async {
      await pumpBubble(t, _locked(code: 'key_changed'));
      expect(find.textContaining('security key changed'), findsOneWidget);
      expect(find.text('Learn more'), findsNothing);
    });

    testWidgets('a reply quote uses the short line', (t) async {
      await pumpBubble(t, _locked(), original: _locked());
      expect(
        find.text('Waiting for this message. This may take a while.'),
        findsWidgets,
      );
      expect(find.textContaining("Can't be read"), findsNothing);
    });
  });

  group('the words', () {
    test('only a wait is a wait', () {
      expect(UnreadableReason.of(null), UnreadableReason.notForThisDevice);
      expect(
        UnreadableReason.of('not_for_this_device'),
        UnreadableReason.notForThisDevice,
      );
      expect(UnreadableReason.of('no_device'), UnreadableReason.noDevice);
      expect(
        UnreadableReason.of('unknown_sender_device'),
        UnreadableReason.unknownSender,
      );
      expect(UnreadableReason.of('directory_limit'), UnreadableReason.lookup);
      for (final c in [
        'key_changed',
        'bad_signature',
        'decrypt_failed',
        'wrong_conversation',
        'bad_payload',
      ]) {
        expect(UnreadableReason.of(c), isNull, reason: c);
      }
    });

    test('the three waiting codes share the one short line', () {
      for (final c in [
        'not_for_this_device',
        'no_device',
        'unknown_sender_device',
      ]) {
        expect(E2eTexts.unreadableFor(c), E2eTexts.waitingShort);
      }
    });

    test('the recovery step shows only when asked', () {
      final on = E2eTexts.waitingStepsFor(
        UnreadableReason.notForThisDevice,
        hasRecovery: true,
      );
      final off = E2eTexts.waitingStepsFor(
        UnreadableReason.notForThisDevice,
        hasRecovery: false,
      );
      expect(on.length, 3);
      expect(off.length, 2);
      expect(on.last, contains('recovery code'));
      expect(off.join(), isNot(contains('recovery')));
    });
  });

  group('the chat list preview', () {
    Widget host(Conversation c) => MaterialApp(
      home: Scaffold(
        body: ConversationTile(
          conversation: c,
          controller: _FakeChats(),
          onTap: () {},
        ),
      ),
    );

    testWidgets('a waiting last message shows the short line', (t) async {
      await t.pumpWidget(
        host(
          Conversation(
            convId: 'group:billing',
            kind: 'group',
            title: 'Priya',
            lastTs: DateTime.now().millisecondsSinceEpoch,
            lastIsEncrypted: true,
            lastIsWaiting: true,
          ),
        ),
      );
      expect(find.text(E2eTexts.waitingShort), findsOneWidget);
    });

    testWidgets('one still decrypting keeps "Encrypted message"', (t) async {
      await t.pumpWidget(
        host(
          Conversation(
            convId: 'group:billing',
            kind: 'group',
            title: 'Priya',
            lastTs: DateTime.now().millisecondsSinceEpoch,
            lastIsEncrypted: true,
          ),
        ),
      );
      expect(find.text('Encrypted message'), findsOneWidget);
    });

    test('the row reads the waiting state from the stored code', () {
      Conversation of(String? plain, String state) => Conversation.fromRow({
        'conv_id': 'group:billing',
        'kind': 'group',
        'title': 'Priya',
        'last_text': '[encrypted message]',
        'last_ts': 1,
        'lm_e2e': 1,
        'lm_dstate': state,
        'lm_plain': plain,
      });
      expect(of('not_for_this_device', 'cant_decrypt').lastIsWaiting, isTrue);
      expect(of(null, 'cant_decrypt').lastIsWaiting, isTrue);
      expect(of('key_changed', 'cant_decrypt').lastIsWaiting, isFalse);
      expect(of(null, 'pending').lastIsWaiting, isFalse);
    });
  });

  group('the sheet', () {
    Future<void> open(
      WidgetTester t, {
      String? code = 'not_for_this_device',
      bool hasRecovery = false,
      VoidCallback? onOpenDevices,
      double width = 320,
      double scale = 1.3,
      bool disableAnimations = false,
    }) async {
      t.view.physicalSize = Size(width, 700);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: disableAnimations,
            ),
            child: c!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => UnreadableMessageSheet.show(
                  context,
                  code: code,
                  hasRecovery: hasRecovery,
                  onOpenDevices: onOpenDevices,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pump();
      await t.pump(const Duration(seconds: 3));
    }

    testWidgets('title, explanation and two steps without recovery', (t) async {
      await open(t);
      expect(find.text('Waiting for this message'), findsOneWidget);
      expect(find.textContaining('locked to your devices'), findsOneWidget);
      expect(find.text('What you can do'), findsOneWidget);
      expect(find.textContaining('recovery code'), findsNothing);
      expect(find.text('Got it'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('the recovery step shows when recovery is on', (t) async {
      await open(t, hasRecovery: true);
      expect(find.textContaining('recovery code'), findsOneWidget);
    });

    testWidgets('the primary button runs the existing flow, then closes', (
      t,
    ) async {
      var calls = 0;
      await open(t, onOpenDevices: () => calls++);
      await t.ensureVisible(find.text('See my devices'));
      await t.pump();
      await t.tap(find.text('See my devices'));
      await t.pump();
      await t.pump(const Duration(seconds: 3));
      expect(calls, 1);
      expect(find.text('What you can do'), findsNothing);
    });

    testWidgets('no flow, no primary button', (t) async {
      await open(t);
      expect(find.text('See my devices'), findsNothing);
    });

    testWidgets('a reason that has no screen to go to has no button', (
      t,
    ) async {
      await open(t, code: 'no_device', onOpenDevices: () {});
      expect(find.text('See my devices'), findsNothing);
      expect(find.textContaining('Close the app'), findsWidgets);
    });

    testWidgets('Got it closes it', (t) async {
      await open(t);
      await t.ensureVisible(find.text('Got it'));
      await t.pump();
      await t.tap(find.text('Got it'));
      await t.pump();
      await t.pump(const Duration(seconds: 3));
      expect(find.text('What you can do'), findsNothing);
    });

    testWidgets('reduced motion paints a still picture', (t) async {
      await open(t, disableAnimations: true);
      final paint = t.widget<CustomPaint>(
        find.byKey(const ValueKey('e2e-illustration')),
      );
      expect((paint.painter as E2eIllustrationPainter).isStill, isTrue);
      await t.pump(const Duration(seconds: 2));
      expect(t.hasRunningAnimations, isFalse);
    });

    testWidgets('motion on: the picture loops', (t) async {
      await open(t);
      final paint = t.widget<CustomPaint>(
        find.byKey(const ValueKey('e2e-illustration')),
      );
      expect((paint.painter as E2eIllustrationPainter).isStill, isFalse);
      expect(
        t.getSize(find.byKey(const ValueKey('e2e-illustration'))).height,
        170,
      );
    });

    testWidgets('the notice sheet explains the lock', (t) async {
      t.view.physicalSize = const Size(320, 700);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: c!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => E2eNoticeSheet.show(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pump();
      await t.pump(const Duration(seconds: 3));
      expect(
        find.text('Your messages are end-to-end encrypted'),
        findsOneWidget,
      );
      expect(find.textContaining('own key'), findsOneWidget);
      expect(find.text('Got it'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
