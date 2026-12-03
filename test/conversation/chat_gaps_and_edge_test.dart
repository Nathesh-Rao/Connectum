import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/conversation/models/chat_item.dart';
import 'package:connectum/features/conversation/widgets/bubble_shape.dart';
import 'package:connectum/features/conversation/widgets/chat_approval_card.dart';
import 'package:connectum/features/conversation/widgets/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _t0 = DateTime(2026, 11, 20, 10).millisecondsSinceEpoch;

const _imageTag =
    '[ATTACHMENT:{"kind":"image","name":"a.png","size":"1 KB",'
    '"url":"/uploads/a.png","type":"image/png"}]';
const _fileTag =
    '[ATTACHMENT:{"kind":"file","name":"a.pdf","size":"1 KB",'
    '"url":"/uploads/a.pdf","type":"application/pdf"}]';

Message _m(String id, String body, {bool isMine = false, String? kind}) =>
    Message(
      msgId: id,
      convId: 'dm:ann',
      sender: isMine ? 'me' : 'ann',
      isMine: isMine,
      text: switch (body) {
        'image' => _imageTag,
        'file' => _fileTag,
        _ => 'hello',
      },
      ts: _t0,
      status: MessageStatus.sent,
      kind: kind ?? (body == 'card' ? 'form' : 'chat'),
    );

ChatItem _item(String body, {bool isFirst = false, bool isMine = false}) =>
    ChatItem.message(
      _m('x-$body', body, isMine: isMine),
      isFirstOfRun: isFirst,
      isLastOfRun: true,
    );

double _hueGap(Color a, Color b) {
  final d = (HSLColor.fromColor(a).hue - HSLColor.fromColor(b).hue).abs();
  return d > 180 ? 360 - d : d;
}

Widget _app(Widget body) => MaterialApp(
  builder: (context, c) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: const TextScaler.linear(1.3)),
    child: c!,
  ),
  home: Scaffold(body: body),
);

