import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/conversation/models/chat_item.dart';
import 'package:connectum/features/conversation/widgets/bubble_shape.dart';
import 'package:connectum/features/conversation/widgets/chat_thread_list.dart';
import 'package:connectum/features/conversation/widgets/e2e_notice.dart';
import 'package:connectum/features/conversation/widgets/message_bubble.dart';
import 'package:connectum/features/conversation/widgets/scroll_to_latest_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _t0 = DateTime(2026, 11, 20, 10).millisecondsSinceEpoch;

Message _m(
  String id, {
  String text = 'hello',
  bool isMine = false,
  String sender = 'ann',
  String? replyTo,
}) => Message(
  msgId: id,
  convId: 'group:team',
  sender: isMine ? 'me' : sender,
  isMine: isMine,
  text: text,
  ts: _t0,
  status: MessageStatus.sent,
  replyTo: replyTo,
);

ChatItem _item(Message m, {bool isDirect = false, String? name}) =>
    ChatItem.message(
      m,
      isFirstOfRun: true,
      isLastOfRun: true,
      showName: !m.isMine && !isDirect,
      isGrouped: !m.isMine && !isDirect,
      senderName: !m.isMine && !isDirect ? (name ?? 'Name ${m.sender}') : '',
    );

Widget _bubble(ChatItem item, {Message? original, bool isDirect = false}) =>
    MessageBubble(
      item: item,
      isDirect: isDirect,
      original: original,
      onLongPress: () {},
      onRetry: () {},
      reactions: const [],
      onReact: (_) {},
      attachmentOf: (tag) => const SizedBox(width: 120, height: 80),
      people: const MentionPeople(me: 'me'),
      onReviewKey: () {},
    );

Future<void> _pump(
  WidgetTester t,
  List<Widget> rows, {
  double width = 320,
  double scale = 1.3,
  ChatPalette? palette,
  TextDirection direction = TextDirection.ltr,
}) async {
  t.view.physicalSize = Size(width, 1400);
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
        body: ChatPaletteScope(
          palette: palette ?? ChatPalette.forName('Team'),
          child: ListView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.chatSidePad,
            ),
            children: rows,
          ),
        ),
      ),
    ),
  );
}

Finder get _shells => find.byKey(const ValueKey('bubble-shell'));

Color _fill(WidgetTester t, int i) =>
    (t.widgetList<DecoratedBox>(_shells).elementAt(i).decoration
            as ShapeDecoration)
        .color!;

BubbleShape _shape(WidgetTester t, int i) =>
    (t.widgetList<DecoratedBox>(_shells).elementAt(i).decoration
                as ShapeDecoration)
            .shape
        as BubbleShape;

