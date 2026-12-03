import 'dart:convert';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/message.dart';
import 'package:connectum/features/conversation/models/chat_item.dart';
import 'package:connectum/features/conversation/widgets/bubble_shape.dart';
import 'package:connectum/features/conversation/widgets/bubble_shell.dart';
import 'package:connectum/features/conversation/widgets/chat_approval_card.dart';
import 'package:connectum/features/conversation/widgets/chat_rows.dart';
import 'package:connectum/features/conversation/widgets/document_card.dart';
import 'package:connectum/features/conversation/widgets/message_bubble.dart';
import 'package:connectum/features/conversation/widgets/message_status_mark.dart';
import 'package:connectum/features/conversation/models/document_info.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _t0 = DateTime(2026, 11, 20, 10).millisecondsSinceEpoch;
const _min = 60 * 1000;

Message _m(
  String id, {
  String text = 'hello',
  bool isMine = false,
  int atMin = 0,
  int? ts,
  String sender = 'ann',
  bool isEncrypted = false,
  MessageStatus status = MessageStatus.sent,
  String? replyTo,
  String? unreadable,
  String? decryptState,
}) => Message(
  msgId: id,
  convId: 'dm:ann',
  sender: isMine ? 'me' : sender,
  isMine: isMine,
  text: text,
  ts: ts ?? _t0 + atMin * _min,
  status: status,
  isEncrypted: isEncrypted,
  replyTo: replyTo,
  unreadableCode: unreadable,
  decryptState: decryptState ?? (isEncrypted ? 'ok' : null),
);

String _tag(String name, {String kind = 'file'}) =>
    '[ATTACHMENT:${jsonEncode({'kind': kind, 'name': name, 'size': '1 KB', 'url': '/uploads/$name', 'type': 'x'})}]';

List<ChatItem> _items(List<Message> asc) {
  final out = <ChatItem>[];
  for (var i = 0; i < asc.length; i++) {
    final m = asc[i];
    final prev = i > 0 ? asc[i - 1] : null;
    final next = i + 1 < asc.length ? asc[i + 1] : null;
    out.add(
      ChatItem.message(
        m,
        isFirstOfRun: ChatRuns.starts(prev, m),
        isLastOfRun: ChatRuns.ends(m, next),
      ),
    );
  }
  return out;
}

Widget _bubble(
  ChatItem item, {
  Message? original,
  Widget Function(AttachmentTag)? attachmentOf,
}) => MessageBubble(
  item: item,
  isDirect: true,
  original: original,
  onLongPress: () {},
  onRetry: () {},
  reactions: const [],
  onReact: (_) {},
  attachmentOf:
      attachmentOf ??
      (tag) => tag.isImage
          ? const AspectRatio(
              aspectRatio: 4 / 3,
              child: ColoredBox(color: Color(0xFF999999)),
            )
          : DocumentCard(
              tag: tag,
              state: DocumentButtonState.idle,
              isMine: item.message!.isMine,
              onDownload: () {},
              onOpen: () {},
              onCancel: () {},
              onShare: () {},
            ),
  people: const MentionPeople(me: 'me'),
  onReviewKey: () {},
);

