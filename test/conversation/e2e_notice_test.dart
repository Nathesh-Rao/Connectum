import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/e2e/e2e_texts.dart';
import 'package:connectum/data/models/message.dart';
import 'package:connectum/features/conversation/models/chat_item.dart';
import 'package:connectum/features/conversation/widgets/e2e_notice.dart';
import 'package:connectum/features/conversation/widgets/e2e_sheets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('when the notice shows', () {
    bool shown({
      bool isEncrypted = true,
      bool isEmpty = false,
      bool? hasMore = false,
      bool isLoadingOlder = false,
      bool hasOlderError = false,
    }) => E2eNoticeRule.isShown(
      isEncrypted: isEncrypted,
      isEmpty: isEmpty,
      hasMore: hasMore,
      isLoadingOlder: isLoadingOlder,
      hasOlderError: hasOlderError,
    );

    test('in an encrypted chat once the beginning is reached', () {
      expect(shown(), isTrue);
    });

    test('not in a chat that is not encrypted', () {
      expect(shown(isEncrypted: false), isFalse);
      expect(shown(isEncrypted: false, isEmpty: true), isFalse);
    });

    test('not while older pages are still to come or loading', () {
      expect(shown(hasMore: true), isFalse);
      expect(shown(hasMore: null), isFalse);
      expect(shown(isLoadingOlder: true), isFalse);
      expect(shown(hasOlderError: true), isFalse);
    });

    test('in a new empty chat', () {
      expect(shown(isEmpty: true, hasMore: null), isTrue);
      expect(shown(isEmpty: true, hasMore: false), isTrue);
      expect(shown(isEmpty: true, hasMore: true), isFalse);
    });
  });

  group('it is not a message', () {
    test('the row carries no message and has its own key', () {
      const row = ChatItem.status(ChatItemKind.e2eNotice);
      expect(row.message, isNull);
      expect(row.key, 'e2eNotice');
      expect(row.isGrouped, isFalse);
    });

    test('everything that counts messages skips it', () {
      final rows = <ChatItem>[
        ChatItem.message(
          Message(
            msgId: '1',
            convId: 'dm:ann',
            sender: 'ann',
            isMine: false,
            text: 'hi',
            ts: 1,
            status: MessageStatus.sent,
          ),
        ),
        const ChatItem.status(ChatItemKind.start),
        const ChatItem.status(ChatItemKind.e2eNotice),
      ];
      expect(rows.where((i) => i.message != null), hasLength(1));
      expect(rows.where((i) => i.kind == ChatItemKind.message), hasLength(1));
    });
  });

  group('the card', () {
    Future<void> pump(
      WidgetTester t, {
      double width = 320,
      double scale = 1.3,
      TextDirection direction = TextDirection.ltr,
      VoidCallback? onTap,
    }) async {
      t.view.physicalSize = Size(width, 700);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: Directionality(textDirection: direction, child: c!),
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  E2eNotice(onTap: onTap ?? () => E2eNoticeSheet.show(context)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('a pale warm container in the fixed pair with a lock', (
      t,
    ) async {
      await pump(t, scale: 1);
      expect(find.textContaining('end-to-end encrypted'), findsOneWidget);
      final card = t.widget<Material>(find.byKey(const ValueKey('e2e-notice')));
      expect(card.color, AppTones.notice.container);
      expect(
        t.widget<Icon>(find.byIcon(Icons.lock_outline)).color,
        AppTones.notice.onContainer,
      );
      expect(find.text(E2eTexts.learnMore, findRichText: true), findsNothing);
      expect(
        find.textContaining(E2eTexts.learnMore, findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('spans the width of the thread', (t) async {
      await pump(t, scale: 1, width: 400);
      final card = t.getRect(find.byKey(const ValueKey('e2e-notice')));
      // The list pads 20 on each side in this test: the card fills it.
      expect(card.left, 20);
      expect(card.right, 380);
    });

    testWidgets('fits 320 dp at 1.3 text scale with no overflow', (t) async {
      await pump(t);
      expect(t.takeException(), isNull);
      final card = t.getRect(find.byKey(const ValueKey('e2e-notice')));
      expect(card.width, 280);
    });

    testWidgets('works in RTL', (t) async {
      await pump(t, direction: TextDirection.rtl);
      expect(t.takeException(), isNull);
      expect(
        find.textContaining('end-to-end', findRichText: true),
        findsOneWidget,
      );
      final card = t.getRect(find.byKey(const ValueKey('e2e-notice')));
      final lock = t.getRect(find.byKey(const ValueKey('e2e-notice-lock')));
      expect(lock.center.dx, greaterThan(card.center.dx));
    });

    testWidgets('has button semantics and a tap target of 44', (t) async {
      final handle = t.ensureSemantics();
      await pump(t);
      expect(
        t.getSize(find.byKey(const ValueKey('e2e-notice'))).height,
        greaterThanOrEqualTo(AppSpacing.minTapTarget),
      );
      expect(find.bySemanticsLabel(E2eTexts.noticeSemantics), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a tap opens the learn-more sheet', (t) async {
      await pump(t);
      await t.tap(find.byKey(const ValueKey('e2e-notice')));
      await t.pump();
      await t.pump(const Duration(seconds: 3));
      expect(find.text(E2eTexts.noticeTitle), findsOneWidget);
      expect(find.text('Got it'), findsOneWidget);
    });
  });
}
