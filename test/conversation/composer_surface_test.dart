import 'dart:convert';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/features/conversation/conversation.dart';
import 'package:connectum/features/conversation/widgets/attachment_carousel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meta/meta.dart' show isTest;
import 'package:get/get.dart';

class _FakeController implements ConversationController {
  @override
  final tray = AttachmentTray();
  int adds = 0;
  int retries = 0;

  @override
  bool tapAddMore() {
    adds++;
    return false;
  }

  @override
  void clearTray() => tray.clear();
  @override
  void removeFromTray(PendingUpload upload) => tray.remove(upload);
  @override
  void moveInTray(int from, int to) => tray.move(from, to);
  @override
  void retryTray() => retries++;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

PickedAttachment _file(String name, {String kind = 'file', int bytes = 2048}) =>
    PickedAttachment(
      kind: kind,
      path: '/nowhere/$name',
      name: name,
      mime: kind == 'image' ? 'image/jpeg' : 'application/pdf',
      bytes: bytes,
      modifiedMs: name.hashCode,
    );

Message _message({String text = 'Hello there', bool isMine = false}) => Message(
  msgId: '1',
  convId: 'dm:bob',
  sender: 'Bob',
  isMine: isMine,
  text: text,
  ts: 1,
  status: MessageStatus.sent,
);

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double scale = 1,
  Size size = const Size(360, 640),
  bool isReduced = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: isReduced,
        ),
        child: c!,
      ),
      home: Scaffold(
        body: Align(alignment: Alignment.bottomCenter, child: child),
      ),
    ),
  );
}

BoxDecoration _surfaceDecoration(WidgetTester tester) {
  final box = tester.widget<AnimatedContainer>(
    find.descendant(
      of: find.byType(ComposerSurface),
      matching: find.byType(AnimatedContainer),
    ),
  );
  return box.decoration! as BoxDecoration;
}

double _radius(WidgetTester tester) =>
    ((_surfaceDecoration(tester).borderRadius! as BorderRadius).topLeft).x;

@isTest
void testUi(String name, Future<void> Function(WidgetTester tester) body) =>
    testWidgets(name, (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await body(tester);
      } finally {
        semantics.dispose();
      }
    });

