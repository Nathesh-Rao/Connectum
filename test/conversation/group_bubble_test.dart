import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/message.dart';
import 'package:connectum/features/conversation/models/chat_item.dart';
import 'package:connectum/features/conversation/widgets/bubble_shape.dart';
import 'package:connectum/features/conversation/widgets/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _day = DateTime(2026, 11, 20, 10).millisecondsSinceEpoch;
const _min = 60 * 1000;

Message _m(
  String id,
  String sender, {
  int atMin = 0,
  bool isMine = false,
  String text = 'hi',
  int? ts,
}) => Message(
  msgId: id,
  convId: 'group:team',
  sender: sender,
  isMine: isMine,
  text: text,
  ts: ts ?? _day + atMin * _min,
  status: MessageStatus.sent,
);

/// What the controller does for every message, from the same ChatRuns rules.
List<ChatItem> _items(List<Message> asc, {bool isDirect = false}) {
  final out = <ChatItem>[];
  for (var i = 0; i < asc.length; i++) {
    final m = asc[i];
    final prev = i > 0 ? asc[i - 1] : null;
    final next = i + 1 < asc.length ? asc[i + 1] : null;
    final starts = ChatRuns.starts(prev, m);
    out.add(
      ChatItem.message(
        m,
        isFirstOfRun: starts,
        isLastOfRun: ChatRuns.ends(m, next),
        showName: !m.isMine && !isDirect && starts,
        isGrouped: !m.isMine && !isDirect,
        senderName: !m.isMine && !isDirect ? 'Name ${m.sender}' : '',
      ),
    );
  }
  return out;
}

void main() {
  group('runs', () {
    test('first, middle and last of one sender', () {
      final i = _items([
        _m('1', 'ann'),
        _m('2', 'ann', atMin: 1),
        _m('3', 'ann', atMin: 2),
      ]);
      expect([for (final x in i) x.isFirstOfRun], [true, false, false]);
      expect([for (final x in i) x.isLastOfRun], [false, false, true]);
      expect([for (final x in i) x.showName], [true, false, false]);
    });

    test('a new sender starts a run', () {
      final i = _items([
        _m('1', 'ann'),
        _m('2', 'bob', atMin: 1),
        _m('3', 'bob', atMin: 2),
      ]);
      expect([for (final x in i) x.showName], [true, true, false]);
      expect(i[0].isLastOfRun, isTrue);
    });

    test('a date change starts a run', () {
      final next = DateTime(2026, 11, 21, 10).millisecondsSinceEpoch;
      final i = _items([_m('1', 'ann'), _m('2', 'ann', ts: next)]);
      expect(i[1].isFirstOfRun, isTrue);
      expect(i[0].isLastOfRun, isTrue);
    });

    test('a pause over five minutes starts a run, five does not', () {
      expect(ChatRuns.gap, const Duration(minutes: 5));
      final i = _items([
        _m('1', 'ann'),
        _m('2', 'ann', atMin: 5),
        _m('3', 'ann', atMin: 11),
      ]);
      expect([for (final x in i) x.isFirstOfRun], [true, false, true]);
    });

    test('mine never shows a name or a gutter, and breaks a run', () {
      final i = _items([_m('1', 'ann'), _m('2', 'me', atMin: 1, isMine: true)]);
      expect(i[1].showName, isFalse);
      expect(i[1].isGrouped, isFalse);
      expect(i[1].isFirstOfRun, isTrue);
    });

    test('a direct chat has no names and no gutter', () {
      final i = _items([
        _m('1', 'ann'),
        _m('2', 'ann', atMin: 1),
      ], isDirect: true);
      expect(i.any((x) => x.showName || x.isGrouped), isFalse);
    });
  });

  group('bubble', () {
    Future<void> pump(
      WidgetTester t,
      List<ChatItem> items, {
      double width = 320,
      double scale = 1.3,
      VoidCallback? onOpen,
      bool isDirect = false,
    }) async {
      t.view.physicalSize = Size(width, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: c!,
          ),
          home: Scaffold(
            body: ListView(
              children: [
                for (final item in items)
                  MessageBubble(
                    item: item,
                    isDirect: isDirect,
                    original: null,
                    onLongPress: () {},
                    onRetry: () {},
                    reactions: const [],
                    onReact: (_) {},
                    attachmentOf: (_) => const SizedBox(),
                    people: const MentionPeople(me: 'me'),
                    onReviewKey: () {},
                    onOpenSender: onOpen,
                  ),
              ],
            ),
          ),
        ),
      );
    }

    testWidgets('name and avatar on the first bubble only, same left edge', (
      t,
    ) async {
      final items = _items([
        _m('1', 'ann'),
        _m('2', 'ann', atMin: 1, text: 'second'),
      ]);
      await pump(t, items);
      expect(find.text('Name ann'), findsOneWidget);
      expect(find.byType(AppAvatar), findsOneWidget);
      final first = t
          .getTopLeft(find.textContaining('hi', findRichText: true))
          .dx;
      final second = t
          .getTopLeft(find.textContaining('second', findRichText: true))
          .dx;
      expect(second, first);
    });

    testWidgets('tapping the avatar or the name opens the sender', (t) async {
      var opened = 0;
      await pump(t, _items([_m('1', 'ann')]), onOpen: () => opened++);
      await t.tap(find.byType(AppAvatar));
      await t.tap(find.text('Name ann'));
      expect(opened, 2);
    });

    testWidgets('a long name against a short message does not overflow', (
      t,
    ) async {
      final long = 'A very very long person name that goes on and on' * 2;
      final m = _m('1', 'ann', text: 'ok');
      await pump(t, [
        ChatItem.message(m, showName: true, isGrouped: true, senderName: long),
      ]);
      expect(t.takeException(), isNull);
      final box = t.getSize(find.text(long));
      expect(box.width, lessThanOrEqualTo(320));
    });

    testWidgets('a direct bubble has no avatar', (t) async {
      await pump(t, _items([_m('1', 'ann')], isDirect: true), isDirect: true);
      expect(find.byType(AppAvatar), findsNothing);
    });

    BubbleShape shapeOf(WidgetTester t, int i) =>
        (t
                        .widgetList<DecoratedBox>(
                          find.byKey(const ValueKey('bubble-shell')),
                        )
                        .elementAt(i)
                        .decoration
                    as ShapeDecoration)
                .shape
            as BubbleShape;

    testWidgets(
      'the first bubble of a run carries the tail on the avatar side',
      (t) async {
        final items = _items([_m('1', 'ann'), _m('2', 'ann', atMin: 1)]);
        await pump(t, items);
        expect(shapeOf(t, 0).hasTail, isTrue);
        expect(shapeOf(t, 0).isTailOnRight, isFalse);
        expect(shapeOf(t, 1).hasTail, isFalse);
      },
    );

    testWidgets('my own bubble has its tail on the right', (t) async {
      final items = _items([_m('1', 'me', isMine: true)]);
      await pump(t, items);
      expect(shapeOf(t, 0).hasTail, isTrue);
      expect(shapeOf(t, 0).isTailOnRight, isTrue);
      expect(find.byType(AppAvatar), findsNothing);
    });
  });
}
