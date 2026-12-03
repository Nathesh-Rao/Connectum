import 'dart:convert';
import 'dart:ui' show PictureRecorder;

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/e2e/e2e_texts.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/conversation/models/chat_item.dart';
import 'package:connectum/features/conversation/models/chat_names.dart';
import 'package:connectum/features/conversation/models/document_info.dart';
import 'package:connectum/features/conversation/widgets/bubble_shape.dart';
import 'package:connectum/features/conversation/widgets/bubble_shell.dart';
import 'package:connectum/features/conversation/widgets/chat_approval_card.dart';
import 'package:connectum/features/conversation/widgets/chat_rows.dart';
import 'package:connectum/features/conversation/widgets/composer_context_cards.dart';
import 'package:connectum/features/conversation/widgets/document_card.dart';
import 'package:connectum/features/conversation/widgets/e2e_notice.dart';
import 'package:connectum/features/conversation/widgets/message_bubble.dart';
import 'package:connectum/features/conversation/widgets/message_status_mark.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _t0 = DateTime(2026, 11, 20, 10).millisecondsSinceEpoch;

Message _m(
  String id, {
  String text = 'hello',
  bool isMine = false,
  int atMin = 0,
  String sender = 'ann',
  MessageStatus status = MessageStatus.sent,
  String? replyTo,
  String? unreadable,
}) => Message(
  msgId: id,
  convId: 'dm:ann',
  sender: isMine ? 'me' : sender,
  isMine: isMine,
  text: text,
  ts: _t0 + atMin * 60000,
  status: status,
  replyTo: replyTo,
  isEncrypted: unreadable != null,
  unreadableCode: unreadable,
  decryptState: unreadable == null ? null : 'cant_decrypt',
);

String _tag(String name, {String kind = 'file'}) =>
    '[ATTACHMENT:${jsonEncode({'kind': kind, 'name': name, 'size': '1 KB', 'url': '/uploads/$name', 'type': 'x'})}]';