void main() {
  group('the tray: pick limit', () {
    test('remaining and full follow the staged files', () {
      final tray = AttachmentTray();
      expect(tray.remaining, 10);
      tray.add([for (var i = 0; i < 7; i++) _file('f$i.pdf')]);
      expect(tray.remaining, 3);
      expect(tray.isFull, isFalse);
      tray.add([for (var i = 7; i < 10; i++) _file('f$i.pdf')]);
      expect(tray.remaining, 0);
      expect(tray.isFull, isTrue);
    });

    test('a picker that returns too many: the first ones in order stay', () {
      final tray = AttachmentTray();
      tray.add([for (var i = 0; i < 7; i++) _file('f$i.pdf')]);
      final said = tray.add([for (var i = 0; i < 6; i++) _file('n$i.pdf')]);
      expect(tray.items.map((u) => u.file.name).skip(7), [
        'n0.pdf',
        'n1.pdf',
        'n2.pdf',
      ]);
      expect(
        said,
        '"n3.pdf" was not added: at most 10 files go in one message, '
        'and 2 more were not added.',
      );
    });

    test('move changes the order, and is off while sending', () {
      final tray = AttachmentTray()
        ..add([_file('a.pdf'), _file('b.pdf'), _file('c.pdf')]);
      expect(tray.move(0, 2), isTrue);
      expect(tray.items.map((u) => u.file.name), ['b.pdf', 'c.pdf', 'a.pdf']);
      expect(tray.move(1, 1), isFalse);
      expect(tray.move(0, 9), isFalse);
      tray.isSending.value = true;
      expect(tray.move(0, 1), isFalse);
    });
  });

  group('the carousel', () {
    Future<_FakeController> open(
      WidgetTester tester,
      List<PickedAttachment> files, {
      double scale = 1,
      Size size = const Size(360, 640),
      bool isReduced = false,
    }) async {
      final c = _FakeController()..tray.add(files);
      await _pump(
        tester,
        AttachmentCarousel(controller: c),
        scale: scale,
        size: size,
        isReduced: isReduced,
      );
      await tester.pumpAndSettle();
      return c;
    }

    testUi('every card state at 320 px and 1.5x text', (tester) async {
      final c = _FakeController()
        ..tray.add([
          _file('d-a-very-long-document-name-for-the-quarter-end.pdf'),
          _file('b.jpg', kind: 'image'),
          _file('c.pdf'),
        ]);
      final items = c.tray.items;
      items[0]
        ..isFailed.value = true
        ..error.value = 'The server could not save the file just now.';
      items[1]
        ..isUploading.value = true
        ..progress.value = 0.4;
      items[2].isReady.value = true;
      await _pump(
        tester,
        AttachmentCarousel(controller: c),
        scale: 1.5,
        size: const Size(320, 640),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('3 files · 6 KB'), findsOneWidget);
      expect(find.text('Clear all'), findsOneWidget);
      expect(find.text('40%'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        find.text('The server could not save the file just now.'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'Retry d-a-very-long-document-name-for-the-quarter-end.pdf',
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.close), findsNWidgets(3));
    });

    testUi('a waiting card has no state mark', (tester) async {
      await open(tester, [_file('a.pdf')]);
      expect(find.byIcon(Icons.check), findsNothing);
      expect(find.byIcon(Icons.refresh), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testUi('a waiting file card shows its type tile and meta', (tester) async {
      await open(tester, [_file('report.pdf', bytes: 325 * 1024)]);
      expect(find.text('PDF'), findsOneWidget);
      expect(find.text('PDF · 325 KB'), findsOneWidget);
      expect(find.text('report.pdf'), findsOneWidget);
      expect(find.text('Clear all'), findsNothing);
      expect(find.text('1 file · 325 KB'), findsOneWidget);
    });

    testUi('card sizes: image 84 x 84, file 150 x 84', (tester) async {
      await open(tester, [_file('a.jpg', kind: 'image'), _file('b.pdf')]);
      final sizes = [
        for (final e in find.byType(TrayCard).evaluate())
          tester.getSize(
            find
                .descendant(
                  of: find.byWidget(e.widget),
                  matching: find.byType(Container),
                )
                .first,
          ),
      ];
      expect(sizes.first.width, 84);
      expect(sizes.last.width, 150);
      expect(sizes.first.height, 84);
    });

    testUi('remove takes the card out after it shrinks', (tester) async {
      final c = await open(tester, [_file('a.pdf'), _file('b.pdf')]);
      await tester.tap(find.byIcon(Icons.close).first);
      await tester.pump();
      expect(c.tray.items, hasLength(2));
      await tester.pumpAndSettle();
      expect(c.tray.items.map((u) => u.file.name), ['b.pdf']);
      expect(find.text('a.pdf'), findsNothing);
    });

    testUi('reduced motion: remove is at once', (tester) async {
      final c = await open(tester, [
        _file('a.pdf'),
        _file('b.pdf'),
      ], isReduced: true);
      await tester.tap(find.byIcon(Icons.close).first);
      expect(c.tray.items, hasLength(1));
    });

    testUi('remove and add are off while sending', (tester) async {
      final c = await open(tester, [_file('a.pdf'), _file('b.pdf')]);
      c.tray.isSending.value = true;
      await tester.pump();
      await tester.tap(find.byIcon(Icons.close).first);
      await tester.pumpAndSettle();
      expect(c.tray.items, hasLength(2));
      await tester.tap(find.text('Clear all'));
      await tester.pump();
      expect(c.tray.items, hasLength(2));
    });

    testUi('clear all empties the tray', (tester) async {
      final c = await open(tester, [_file('a.pdf'), _file('b.pdf')]);
      await tester.tap(find.text('Clear all'));
      await tester.pump();
      expect(c.tray.isEmpty, isTrue);
    });

    testUi('the add card asks to open the attach sheet', (tester) async {
      final c = await open(tester, [_file('a.pdf')]);
      await tester.tap(find.bySemanticsLabel('Add more files'));
      expect(c.adds, 1);
    });

    testUi('at 10 files the add card is dimmed and still says why', (
      tester,
    ) async {
      final c = await open(tester, [
        for (var i = 0; i < 10; i++) _file('f$i.pdf'),
      ]);
      expect(c.tray.isFull, isTrue);
      await tester.drag(
        find.byType(ReorderableListView),
        const Offset(-3000, 0),
      );
      await tester.pumpAndSettle();
      final icon = tester.widget<Icon>(find.byIcon(Icons.add));
      expect(icon.color, AppColors.disabledInk);
      await tester.tap(find.bySemanticsLabel('Add more files'));
      expect(c.adds, 1);
    });

    testUi('a failed card retries on tap, and shows its reason', (
      tester,
    ) async {
      final c = _FakeController()..tray.add([_file('a.pdf')]);
      c.tray.items.first
        ..isFailed.value = true
        ..error.value = 'Too big for the server';
      await _pump(tester, AttachmentCarousel(controller: c));
      await tester.pumpAndSettle();
      expect(find.text('Too big for the server'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Retry a.pdf'));
      expect(c.retries, 1);
    });

    testUi('no retry while sending', (tester) async {
      final c = _FakeController()..tray.add([_file('a.pdf')]);
      c.tray.items.first
        ..isFailed.value = true
        ..error.value = 'No';
      c.tray.isSending.value = true;
      await _pump(tester, AttachmentCarousel(controller: c));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Retry a.pdf'), findsNothing);
    });

    testUi('ten image cards build with a small decode size', (tester) async {
      await open(tester, [
        for (var i = 0; i < 10; i++) _file('p$i.jpg', kind: 'image'),
      ]);
      final images = tester.widgetList<Image>(find.byType(Image));
      expect(images, isNotEmpty);
      for (final i in images) {
        expect(i.image, isA<ResizeImage>());
        expect((i.image as ResizeImage).width, 200);
      }
    });
  });

  group('the surface', () {
    Widget input() => const SizedBox(height: 50, child: Text('input'));

    testUi('sections open and close, the corners ease', (tester) async {
      final show = false.obs;
      await _pump(
        tester,
        Obx(
          () => ComposerSurface(
            input: input(),
            contextCard: show.value ? const Text('card') : null,
            carousel: show.value ? const Text('carousel') : null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('card'), findsNothing);
      expect(_radius(tester), AppRadius.composerPill);
      final closed = tester.getSize(find.byType(ComposerSurface)).height;

      show.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('card'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(_radius(tester), AppRadius.composerCard);
      expect(
        tester.getSize(find.byType(ComposerSurface)).height,
        greaterThan(closed),
      );

      show.value = false;
      await tester.pumpAndSettle();
      expect(find.text('card'), findsNothing);
      expect(find.text('carousel'), findsNothing);
      expect(_radius(tester), AppRadius.composerPill);
      expect(tester.getSize(find.byType(ComposerSurface)).height, closed);
    });

    testUi('reduced motion: instant', (tester) async {
      final show = false.obs;
      await _pump(
        tester,
        Obx(
          () => ComposerSurface(
            input: input(),
            contextCard: show.value ? const Text('card') : null,
          ),
        ),
        isReduced: true,
      );
      show.value = true;
      await tester.pump();
      await tester.pump();
      expect(_radius(tester), AppRadius.composerCard);
      show.value = false;
      await tester.pump();
      await tester.pump();
      expect(find.text('card'), findsNothing);
    });

    testUi('height stops at 45% of the screen with a long text', (
      tester,
    ) async {
      final c = _FakeController()
        ..tray.add([for (var i = 0; i < 4; i++) _file('f$i.pdf')]);
      final text = TextEditingController(
        text: List.filled(60, 'word').join(' '),
      );
      addTearDown(text.dispose);
      await _pump(
        tester,
        ComposerSurface(
          contextCard: ComposerReplyCard(
            message: _message(),
            quote: 'Hello there',
            onClose: () {},
          ),
          carousel: AttachmentCarousel(controller: c),
          input: TextField(controller: text, minLines: 1, maxLines: 5),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester
            .getSize(
              find.descendant(
                of: find.byType(ComposerSurface),
                matching: find.byType(AnimatedContainer),
              ),
            )
            .height,
        lessThanOrEqualTo(640 * 0.45 + 0.5),
      );
      expect(find.byType(TextField), findsOneWidget);
    });

    testUi('320 px and 1.5x text: reply plus tray, no overflow', (
      tester,
    ) async {
      final c = _FakeController()
        ..tray.add([_file('a.pdf'), _file('b.jpg', kind: 'image')]);
      await _pump(
        tester,
        ComposerSurface(
          contextCard: ComposerReplyCard(
            message: _message(text: 'x' * 400),
            quote: 'x' * 400,
            onClose: () {},
          ),
          carousel: AttachmentCarousel(controller: c),
          input: const SizedBox(height: 50),
        ),
        scale: 1.5,
        size: const Size(320, 640),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Bob'), findsOneWidget);
      expect(find.text('2 files · 4 KB'), findsOneWidget);
    });
  });

  group('the context cards', () {
    String tag(String name, {String kind = 'file'}) => AttachmentTag(
      kind: kind,
      name: name,
      size: '1 KB',
      url: '/uploads/$name',
      type: kind == 'image' ? 'image/jpeg' : 'application/pdf',
    ).build();

    testUi('reply: sender, quote on two lines, close', (tester) async {
      var closed = 0;
      await _pump(
        tester,
        ComposerReplyCard(
          message: _message(text: 'a ' * 200),
          quote: 'a ' * 200,
          onClose: () => closed++,
        ),
      );
      expect(find.text('Bob'), findsOneWidget);
      final quote = tester.widget<Text>(find.textContaining('a a a'));
      expect(quote.maxLines, 2);
      expect(quote.overflow, TextOverflow.ellipsis);
      expect(find.byKey(const ValueKey('reply-thumbnail')), findsNothing);
      await tester.tap(find.bySemanticsLabel('Cancel reply'));
      expect(closed, 1);
    });

    testUi('reply to my own message says You', (tester) async {
      await _pump(
        tester,
        ComposerReplyCard(
          message: _message(isMine: true),
          quote: 'Hello there',
          onClose: () {},
        ),
      );
      expect(find.text('You'), findsOneWidget);
    });

    testUi('reply to files: the count line and a thumbnail', (tester) async {
      final text = [
        tag('a.jpg', kind: 'image'),
        tag('b.pdf'),
        tag('c.pdf'),
      ].join();
      await _pump(
        tester,
        ComposerReplyCard(
          message: _message(text: text),
          quote: AttachmentMessage.shortOf(text),
          thumbnail: MemoryImage(_png),
          onClose: () {},
        ),
      );
      await tester.pump();
      expect(find.text('3 attachments'), findsOneWidget);
      expect(find.byKey(const ValueKey('reply-thumbnail')), findsOneWidget);
    });

    testUi('reply to one photo says Photo', (tester) async {
      final text = tag('a.jpg', kind: 'image');
      await _pump(
        tester,
        ComposerReplyCard(
          message: _message(text: text),
          quote: AttachmentMessage.shortOf(text),
          onClose: () {},
        ),
      );
      expect(find.text('Photo'), findsOneWidget);
    });

    testUi('edit without files: label, words, close, no files note', (
      tester,
    ) async {
      var closed = 0;
      await _pump(
        tester,
        ComposerEditCard(words: 'the old words', onClose: () => closed++),
      );
      expect(find.text('Edit message'), findsOneWidget);
      expect(find.text('the old words'), findsOneWidget);
      expect(find.text('Files stay as sent'), findsNothing);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Cancel edit'));
      expect(closed, 1);
    });

    testUi('edit with files: read-only chips and the note', (tester) async {
      final parsed = AttachmentMessage.parse(
        'caption ${tag('a.jpg', kind: 'image')}${tag('plan.pdf')}',
      );
      await _pump(
        tester,
        ComposerEditCard(
          words: parsed.words,
          files: parsed.files,
          onClose: () {},
        ),
        scale: 1.5,
        size: const Size(320, 640),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('caption'), findsOneWidget);
      expect(find.text('plan.pdf'), findsOneWidget);
      expect(find.text('a.jpg'), findsOneWidget);
      expect(find.text('Files stay as sent'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Remove')), findsNothing);
    });
  });

  testUi('the send button shows progress while files go up', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ComposerSendButton(isActive: false, isBusy: true, onTap: () {}),
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward), findsNothing);
  });
}