void main() {
  group('the received card border', () {
    for (final name in ['Priya Nair', 'Li Wei', 'Bruno Ray', 'Team', '']) {
      test('"$name": the received edge, the hue of the received bubble, '
          'at least 2:1 on white; mine keeps the chat accent', () {
        final p = ChatPalette.forSender(name);
        final edge = p.recordBorderFor(isMine: false);
        expect(edge, p.incomingEdge);
        expect(ChatPalette.contrast(edge, p.surface), greaterThanOrEqualTo(2));
        expect(_hueGap(edge, p.incomingBorder), lessThan(6));
        expect(_hueGap(edge, p.incoming), lessThan(8));
        expect(p.recordBorderFor(isMine: true), p.outgoing);
        expect(p.strongFor(isMine: true), p.outgoing);
        expect(p.lineTint, p.incomingBorder);
        expect(p.tileTint, p.soft);
        expect(ChatPalette.contrast(p.onOutgoing, p.strong), greaterThan(4.5));
      });
    }

    test('every palette: edge reads 2:1 on white and keeps the hue family', () {
      for (final p in ChatPalette.all) {
        expect(
          ChatPalette.contrast(p.incomingEdge, p.surface),
          greaterThanOrEqualTo(2),
        );
        expect(_hueGap(p.incomingEdge, p.strong), lessThan(40));
      }
    });

    test('two senders of a group get their own edge', () {
      expect(
        ChatPalette.forSender('Priya Nair').incomingEdge,
        isNot(ChatPalette.forSender('Li Wei').incomingEdge),
      );
    });

    test('the shape of a received card uses it, 1.5 dp, small radius', () {
      final p = ChatPalette.forSender('Priya Nair');
      final s = RecordBubbleFrame.shapeOf(
        p,
        isMine: false,
        hasTail: true,
        isRtl: false,
      );
      expect(s.borderColor, p.incomingEdge);
      expect(s.borderWidth, kBubbleRecordBorderWidth);
      expect(s.radius, kBubbleRadius);
    });
  });

  group('the gap above a row', () {
    const kinds = ['text', 'image', 'file', 'card'];
    bool large(String k) => k != 'text';

    test('constants', () {
      expect(ChatGaps.text, 3);
      expect(ChatGaps.large, 8);
      expect(ChatGaps.runs, 12);
      expect(ChatGaps.notices, 12);
    });

    for (final above in kinds) {
      for (final below in kinds) {
        test('$above then $below', () {
          expect(
            ChatGaps.above(_item(above), _item(below)),
            large(above) || large(below) ? ChatGaps.large : ChatGaps.text,
            reason: 'in a run',
          );
          expect(
            ChatGaps.above(_item(above), _item(below, isFirst: true)),
            ChatGaps.runs,
            reason: 'between runs',
          );
          expect(
            ChatGaps.above(
              _item(above, isMine: true),
              _item(below, isFirst: true),
            ),
            ChatGaps.runs,
            reason: 'side change, mine to theirs',
          );
          expect(
            ChatGaps.above(
              _item(above),
              _item(below, isFirst: true, isMine: true),
            ),
            ChatGaps.runs,
            reason: 'side change, theirs to mine',
          );
        });
      }
    }

    test('dividers, system rows, the top of the thread and status rows', () {
      final msg = _item('text', isFirst: true);
      for (final other in [
        const ChatItem.day('Today'),
        const ChatItem.unread('2 new'),
        const ChatItem.system('ok', refId: 'r'),
      ]) {
        expect(ChatGaps.above(msg, other), ChatGaps.notices);
        expect(ChatGaps.above(other, msg), ChatGaps.notices);
      }
      expect(ChatGaps.above(null, msg), ChatGaps.runs);
      expect(
        ChatGaps.above(const ChatItem.status(ChatItemKind.start), msg),
        ChatGaps.runs,
      );
    });

    test('an unsupported message is large', () {
      final u = ChatItem.message(
        _m('u', 'text', kind: 'poll'),
        isFirstOfRun: false,
      );
      expect(ChatGaps.isLarge(u), isTrue);
      expect(ChatGaps.above(_item('text'), u), ChatGaps.large);
    });
  });

  group('the gap on screen is the constant, not doubled', () {
    Widget bubble(ChatItem item, double gap) => MessageBubble(
      gapAbove: gap,
      item: item,
      isDirect: true,
      original: null,
      onLongPress: () {},
      onRetry: () {},
      reactions: const [],
      onReact: (_) {},
      attachmentOf: (tag) => const SizedBox(width: 120, height: 80),
      people: const MentionPeople(me: 'me'),
      onReviewKey: () {},
    );

    for (final (above, below, first, expected) in [
      ('text', 'text', false, ChatGaps.text),
      ('image', 'file', false, ChatGaps.large),
      ('text', 'image', false, ChatGaps.large),
      ('text', 'text', true, ChatGaps.runs),
    ]) {
      testWidgets('$above then $below${first ? ' (new run)' : ''}', (t) async {
        t.view.physicalSize = const Size(320, 1400);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final a = _item(above);
        final b = _item(below, isFirst: first);
        await t.pumpWidget(
          _app(
            Column(children: [bubble(a, 0), bubble(b, ChatGaps.above(a, b))]),
          ),
        );
        expect(t.takeException(), isNull);
        final shells = find.byKey(const ValueKey('bubble-shell'));
        expect(
          t.getRect(shells.at(1)).top - t.getRect(shells.at(0)).bottom,
          closeTo(expected, 0.01),
        );
      });
    }

    testWidgets('an unsupported card adds no space of its own', (t) async {
      t.view.physicalSize = const Size(320, 600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        _app(
          const Column(
            children: [
              UnsupportedMessageCard(time: '9:30', isMine: false, gapAbove: 0),
              UnsupportedMessageCard(
                time: '9:31',
                isMine: false,
                gapAbove: ChatGaps.large,
              ),
            ],
          ),
        ),
      );
      expect(t.takeException(), isNull);
      final shells = find.byKey(const ValueKey('bubble-shell'));
      expect(
        t.getRect(shells.at(1)).top - t.getRect(shells.at(0)).bottom,
        closeTo(ChatGaps.large, 0.01),
      );
    });
  });
}