Future<void> _pump(
  WidgetTester t,
  List<Widget> rows, {
  double width = 320,
  double scale = 1.3,
  TextDirection direction = TextDirection.ltr,
  ChatPalette? palette,
}) async {
  t.view.physicalSize = Size(width, 1600);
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
          palette: palette ?? ChatPalette.forName('Priya'),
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

final _waitingText = find.byWidgetPredicate(
  (w) => w is RichText && w.text.toPlainText().contains('Waiting for this'),
);

Finder get _shells => find.byKey(const ValueKey('bubble-shell'));

BubbleShape _shape(WidgetTester t, int i) =>
    (t.widgetList<DecoratedBox>(_shells).elementAt(i).decoration
                as ShapeDecoration)
            .shape
        as BubbleShape;

void main() {
  group('one shell for every kind', () {
    final kinds = <String, Message>{
      'text': _m('1', text: 'a plain message'),
      'mine': _m('2', text: 'my message', isMine: true),
      'edited': Message(
        msgId: '3',
        convId: 'dm:ann',
        sender: 'ann',
        isMine: false,
        text: 'edited words',
        ts: _t0,
        status: MessageStatus.sent,
        editedTs: _t0 + 1,
      ),
      'image': _m('4', text: _tag('a.png', kind: 'image')),
      'image with caption': _m(
        '5',
        text: 'look ${_tag('a.png', kind: 'image')}',
      ),
      'file': _m('6', text: _tag('report.pdf')),
      'file mine': _m('7', text: _tag('report.pdf'), isMine: true),
      'waiting': _m(
        '8',
        text: 'e2e1:{}',
        isEncrypted: true,
        decryptState: 'cant_decrypt',
        unreadable: 'not_for_this_device',
      ),
      'cannot be read': _m(
        '9',
        text: 'e2e1:{}',
        isEncrypted: true,
        decryptState: 'cant_decrypt',
        unreadable: 'bad_signature',
      ),
      'forwarded': _m('10', text: '↪ Forwarded by ann\nhello'),
      'reply': _m('11', text: 'answer', replyTo: '1'),
    };
    for (final e in kinds.entries) {
      testWidgets('${e.key}: radius, max width, no overflow at 320 / 1.3', (
        t,
      ) async {
        await _pump(t, [
          _bubble(
            ChatItem.message(e.value),
            original: e.key == 'reply' ? kinds['text'] : null,
          ),
        ]);
        expect(t.takeException(), isNull);
        expect(_shells, findsOneWidget);
        final shape = _shape(t, 0);
        expect(shape.radius, AppRadius.chatBubble);
        final box = t.getRect(_shells);
        expect(
          box.width,
          lessThanOrEqualTo(
            ChatBubbleShell.maxWidthOf(320 - 2 * AppSpacing.chatSidePad) + 0.5,
          ),
        );
        // The gutter of the tail is reserved on every bubble.
        final inset = e.value.isMine ? 320 - 12 - box.right : box.left - 12;
        expect(inset, 0);
      });
    }

    testWidgets('the unsupported card is the same shell', (t) async {
      await _pump(t, [
        const UnsupportedMessageCard(time: '9:30 AM', isMine: false),
        const UnsupportedMessageCard(time: '9:31 AM', isMine: true),
      ]);
      expect(t.takeException(), isNull);
      expect(_shells, findsNWidgets(2));
      expect(_shape(t, 0).radius, AppRadius.chatBubble);
      expect(_shape(t, 1).isTailOnRight, isTrue);
    });
  });

  group('the tail', () {
    test(
      'only the first of a run has it; a single message is a run of one',
      () {
        final items = _items([_m('1'), _m('2', atMin: 1), _m('3', atMin: 2)]);
        final tails = [for (final i in items) BubbleTail.hasTail(i)];
        expect(
          tails,
          BubbleTail.isOnFirstOfRun
              ? [true, false, false]
              : [false, false, true],
        );
        expect(BubbleTail.hasTail(_items([_m('9')]).single), isTrue);
      },
    );

    test('a new run after a sender change, a date separator or a pause', () {
      final next = DateTime(2026, 11, 21, 10).millisecondsSinceEpoch;
      final items = _items([
        _m('1'),
        _m('2', sender: 'bob', atMin: 1),
        _m('3', sender: 'bob', atMin: 2),
        _m('4', sender: 'bob', atMin: 9),
        _m('5', sender: 'bob', ts: next),
        _m('6', isMine: true, ts: next + _min),
      ]);
      expect(
        [for (final i in items) i.isFirstOfRun],
        [true, true, false, true, true, true],
      );
      expect(
        [for (final i in items) BubbleTail.hasTail(i)],
        [
          for (final i in items)
            BubbleTail.isOnFirstOfRun ? i.isFirstOfRun : i.isLastOfRun,
        ],
      );
    });

    testWidgets('one tail in a run, every bubble on the same edge', (t) async {
      final items = _items([_m('1'), _m('2', atMin: 1), _m('3', atMin: 2)]);
      await _pump(t, [for (final i in items) _bubble(i)]);
      final tails = [for (var i = 0; i < 3; i++) _shape(t, i).hasTail];
      expect(tails.where((x) => x), hasLength(1));
      expect(tails[BubbleTail.isOnFirstOfRun ? 0 : 2], isTrue);
      final lefts = [for (var i = 0; i < 3; i++) t.getRect(_shells.at(i)).left];
      expect(lefts.toSet(), hasLength(1));
      // 2 dp inside a run, 8 dp between runs.
      final gap =
          t.getRect(_shells.at(1)).top - t.getRect(_shells.at(0)).bottom;
      expect(gap, AppSpacing.bubbleRunGap);
    });

    testWidgets('mine has it on the right, theirs on the left; RTL mirrors', (
      t,
    ) async {
      final rows = [
        _bubble(ChatItem.message(_m('1'))),
        _bubble(ChatItem.message(_m('2', isMine: true))),
      ];
      await _pump(t, rows);
      expect(_shape(t, 0).isTailOnRight, isFalse);
      expect(_shape(t, 1).isTailOnRight, isTrue);
      await _pump(t, rows, direction: TextDirection.rtl);
      expect(_shape(t, 0).isTailOnRight, isTrue);
      expect(_shape(t, 1).isTailOnRight, isFalse);
      expect(t.getRect(_shells.at(1)).left, AppSpacing.chatSidePad);
    });

    test('one path: the tail reaches into the gutter, no tail does not', () {
      const size = Size(120, 40);
      final withTail = const BubbleShape(
        hasTail: true,
        isTailOnRight: false,
      ).getOuterPath(Offset.zero & size).getBounds();
      final without = const BubbleShape(
        hasTail: false,
        isTailOnRight: false,
      ).getOuterPath(Offset.zero & size).getBounds();
      expect(withTail.left, 0);
      expect(withTail.right, 120);
      expect(without.left, AppSpacing.bubbleTailWidth);
      final mirrored = const BubbleShape(
        hasTail: true,
        isTailOnRight: true,
      ).getOuterPath(Offset.zero & size).getBounds();
      expect(mirrored.right, 120);
      expect(mirrored.left, 0);
      expect(withTail.top, 0);
      const shape = BubbleShape(hasTail: true, isTailOnRight: false);
      expect(
        identical(
          shape.getOuterPath(Offset.zero & size),
          shape.getOuterPath(Offset.zero & size),
        ),
        isTrue,
        reason: 'paths are cached per size',
      );
    });
  });

  group('inside the bubble', () {
    testWidgets('no lock icon in any bubble', (t) async {
      await _pump(t, [
        _bubble(ChatItem.message(_m('1', isEncrypted: true))),
        _bubble(ChatItem.message(_m('2', isEncrypted: true, isMine: true))),
        _bubble(
          ChatItem.message(
            _m('3', isEncrypted: true, text: _tag('a.png', kind: 'image')),
          ),
        ),
        _bubble(
          ChatItem.message(
            _m('4', isEncrypted: true, isMine: true, text: _tag('a.pdf')),
          ),
        ),
      ]);
      expect(find.byIcon(Icons.lock), findsNothing);
      expect(find.byIcon(Icons.lock_outline), findsNothing);
    });

    testWidgets('a short text keeps its time on the same line', (t) async {
      await _pump(t, [
        _bubble(ChatItem.message(_m('1', text: 'ok'))),
      ], scale: 1);
      final h = t.getSize(_shells).height;
      expect(h, lessThan(2 * 16 * 1.4 + 2 * AppSpacing.chatBubblePadY));
    });

    testWidgets('a picture with no caption has the time as a chip over it', (
      t,
    ) async {
      await _pump(t, [
        _bubble(ChatItem.message(_m('1', text: _tag('a.png', kind: 'image')))),
      ]);
      final chip = find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color ==
                ChatPalette.forName('Priya').mediaChipFill,
      );
      expect(chip, findsOneWidget);
      final pic = t.getRect(find.byType(AspectRatio));
      expect(pic.contains(t.getCenter(chip)), isTrue);
    });

    testWidgets('long names and long words do not overflow', (t) async {
      final long = 'w' * 400;
      await _pump(t, [
        _bubble(ChatItem.message(_m('1', text: long, isMine: true))),
        _bubble(
          ChatItem.message(
            _m('2', text: _tag('${'very-long-file-name-' * 6}.pdf')),
          ),
        ),
        _bubble(
          ChatItem.message(
            _m(
              '3',
              text: 'caption ${_tag('a.png', kind: 'image')}',
              isMine: true,
            ),
          ),
        ),
      ]);
      expect(t.takeException(), isNull);
    });

    testWidgets(
      'my file card is a translucent lighter surface, theirs a deeper tint',
      (t) async {
        await _pump(t, [
          _bubble(ChatItem.message(_m('1', text: _tag('a.pdf'), isMine: true))),
          _bubble(ChatItem.message(_m('2', text: _tag('a.pdf')))),
        ]);
        Color? card(int i) {
          final c = t
              .widgetList<Container>(
                find.descendant(
                  of: find.byType(DocumentCard),
                  matching: find.byType(Container),
                ),
              )
              .where((c) => c.decoration is BoxDecoration)
              .toList();
          return (c[i].decoration as BoxDecoration).color;
        }

        final p = ChatPalette.forName('Priya');
        expect(
          t
              .widgetList<Container>(find.byType(Container))
              .any(
                (c) =>
                    c.decoration is BoxDecoration &&
                    (c.decoration as BoxDecoration).color == p.onOutgoingSoft,
              ),
          isTrue,
        );
        expect(
          t
              .widgetList<Container>(find.byType(Container))
              .any(
                (c) =>
                    c.decoration is BoxDecoration &&
                    (c.decoration as BoxDecoration).color == p.softStrong,
              ),
          isTrue,
        );
        expect(card, isNotNull);
      },
    );
  });

  group('the waiting placeholder', () {
    final waiting = _m(
      '1',
      text: 'e2e1:{}',
      isEncrypted: true,
      decryptState: 'cant_decrypt',
      unreadable: 'not_for_this_device',
    );

    testWidgets('is slim, translucent, with the icon centred on the text', (
      t,
    ) async {
      await _pump(t, [_bubble(ChatItem.message(waiting))], scale: 1);
      final p = ChatPalette.forName('Priya');
      final deco =
          t.widgetList<DecoratedBox>(_shells).single.decoration
              as ShapeDecoration;
      expect(deco.color, p.waitingFill);
      expect(p.waitingFill.a, inInclusiveRange(0.12, 0.18));
      final icon = t.getRect(find.byKey(const ValueKey('unreadable-icon')));
      expect(icon.width, 14);
      final text = t.getRect(_waitingText);
      expect(icon.center.dy, closeTo(text.center.dy, 1));
      final style = (t.widget<RichText>(_waitingText).text as TextSpan)
          .children!
          .whereType<TextSpan>()
          .first
          .style!;
      expect(style.fontSize, 13);
      expect(style.fontStyle, FontStyle.italic);
    });

    testWidgets('wraps to its content, centred at 320 / 1.3 with a long line', (
      t,
    ) async {
      await _pump(t, [_bubble(ChatItem.message(waiting))]);
      expect(t.takeException(), isNull);
      final icon = t.getRect(find.byKey(const ValueKey('unreadable-icon')));
      final text = t.getRect(_waitingText);
      expect(icon.center.dy, closeTo(text.center.dy, 1));
    });

    testWidgets('a tap opens the sheet and the link is in the accent', (
      t,
    ) async {
      var opened = 0;
      await _pump(t, [
        MessageBubble(
          item: ChatItem.message(waiting),
          isDirect: true,
          original: null,
          onLongPress: () {},
          onRetry: () {},
          reactions: const [],
          onReact: (_) {},
          attachmentOf: (_) => const SizedBox(),
          people: const MentionPeople(me: 'me'),
          onReviewKey: () {},
          onOpenUnreadable: () => opened++,
        ),
      ]);
      await t.tap(find.byKey(const ValueKey('unreadable-learn-more')));
      expect(opened, 1);
      final link = t.widget<Text>(
        find.byKey(const ValueKey('unreadable-learn-more')),
      );
      expect(link.style!.color, ChatPalette.forName('Priya').waitingLink);
    });
  });

  group('ticks', () {
    testWidgets('sent, delivered and read stay distinct in shape and tone', (
      t,
    ) async {
      final p = ChatPalette.forName('Priya');
      Future<Icon> iconOf(MessageStatus s) async {
        await t.pumpWidget(
          MaterialApp(
            home: MessageStatusMark(status: s, isDirect: true, palette: p),
          ),
        );
        await t.pumpAndSettle();
        return t.widget<Icon>(find.byType(Icon));
      }

      final sent = await iconOf(MessageStatus.sent);
      final delivered = await iconOf(MessageStatus.delivered);
      final read = await iconOf(MessageStatus.read);
      expect(sent.icon, Icons.check);
      expect(delivered.icon, Icons.done_all);
      expect(read.icon, Icons.done_all);
      expect(sent.color, p.tickSent);
      expect(delivered.color, p.tickSent);
      expect(read.color, p.tickRead);
      expect(read.color, isNot(delivered.color));
    });

    testWidgets('without a palette the old tones stay (form cards)', (t) async {
      await t.pumpWidget(
        const MaterialApp(
          home: MessageStatusMark(status: MessageStatus.read, isDirect: true),
        ),
      );
      await t.pumpAndSettle();
      expect(t.widget<Icon>(find.byType(Icon)).color, AppColors.primaryBright);
    });
  });

  group('around the bubbles', () {
    testWidgets('the date chip is a translucent chip in the palette', (
      t,
    ) async {
      final p = ChatPalette.forName('Priya');
      await _pump(t, [const DayDivider(label: 'Today')]);
      final chip = t.widget<DecoratedBox>(
        find.byKey(const ValueKey('day-chip')),
      );
      expect((chip.decoration as BoxDecoration).color, p.chipFill);
      expect(t.widget<Text>(find.text('Today')).style!.color, p.onChip);
    });
  });
}
