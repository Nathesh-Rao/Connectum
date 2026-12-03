import 'dart:convert';

import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/conversation.dart';
import 'package:connectum/data/models/message.dart';
import 'package:connectum/features/conversation/models/chat_item.dart';
import 'package:connectum/features/conversation/models/forward.dart';
import 'package:connectum/features/conversation/widgets/attachment_grid.dart';
import 'package:connectum/features/conversation/widgets/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

String tag(String name, {String kind = 'file', Map<String, String>? e2e}) =>
    '[ATTACHMENT:${jsonEncode({'kind': kind, 'name': name, 'size': '1 KB', 'url': '/uploads/$name${e2e == null ? '' : '.e2e'}', 'type': 'x', 'e2e': ?e2e})}]';

Message msg(String text, {bool isEncrypted = false}) => Message(
  msgId: '1',
  convId: 'dm:ann',
  sender: 'ann',
  isMine: true,
  text: text,
  ts: 1,
  status: MessageStatus.sent,
  kind: 'chat',
  isEncrypted: isEncrypted,
  decryptState: isEncrypted ? 'ok' : null,
);

Future<void> setUp(
  WidgetTester t, {
  double width = 320,
  double scale = 1.5,
}) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Widget app(Widget child, {double scale = 1.5}) => MaterialApp(
  builder: (context, c) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: c!,
  ),
  home: Scaffold(body: child),
);

Widget bubble(String text, {List<String>? seen, bool isEncrypted = false}) =>
    MessageBubble(
      item: ChatItem.message(msg(text, isEncrypted: isEncrypted)),
      isDirect: true,
      original: null,
      onLongPress: () {},
      onRetry: () {},
      reactions: const [],
      onReact: (_) {},
      onReviewKey: () {},
      people: const MentionPeople(me: 'me'),
      attachmentOf: (f) {
        seen?.add('one:${f.name}');
        return SizedBox(
          key: ValueKey('one:${f.name}'),
          width: 200,
          height: 50,
          child: Text(f.name),
        );
      },
      imagesOf: (images) {
        seen?.add('grid:${images.length}');
        return AttachmentGrid(
          count: images.length,
          tileOf: (i) => ColoredBox(
            key: ValueKey('tile$i'),
            color: Colors.grey,
            child: i == 1
                ? const AttachmentTileProblem(
                    message: 'Could not open this file',
                  )
                : null,
          ),
        );
      },
    );