Widget _bubble(
  ChatItem item, {
  Message? original,
  Set<String> myNames = const {},
}) => MessageBubble(
  item: item,
  isDirect: true,
  original: original,
  onLongPress: () {},
  onRetry: () {},
  reactions: const [],
  onReact: (_) {},
  attachmentOf: (tag) => tag.isImage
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
  myNames: myNames,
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

Finder get _shells => find.byKey(const ValueKey('bubble-shell'));

BubbleShape _shape(WidgetTester t, int i) =>
    (t.widgetList<DecoratedBox>(_shells).elementAt(i).decoration
                as ShapeDecoration)
            .shape
        as BubbleShape;

final _card = FormCardData(
  id: '7',
  caption: 'Help ticket',
  structure: 'help_ticket',
  scope: 'user',
  by: 'bruno',
  ts: _t0,
  entries: const [FormEntry(name: 'title', caption: 'Title', text: 'Printer')],
);

Widget _recordCard({required bool isMine, required bool hasTail}) => Builder(
  builder: (context) => AppFormCard(
    data: _card,
    isSent: isMine,
    onTap: () {},
    bubbleShape: RecordBubbleFrame.shapeOf(
      ChatPalette.of(context),
      isMine: isMine,
      hasTail: hasTail,
      isRtl: Directionality.of(context) == TextDirection.rtl,
    ),
    bubbleGutter: RecordBubbleFrame.gutterOf(isMine: isMine),
  ),
);

BubbleShape _recordShape(WidgetTester t) {
  final box = t
      .widgetList<DecoratedBox>(
        find.descendant(
          of: find.byType(AppFormCard),
          matching: find.byType(DecoratedBox),
        ),
      )
      .firstWhere((d) => d.decoration is ShapeDecoration);
  return (box.decoration as ShapeDecoration).shape as BubbleShape;
}

void main() {
  group('radius constants', () {
    test('8 dp shell, 6 dp inner, tail 6 x 8', () {
      expect(kBubbleRadius, 8);
      expect(kBubbleInnerRadius, 6);
      expect(AppRadius.chatBubble, kBubbleRadius);
      expect(AppRadius.chatBubbleInner, kBubbleInnerRadius);
      expect(AppSpacing.bubbleTailWidth, 6);
      expect(AppSpacing.bubbleTailHeight, 8);
      expect(kBubbleRecordBorderWidth, 1.5);
    });

    final kinds = <String, Message>{
      'text': _m('1'),
      'text mine': _m('2', isMine: true),
      'link': _m('3', text: 'see https://example.com/page'),
      'image': _m('4', text: _tag('a.png', kind: 'image')),
      'album': _m(
        '5',
        text: '${_tag('a.png', kind: 'image')}${_tag('b.png', kind: 'image')}',
      ),
      'video': _m('6', text: _tag('a.mp4', kind: 'video')),
      'file': _m('7', text: _tag('report.pdf')),
      'voice': _m('8', text: _tag('note.m4a', kind: 'audio')),
      'forwarded': _m('9', text: '↪ [Forwarded by ann • from bob]: hi'),
      'placeholder': _m(
        '10',
        text: 'e2e1:{}',
        unreadable: 'not_for_this_device',
      ),
      'cannot be read': _m('11', text: 'e2e1:{}', unreadable: 'bad_signature'),
      'sending': _m('12', isMine: true, status: MessageStatus.pending),
    };
    for (final isMineSide in [false, true]) {
      for (final e in kinds.entries) {
        if (e.value.isMine != isMineSide &&
            !const {
              'text',
              'image',
              'file',
              'forwarded',
              'placeholder',
            }.contains(e.key)) {
          continue;
        }
        testWidgets('${e.key} (${isMineSide ? 'mine' : 'theirs'}): the shell '
            'with the constants and a tail on the first of a run', (t) async {
          final msg = isMineSide == e.value.isMine
              ? e.value
              : _m(
                  e.value.msgId,
                  text: e.value.text,
                  isMine: isMineSide,
                  unreadable: e.value.unreadableCode,
                );
          await _pump(t, [_bubble(ChatItem.message(msg))]);
          expect(t.takeException(), isNull);
          expect(_shells, findsOneWidget);
          final s = _shape(t, 0);
          expect(s.radius, kBubbleRadius);
          expect(s.hasTail, BubbleTail.hasTail(ChatItem.message(msg)));
          expect(s.hasTail, isTrue);
          expect(s.isTailOnRight, isMineSide);
        });
      }
    }

    testWidgets('the unsupported card is on the shell and follows the run', (
      t,
    ) async {
      await _pump(t, [
        const UnsupportedMessageCard(time: '9:30', isMine: false),
        const UnsupportedMessageCard(
          time: '9:31',
          isMine: true,
          hasTail: false,
        ),
      ]);
      expect(_shape(t, 0).radius, kBubbleRadius);
      expect(_shape(t, 0).hasTail, isTrue);
      expect(_shape(t, 1).hasTail, isFalse);
    });

    testWidgets('only the first of a run has the tail, the last when the '
        'constant flips (rule read from BubbleTail)', (t) async {
      final a = ChatItem.message(
        _m('1'),
        isFirstOfRun: true,
        isLastOfRun: false,
      );
      final b = ChatItem.message(
        _m('2', atMin: 1),
        isFirstOfRun: false,
        isLastOfRun: true,
      );
      await _pump(t, [_bubble(a), _bubble(b)]);
      expect(_shape(t, 0).hasTail, BubbleTail.isOnFirstOfRun);
      expect(_shape(t, 1).hasTail, !BubbleTail.isOnFirstOfRun);
    });

    testWidgets('the tail is 6 x 8 and comes out of the same path', (t) async {
      const size = Size(120, 40);
      final withTail = const BubbleShape(
        hasTail: true,
        isTailOnRight: false,
      ).getOuterPath(Offset.zero & size);
      final without = const BubbleShape(
        hasTail: false,
        isTailOnRight: false,
      ).getOuterPath(Offset.zero & size);
      expect(withTail.getBounds().left, 0);
      expect(without.getBounds().left, 6);
      // The tail's tip is inside the 8 dp high band of the top corner.
      expect(withTail.contains(const Offset(5, 2)), isTrue);
      expect(withTail.contains(const Offset(1, 6)), isFalse);
    });
  });

  group('record bubbles', () {
    for (final isMine in [false, true]) {
      testWidgets('${isMine ? 'mine' : 'theirs'}: tail, radius, 1.5 dp border '
          'in the colour of the side', (t) async {
        await _pump(t, [_recordCard(isMine: isMine, hasTail: true)]);
        expect(t.takeException(), isNull);
        final s = _recordShape(t);
        final p = ChatPalette.forName('Priya');
        expect(s.hasTail, isTrue);
        expect(s.isTailOnRight, isMine);
        expect(s.radius, kBubbleRadius);
        expect(s.borderWidth, kBubbleRecordBorderWidth);
        expect(s.borderColor, isMine ? p.outgoing : p.incomingEdge);
        expect(s.borderColor, p.recordBorderFor(isMine: isMine));
      });
    }

    testWidgets('no tail on a later card of a run', (t) async {
      await _pump(t, [_recordCard(isMine: false, hasTail: false)]);
      expect(_recordShape(t).hasTail, isFalse);
    });

    test('the border is drawn along the path, tail included', () {
      const size = Size(160, 60);
      const s = BubbleShape(
        hasTail: true,
        isTailOnRight: false,
        borderColor: Color(0xFF123456),
        borderWidth: kBubbleRecordBorderWidth,
      );
      final bounds = s.getOuterPath(Offset.zero & size).getBounds();
      expect(bounds.left, 0, reason: 'the tail is part of the path');
      final recorder = PictureRecorder();
      s.paint(Canvas(recorder), Offset.zero & size);
      recorder.endRecording().dispose();
    });
  });

  group('colours', () {
    test('received bubbles are the old background tint, white page', () {
      for (final p in ChatPalette.all) {
        expect(p.background, p.surface);
        expect(p.incoming, isNot(p.surface));
        expect(p.incoming.a, 1);
        expect(ChatPalette.contrast(p.incoming, p.surface), greaterThan(1.0));
      }
    });

    test('a hairline of the same hue when the tint is under 1.15 on white', () {
      for (final p in ChatPalette.all) {
        final c = ChatPalette.contrast(p.incoming, p.surface);
        expect(p.isIncomingBordered, c < 1.15);
        expect(
          p.edgeFor(isMine: false),
          p.isIncomingBordered ? p.incomingBorder : null,
        );
        expect(p.edgeFor(isMine: true), isNull);
      }
    });

    test('everything that sat on the old background reads on white', () {
      for (final p in ChatPalette.all) {
        for (final pair in p.pairs) {
          expect(
            ChatPalette.contrast(pair.foreground, pair.background),
            greaterThanOrEqualTo(4.5),
            reason: pair.name,
          );
        }
        // text and meta on the received bubble and its inner card
        expect(
          ChatPalette.contrast(p.onIncoming, p.incoming),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          ChatPalette.contrast(p.incomingMeta, p.incoming),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          ChatPalette.contrast(p.incomingMeta, p.softStrong),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          ChatPalette.contrast(p.accent, p.incoming),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          ChatPalette.contrast(p.onChip, p.chipFill.withValues(alpha: 1)),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('the time of the waiting bubble and of a sending one read 4.5:1', () {
      for (final p in ChatPalette.all) {
        final waiting = Color.alphaBlend(p.waitingFill, p.surface);
        expect(
          ChatPalette.contrast(p.waitingMeta, waiting),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          ChatPalette.contrast(p.waitingText, waiting),
          greaterThanOrEqualTo(4.5),
        );
        final lifted = Color.alphaBlend(p.onOutgoingSoft, p.outgoing);
        expect(
          ChatPalette.contrast(p.onOutgoingMeta, p.outgoing),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          ChatPalette.contrast(p.onOutgoingMeta, lifted),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          ChatPalette.contrast(p.tickSent, p.outgoing),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    testWidgets(
      'the waiting bubble draws its time in the waiting meta colour',
      (t) async {
        await _pump(t, [
          _bubble(
            ChatItem.message(
              _m('1', text: 'e2e1:{}', unreadable: 'not_for_this_device'),
            ),
          ),
        ]);
        final p = ChatPalette.forName('Priya');
        final time = find.byWidgetPredicate(
          (w) =>
              w is Text &&
              w.data != null &&
              RegExp(r'\d').hasMatch(w.data!) &&
              w.data!.contains(':'),
        );
        expect(time, findsOneWidget);
        expect(t.widget<Text>(time).style?.color, p.waitingMeta);
      },
    );

    testWidgets(
      'a sending message shows the clock in the readable tick colour',
      (t) async {
        await _pump(t, [
          _bubble(
            ChatItem.message(
              _m('1', isMine: true, status: MessageStatus.pending),
            ),
          ),
        ]);
        final p = ChatPalette.forName('Priya');
        final icon = t.widget<Icon>(
          find.descendant(
            of: find.byType(MessageStatusMark),
            matching: find.byType(Icon),
          ),
        );
        expect(icon.icon, Icons.schedule);
        expect(icon.color, p.tickSent);
      },
    );

    testWidgets(
      'a received bubble is filled with the incoming tone and has the '
      'hairline only when needed',
      (t) async {
        await _pump(t, [_bubble(ChatItem.message(_m('1')))]);
        final p = ChatPalette.forName('Priya');
        final shell =
            t.widgetList<DecoratedBox>(_shells).first.decoration
                as ShapeDecoration;
        expect(shell.color, p.incoming);
        expect(_shape(t, 0).borderColor, p.edgeFor(isMine: false));
      },
    );
  });

  group('the end-to-end notice', () {
    test('the token pair reads at least 4.5:1', () {
      expect(
        ChatPalette.contrast(
          AppTones.notice.onContainer,
          AppTones.notice.container,
        ),
        greaterThanOrEqualTo(4.5),
      );
    });

    Future<void> pumpNotice(
      WidgetTester t, {
      VoidCallback? onTap,
      double width = 320,
      double scale = 1.3,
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
            child: c!,
          ),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: E2eNotice(onTap: onTap ?? () {}),
            ),
          ),
        ),
      );
    }

    testWidgets('a Material container in the fixed pair, 8 dp, full width '
        'minus 12 dp, lock, centred text, no overflow at 320 / 1.3', (t) async {
      await pumpNotice(t);
      expect(t.takeException(), isNull);
      final material = t.widget<Material>(
        find.byKey(const ValueKey('e2e-notice')),
      );
      expect(material.color, AppTones.notice.container);
      expect(
        (material.shape! as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(8),
      );
      final r = t.getRect(find.byKey(const ValueKey('e2e-notice')));
      expect(r.left, 12);
      expect(r.right, 320 - 12);
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      final text = t.widget<Text>(find.byType(Text).first);
      expect(text.textAlign, TextAlign.center);
      expect(text.textSpan!.style!.color, AppTones.notice.onContainer);
      final learn = (text.textSpan! as TextSpan).children!.last as TextSpan;
      expect(learn.text, E2eTexts.learnMore);
      expect(learn.style!.fontWeight, FontWeight.w700);
      expect(learn.style!.decoration, TextDecoration.underline);
    });

    testWidgets('does not use the chat accent: same colours in every chat', (
      t,
    ) async {
      await pumpNotice(t);
      final first = t
          .widget<Material>(find.byKey(const ValueKey('e2e-notice')))
          .color;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatPaletteScope(
              palette: ChatPalette.forName('Zed'),
              child: E2eNotice(onTap: () {}),
            ),
          ),
        ),
      );
      expect(
        t.widget<Material>(find.byKey(const ValueKey('e2e-notice'))).color,
        first,
      );
    });

    testWidgets('tap, ripple (InkWell) and button semantics with a hint', (
      t,
    ) async {
      final handle = t.ensureSemantics();
      var taps = 0;
      await pumpNotice(t, onTap: () => taps++, scale: 1);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('e2e-notice')),
          matching: find.byType(InkWell),
        ),
        findsOneWidget,
      );
      await t.tap(find.byKey(const ValueKey('e2e-notice')));
      expect(taps, 1);
      final node = t.getSemantics(
        find.bySemanticsLabel(E2eTexts.noticeSemantics),
      );
      expect(node.hint, E2eTexts.noticeHint);
      expect(node.flagsCollection.isButton, isTrue);
      handle.dispose();
    });
  });

  group('file bubbles', () {
    for (final name in [
      'a.pdf',
      'a.docx',
      'a.xlsx',
      'a.pptx',
      'a.txt',
      'a.zip',
      'a.m4a',
      'a.bin',
    ]) {
      for (final isMine in [false, true]) {
        testWidgets('$name (${isMine ? 'mine' : 'theirs'}): the bubble tones, '
            'no per-type colour', (t) async {
          await _pump(t, [
            _bubble(
              ChatItem.message(_m('1', text: _tag(name), isMine: isMine)),
            ),
          ]);
          final p = ChatPalette.forName('Priya');
          final tile = t.widget<Container>(
            find.byKey(const ValueKey('file-tile')),
          );
          final d = tile.decoration! as BoxDecoration;
          expect(d.color, p.fileTileFor(isMine: isMine));
          expect(d.border, isNull);
          final label = t.widget<Text>(
            find.descendant(
              of: find.byKey(const ValueKey('file-tile')),
              matching: find.byType(Text),
            ),
          );
          expect(label.style!.color, p.textFor(isMine: isMine));
          final card = t
              .widgetList<Container>(find.byType(Container))
              .where((c) => c.decoration is BoxDecoration)
              .map((c) => (c.decoration! as BoxDecoration).color)
              .whereType<Color>();
          expect(card, contains(p.innerFor(isMine: isMine)));
          expect(
            card.where(
              (c) => DocumentKind.values.any((k) => k.palette.background == c),
            ),
            isEmpty,
          );
        });
      }
    }

    test('the tile text reads 4.5:1 over the card', () {
      for (final p in ChatPalette.all) {
        expect(
          ChatPalette.contrast(
            p.onOutgoing,
            Color.alphaBlend(
              p.fileTileMine,
              Color.alphaBlend(p.onOutgoingSoft, p.outgoing),
            ),
          ),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          ChatPalette.contrast(
            p.onIncoming,
            Color.alphaBlend(p.fileTileTheirs, p.softStrong),
          ),
          greaterThanOrEqualTo(4.5),
        );
      }
    });
  });

  group('"You" from my own point of view', () {
    test('mine is decided by the id (isMine), never by the name', () {
      final mine = _m('1', isMine: true);
      final sameName = Message(
        msgId: '2',
        convId: 'dm:ann',
        sender: 'me',
        isMine: false,
        text: 'x',
        ts: 1,
        status: MessageStatus.sent,
      );
      expect(ChatNames.senderOf(mine), 'You');
      expect(ChatNames.senderOf(sameName), 'me');
      expect(ChatNames.senderOf(_m('3')), 'ann');
      expect(ChatNames.you, 'You');
    });

    testWidgets('reply quote header: my message says You, theirs the name', (
      t,
    ) async {
      await _pump(t, [
        _bubble(
          ChatItem.message(_m('2', replyTo: '1')),
          original: _m('1', isMine: true),
        ),
        _bubble(
          ChatItem.message(_m('4', replyTo: '3', atMin: 5)),
          original: _m('3'),
        ),
      ]);
      expect(find.text('You'), findsOneWidget);
      expect(find.text('ann'), findsOneWidget);
    });

    testWidgets('the other phone shows my real name for the same message', (
      t,
    ) async {
      final theirView = Message(
        msgId: '1',
        convId: 'dm:ann',
        sender: 'me',
        isMine: false,
        text: 'x',
        ts: _t0,
        status: MessageStatus.sent,
      );
      await _pump(t, [
        _bubble(ChatItem.message(_m('2', replyTo: '1')), original: theirView),
      ]);
      expect(find.text('me'), findsOneWidget);
      expect(find.text('You'), findsNothing);
    });

    testWidgets('forwarded label: You when I forward, You when the author is '
        'me, real names otherwise', (t) async {
      await _pump(t, [
        _bubble(
          ChatItem.message(
            _m('1', isMine: true, text: '↪ [Forwarded by Maya • from Bob]: hi'),
          ),
          myNames: const {'me', 'maya'},
        ),
        _bubble(
          ChatItem.message(
            _m('2', atMin: 5, text: '↪ [Forwarded by Bob • from Maya]: hi'),
          ),
          myNames: const {'me', 'maya'},
        ),
        _bubble(
          ChatItem.message(
            _m('3', atMin: 9, text: '↪ [Forwarded by Bob • from Dev]: hi'),
          ),
          myNames: const {'me', 'maya'},
        ),
      ]);
      expect(
        find.textContaining('Forwarded by You', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('from You', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('Forwarded by Bob • from Dev', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('the reply bar above the composer', (t) async {
      Future<void> bar(Message m) => t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ComposerReplyCard(
              message: m,
              quote: 'hi',
              people: const MentionPeople(me: 'me'),
              onClose: () {},
            ),
          ),
        ),
      );
      await bar(_m('1', isMine: true));
      expect(find.text('You'), findsOneWidget);
      await bar(_m('2'));
      expect(find.text('ann'), findsOneWidget);
    });
  });

  group('no overflow at 320 dp and 1.3 text scale', () {
    testWidgets('a mixed thread', (t) async {
      await _pump(t, [
        _bubble(
          ChatItem.message(
            _m('1', text: _tag('a-very-long-file-name-report-final.pdf')),
          ),
        ),
        _bubble(
          ChatItem.message(
            _m('2', isMine: true, atMin: 1, text: _tag('b.xlsx')),
          ),
        ),
        _bubble(
          ChatItem.message(
            _m(
              '3',
              atMin: 2,
              text: 'e2e1:{}',
              unreadable: 'not_for_this_device',
            ),
          ),
        ),
        _recordCard(isMine: false, hasTail: true),
        _recordCard(isMine: true, hasTail: true),
        const UnsupportedMessageCard(time: '9:30 AM', isMine: false),
      ]);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('the day chip and unread divider stay readable on white', (
    t,
  ) async {
    await _pump(t, [
      const DayDivider(label: 'Today'),
      const UnreadDivider(label: '2 new messages'),
    ]);
    expect(t.takeException(), isNull);
  });
}