void main() {
  group('group bubbles take the colour of their sender', () {
    testWidgets('two senders differ, the same sender repeats, mine keeps the '
        'chat accent', (t) async {
      final chat = ChatPalette.forName('Team');
      const a = 'Priya Nair';
      const b = 'Li Wei';
      expect(ChatPalette.forSender(a), isNot(ChatPalette.forSender(b)));
      await _pump(t, [
        _bubble(_item(_m('1', sender: 'pn'), name: a)),
        _bubble(_item(_m('2', sender: 'lw'), name: b)),
        _bubble(_item(_m('3', sender: 'pn'), name: a)),
        _bubble(_item(_m('4', isMine: true))),
      ], palette: chat);
      expect(t.takeException(), isNull);
      expect(_fill(t, 0), ChatPalette.forSender(a).incoming);
      expect(_fill(t, 1), ChatPalette.forSender(b).incoming);
      expect(_fill(t, 0), isNot(_fill(t, 1)));
      expect(_fill(t, 2), _fill(t, 0));
      expect(_fill(t, 3), chat.outgoing);
    });

    testWidgets('the name text is the sender strong colour; its hairline is '
        'that hue', (t) async {
      const a = 'Priya Nair';
      final p = ChatPalette.forSender(a);
      await _pump(t, [_bubble(_item(_m('1'), name: a))]);
      final name = t.widget<Text>(find.text(a));
      expect(name.style!.color, p.strong);
      expect(_shape(t, 0).borderColor, p.edgeFor(isMine: false));
    });

    testWidgets('a direct chat keeps the chat colour', (t) async {
      final chat = ChatPalette.forName('Team');
      await _pump(t, [
        _bubble(_item(_m('1'), isDirect: true), isDirect: true),
      ], palette: chat);
      expect(_fill(t, 0), chat.incoming);
    });

    testWidgets('the reply quote, link and meta follow the sender hue', (
      t,
    ) async {
      const a = 'Priya Nair';
      final p = ChatPalette.forSender(a);
      await _pump(t, [
        _bubble(
          _item(_m('2', replyTo: '1'), name: a),
          original: _m('1', text: 'quoted'),
        ),
      ]);
      final quote = t
          .widgetList<Container>(find.byType(Container))
          .where((c) => c.decoration is BoxDecoration)
          .map((c) => (c.decoration! as BoxDecoration).color)
          .whereType<Color>();
      expect(quote, contains(p.soft));
    });

    test('every derived hue reads at 4.5:1', () {
      for (var i = 0; i < 400; i++) {
        final p = ChatPalette.forSender('Person $i ${'abcxyz'[i % 6]}');
        for (final pair in p.pairs) {
          expect(
            ChatPalette.contrast(pair.foreground, pair.background),
            greaterThanOrEqualTo(4.5),
            reason: '${p.hue.name}: ${pair.name}',
          );
        }
      }
      for (final p in ChatPalette.all) {
        expect(
          ChatPalette.contrast(AppColors.white, p.strong),
          greaterThan(4.5),
        );
      }
    });
  });

  group('reply quote fills the bubble', () {
    Finder quoteBox() => find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.clipBehavior == Clip.antiAlias &&
          w.decoration is BoxDecoration &&
          (w.decoration! as BoxDecoration).borderRadius ==
              BorderRadius.circular(AppRadius.xs),
    );

    Future<void> check(
      WidgetTester t,
      Message m, {
      Message? original,
      bool isDirect = true,
      double width = 360,
      double scale = 1,
    }) async {
      await _pump(
        t,
        [
          _bubble(
            _item(m, isDirect: isDirect),
            original: original,
            isDirect: isDirect,
          ),
        ],
        width: width,
        scale: scale,
      );
      expect(t.takeException(), isNull);
      final shell = t.getRect(_shells.first);
      final q = t.getRect(quoteBox().first);
      // The quote spans the bubble's inner width, less the side padding and
      // the tail's room.
      const pad = AppSpacing.chatBubblePadX;
      final inner = shell.width - 2 * pad - AppSpacing.bubbleTailWidth;
      expect(q.width, closeTo(inner, 0.6), reason: '${m.isMine}');
      expect(shell.width, lessThanOrEqualTo(width * 0.78 + 0.5));
    }

    for (final isMine in [false, true]) {
      final side = isMine ? 'sent' : 'received';
      testWidgets('short reply to a short quote, $side', (t) async {
        await check(
          t,
          _m('2', text: 'Hi', isMine: isMine, replyTo: '1'),
          original: _m('1', text: 'Hello'),
        );
      });
      testWidgets('long reply to a short quote, $side', (t) async {
        await check(
          t,
          _m('2', text: 'word ' * 60, isMine: isMine, replyTo: '1'),
          original: _m('1', text: 'Hello'),
        );
      });
      testWidgets('short reply to a long quote (2 lines), $side', (t) async {
        await check(
          t,
          _m('2', text: 'ok', isMine: isMine, replyTo: '1'),
          original: _m('1', text: 'long quoted text ' * 30),
        );
      });
      testWidgets('reply to a file, $side', (t) async {
        await check(
          t,
          _m('2', text: 'seen', isMine: isMine, replyTo: '1'),
          original: _m(
            '1',
            text:
                '[ATTACHMENT:{"kind":"file","name":"report.pdf","size":"1 KB","url":"/u/r.pdf","type":"x"}]',
          ),
        );
      });
      testWidgets('reply in a group, $side, 320 dp at 1.3x', (t) async {
        await check(
          t,
          _m('2', text: 'Hi', isMine: isMine, replyTo: '1'),
          original: _m('1', text: 'Hello'),
          isDirect: false,
          width: 320,
          scale: 1.3,
        );
      });
    }

    testWidgets('a long sender name does not overflow at 320 dp', (t) async {
      await _pump(t, [
        _bubble(
          _item(
            _m('2', text: 'Hi', replyTo: '1'),
            name: 'A very long sender name that goes on and on',
          ),
          original: _m('1', text: 'Hello'),
        ),
      ]);
      expect(t.takeException(), isNull);
    });
  });

  group('the scroll button is centred', () {
    testWidgets('horizontally in the message area', (t) async {
      t.view.physicalSize = const Size(360, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: AppSpacing.xs,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    heightFactor: 1,
                    child: ScrollToLatestButton(
                      isVisible: true,
                      count: 3,
                      onPressed: () {},
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      final r = t.getRect(find.byType(ScrollToLatestButton));
      expect(r.center.dx, closeTo(180, 0.5));
      expect(find.text('3'), findsOneWidget);
    });
  });

  group('the notice sits at the top of a short chat', () {
    final noticeKey = find.byKey(const ValueKey('e2e-notice'));
    late ScrollController scroll;

    Widget list(int count, {double keyboard = 0, bool hasNotice = true}) =>
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.only(bottom: keyboard),
              child: ChatThreadList(
                scrollKey: null,
                controller: scroll,
                itemCount: count,
                notice: hasNotice ? E2eNotice(onTap: () {}) : null,
                itemBuilder: (context, i) => SizedBox(
                  key: ValueKey('row-$i'),
                  height: 60,
                  child: Text('row $i'),
                ),
              ),
            ),
          ),
        );

    setUp(() => scroll = ScrollController());
    tearDown(() => scroll.dispose());

    Future<void> size(WidgetTester t, {double h = 700}) async {
      t.view.physicalSize = Size(360, h);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
    }

    testWidgets('short: notice at the very top, rows at the bottom', (t) async {
      await size(t);
      await t.pumpWidget(list(3));
      final top = t.getRect(noticeKey).top;
      expect(top, lessThan(AppSpacing.sm + AppSpacing.md + 1));
      expect(
        t.getRect(find.byKey(const ValueKey('row-0'))).bottom,
        closeTo(700 - AppSpacing.sm, 0.5),
      );
      expect(scroll.position.maxScrollExtent, 0);
    });

    testWidgets('long: the notice is the first item and scrolls away', (
      t,
    ) async {
      await size(t);
      await t.pumpWidget(list(30));
      expect(noticeKey, findsNothing);
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await t.pump();
      expect(noticeKey, findsOneWidget);
      final y = t.getRect(noticeKey).top;
      expect(y, lessThan(AppSpacing.sm + AppSpacing.md + 1));
      scroll.jumpTo(scroll.position.maxScrollExtent - 300);
      await t.pump();
      expect(noticeKey, findsNothing);
    });

    testWidgets('switches with content height: keyboard and new rows', (
      t,
    ) async {
      await size(t);
      await t.pumpWidget(list(5));
      expect(scroll.position.maxScrollExtent, 0);
      final shortTop = t.getRect(noticeKey).top;
      // The keyboard opens: the viewport shrinks and the thread no longer
      // fits; the notice is then the first item of the list.
      await t.pumpWidget(list(5, keyboard: 420));
      expect(scroll.position.maxScrollExtent, greaterThan(0));
      expect(t.takeException(), isNull);
      // The keyboard closes: back at the top of the area.
      await t.pumpWidget(list(5));
      expect(t.getRect(noticeKey).top, shortTop);
      expect(scroll.position.maxScrollExtent, 0);
      // New messages arrive until it is longer than the viewport.
      await t.pumpWidget(list(12));
      expect(scroll.position.maxScrollExtent, greaterThan(0));
      expect(t.takeException(), isNull);
    });

    testWidgets('no notice slot without a notice (not encrypted)', (t) async {
      await size(t);
      await t.pumpWidget(list(3, hasNotice: false));
      expect(noticeKey, findsNothing);
      expect(find.byKey(const ValueKey('chat-notice-slot')), findsNothing);
    });
  });

  group('submission cards follow the bubble colours', () {
    final card = FormCardData(
      id: '215',
      caption: 'Help ticket',
      structure: 'help_ticket',
      scope: 'user',
      by: 'bruno',
      ts: _t0,
      entries: const [
        FormEntry(name: 'title', caption: 'Title', text: 'Printer'),
        FormEntry(name: 'b', caption: 'Floor', text: '3'),
      ],
    );

    Future<void> pumpCard(
      WidgetTester t, {
      required bool isMine,
      required ChatPalette side,
      double width = 360,
      double scale = 1,
      VoidCallback? onEdit,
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
            body: Builder(
              builder: (context) => Padding(
                padding: const EdgeInsets.all(12),
                child: AppFormCard(
                  data: card,
                  isSent: isMine,
                  onTap: () {},
                  onEdit: onEdit,
                  palette: side,
                  bubbleShape: RecordBubbleFrame.shapeOf(
                    side,
                    isMine: isMine,
                    hasTail: true,
                    isRtl: false,
                  ),
                  bubbleGutter: RecordBubbleFrame.gutterOf(isMine: isMine),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Color? stripColor(WidgetTester t) => t
        .widgetList<Container>(find.byType(Container))
        .where((c) => c.color != null && c.constraints?.maxHeight == 38)
        .map((c) => c.color)
        .firstOrNull;

    for (final isMine in [true, false]) {
      final label = isMine ? 'mine' : 'theirs (group sender)';
      testWidgets('$label: header, border, tail, divider; the form tile', (
        t,
      ) async {
        final chat = ChatPalette.forName('Team');
        final side = isMine ? chat : ChatPalette.forSender('Bruno Ray');
        await pumpCard(t, isMine: isMine, side: side, onEdit: () {});
        expect(t.takeException(), isNull);
        final strong = side.strongFor(isMine: isMine);
        expect(stripColor(t), strong);
        final shape = t
            .widgetList<DecoratedBox>(find.byType(DecoratedBox))
            .map((d) => d.decoration)
            .whereType<ShapeDecoration>()
            .map((d) => d.shape)
            .whereType<BubbleShape>()
            .first;
        expect(shape.borderColor, side.recordBorderFor(isMine: isMine));
        expect(shape.borderWidth, kBubbleRecordBorderWidth);
        expect(shape.hasTail, isTrue);
        // The tile is the form's own, the same on either side.
        final form = FormIcons.of(id: 'help_ticket', caption: 'Help ticket');
        final icon = t.widget<Icon>(find.byIcon(form.icon));
        expect(icon.color, form.tone.strong);
        final tile = t
            .widgetList<Container>(find.byType(Container))
            .map((c) => c.decoration)
            .whereType<BoxDecoration>()
            .map((d) => d.color)
            .whereType<Color>();
        expect(tile, contains(form.tone.tint));
        final borders = t
            .widgetList<Container>(find.byType(Container))
            .map((c) => c.decoration)
            .whereType<BoxDecoration>()
            .map((d) => d.border)
            .whereType<Border>();
        expect(
          borders.any((b) => b.top.color == side.lineTint),
          isTrue,
          reason: 'fields divider',
        );
        // The edit button: translucent on-colour circle.
        final edit = t.widget<Icon>(find.byIcon(Icons.edit_outlined));
        expect(edit.color, side.onOutgoing);
        expect(ChatPalette.contrast(side.onOutgoing, strong), greaterThan(4.5));
      });
    }

    testWidgets('the header colour differs between two senders', (t) async {
      await pumpCard(
        t,
        isMine: false,
        side: ChatPalette.forSender('Priya Nair'),
      );
      final a = stripColor(t);
      await pumpCard(t, isMine: false, side: ChatPalette.forSender('Li Wei'));
      expect(stripColor(t), isNot(a));
    });

    testWidgets('a direct chat card is in the chat colour', (t) async {
      final chat = ChatPalette.forName('Dana');
      await pumpCard(t, isMine: false, side: chat);
      expect(stripColor(t), chat.strong);
    });

    testWidgets('320 dp at 1.3x: no overflow, both sides', (t) async {
      final side = ChatPalette.forSender('Bruno Ray');
      for (final isMine in [true, false]) {
        await pumpCard(
          t,
          isMine: isMine,
          side: side,
          width: 320,
          scale: 1.3,
          onEdit: () {},
        );
        expect(t.takeException(), isNull);
      }
    });
  });
}