void main() {
  test('column rule: 1, 2, 3, 4, 5, 7, 10 pictures', () {
    final cols = {
      for (final n in [1, 2, 3, 4, 5, 7, 10]) n: AttachmentGrid.columnsFor(n),
    };
    expect(cols, {1: 1, 2: 2, 3: 3, 4: 2, 5: 3, 7: 3, 10: 3});
  });

  testWidgets('grid tiles keep a fixed shape, no overflow at 320 px / 1.5x', (
    t,
  ) async {
    await setUp(t);
    for (final n in [1, 2, 3, 4, 5, 7, 10]) {
      await t.pumpWidget(
        app(
          Align(
            alignment: Alignment.topLeft,
            child: AttachmentGrid(
              count: n,
              tileOf: (i) => KeyedSubtree(
                key: ValueKey('t$i'),
                child: i == 1
                    ? const AttachmentTileProblem(
                        message: 'Could not open this file',
                      )
                    : const ColoredBox(color: Colors.grey),
              ),
            ),
          ),
        ),
      );
      expect(t.takeException(), isNull, reason: '$n pictures');
      final sizes = {
        for (var i = 0; i < n; i++) t.getSize(find.byKey(ValueKey('t$i'))),
      };
      expect(sizes.length, 1, reason: '$n: one tile size');
    }
  });

  testWidgets('mixed message: one grid, the files as cards, words, time', (
    t,
  ) async {
    await setUp(t);
    final seen = <String>[];
    final text =
        'trip ${tag('a.png', kind: 'image')}${tag('b.pdf')}${tag('c.png', kind: 'image')}${tag('d.png', kind: 'image')}${tag('e.docx')}';
    await t.pumpWidget(app(bubble(text, seen: seen)));
    expect(t.takeException(), isNull);
    expect(seen.where((s) => s.startsWith('grid')), ['grid:3']);
    expect(find.byKey(const ValueKey('one:b.pdf')), findsOneWidget);
    expect(find.byKey(const ValueKey('one:e.docx')), findsOneWidget);
    expect(find.textContaining('trip', findRichText: true), findsOneWidget);
    expect(find.textContaining('ATTACHMENT'), findsNothing);
    expect(find.byKey(const ValueKey('tile2')), findsOneWidget);
    // The broken one says so; the others are still there.
    expect(find.text('Could not open this file'), findsOneWidget);
    expect(find.byKey(const ValueKey('tile0')), findsOneWidget);
  });

  testWidgets('old single-file message is drawn as before (one card)', (
    t,
  ) async {
    await setUp(t, scale: 1);
    final seen = <String>[];
    await t.pumpWidget(
      app(bubble(tag('a.png', kind: 'image'), seen: seen), scale: 1),
    );
    expect(seen, ['one:a.png']);
  });

  testWidgets('one picture among files is drawn alone, not as a grid', (
    t,
  ) async {
    await setUp(t);
    final seen = <String>[];
    await t.pumpWidget(
      app(bubble('${tag('a.png', kind: 'image')}${tag('b.pdf')}', seen: seen)),
    );
    expect(seen, ['one:a.png', 'one:b.pdf']);
  });

  testWidgets('a bad tag stays in the words and is shown as text', (t) async {
    await setUp(t);
    const bad = '[ATTACHMENT:{"kind":"image",]';
    await t.pumpWidget(app(bubble('hi $bad')));
    expect(
      find.textContaining('hi [ATTACHMENT', findRichText: true),
      findsOneWidget,
    );
  });

  group('encrypted message with one broken file', () {
    final text =
        '${tag('a.png', kind: 'image', e2e: {'key': 'K1', 'iv': 'I1'})}'
        '${tag('b.pdf', e2e: {'key': 'K2'})}'
        '${tag('c.pdf', e2e: {'key': 'K3', 'iv': 'I3'})}';

    test('each file has its own key; the broken one is unreadable alone', () {
      final files = AttachmentMessage.parse(text).files;
      expect(files.map((f) => f.isEncrypted), [true, false, true]);
      expect(files.map((f) => f.isUnreadable), [false, true, false]);
      expect(files[0].e2eKey, isNot(files[2].e2eKey));
    });

    test('an unreadable file blocks forwarding; keys never show in words', () {
      expect(Forward.canForward(msg(text, isEncrypted: true)), isFalse);
      expect(AttachmentMessage.parse(text).words, '');
      expect(AttachmentMessage.previewOf(text), '3 attachments');
      expect(AttachmentMessage.searchText(text), 'a.png b.pdf c.pdf');
    });

    testWidgets('bubble shows no raw key or iv', (t) async {
      await setUp(t);
      await t.pumpWidget(app(bubble(text, isEncrypted: true)));
      expect(find.textContaining('K1'), findsNothing);
      expect(find.textContaining('I3'), findsNothing);
    });
  });

  group('forward', () {
    final sealed =
        'hi ${tag('a', e2e: {'key': 'K', 'iv': 'I'})}${tag('b', e2e: {'key': 'K2', 'iv': 'I2'})}';
    final plain = 'hi ${tag('a')}${tag('b')}';

    test('keeps the words and every tag exactly', () {
      final line = Forward.text(msg(plain), forwarder: 'Me', author: 'Ann');
      expect(line, '↪ [Forwarded by Me]: $plain');
    });

    test('files only: nothing is added', () {
      final only = '${tag('a')}${tag('b')}';
      expect(
        Forward.text(msg(only), forwarder: 'Me', author: 'Ann'),
        '↪ [Forwarded by Me]: $only',
      );
    });

    test('plain files go to plain chats, sealed ones to encrypted chats', () {
      final plainChat = Conversation(convId: 'dm:x', kind: 'dm', title: 'x');
      final sealedChat = Conversation(
        convId: 'dm:y',
        kind: 'dm',
        title: 'y',
        isEncrypted: true,
      );
      expect(Forward.canGoTo(msg(plain), plainChat), isTrue);
      expect(Forward.canGoTo(msg(plain), sealedChat), isFalse);
      expect(Forward.canGoTo(msg(sealed), sealedChat), isTrue);
      expect(Forward.canGoTo(msg(sealed), plainChat), isFalse);
    });

    test('the sheet line counts the files', () {
      expect(Forward.previewOf(msg('${tag('a')}${tag('b')}')), '2 attachments');
    });
  });
}
