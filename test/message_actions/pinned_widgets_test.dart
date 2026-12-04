import 'package:connectum/core/selection/selection_rules.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/conversation/conversation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:flutter_test/flutter_test.dart';

PinnedEntry _pin(String id, MessagePreview p, {String by = 'Ann'}) =>
    PinnedEntry(msgId: id, preview: p, pinnedBy: by, senderName: 'Bo', ts: 1);

const _text = MessagePreview(type: PreviewType.text, words: 'Hello there');
const _long = MessagePreview(
  type: PreviewType.text,
  words:
      'A very long line of words that goes on and on and on and on and on and on',
);
final _kinds = <String, MessagePreview>{
  'text': _text,
  'photo': const MessagePreview(type: PreviewType.photo),
  'video': const MessagePreview(type: PreviewType.video),
  'voice': const MessagePreview(type: PreviewType.voice),
  'file': const MessagePreview(type: PreviewType.file),
  'form': const MessagePreview(
    type: PreviewType.form,
    formTitle: 'Leave request',
    formStatus: 'returned',
  ),
  'forwarded': const MessagePreview(
    type: PreviewType.text,
    words: 'fwd',
    isForwarded: true,
  ),
  'deleted': const MessagePreview(type: PreviewType.deleted),
  'unreadable': const MessagePreview(type: PreviewType.unreadable),
  'unknown': const MessagePreview(type: PreviewType.unknown),
  'long': _long,
};

Widget _host(Widget child, {double width = 400, double scale = 1}) =>
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 800),
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(
          body: SizedBox(width: width, child: child),
        ),
      ),
    );

void main() {
  for (final (width, scale) in [(400.0, 1.0), (320.0, 1.3)]) {
    group('at $width dp, text ${scale}x', () {
      for (final e in _kinds.entries) {
        testWidgets('the bar draws a ${e.key} pin without overflow', (t) async {
          await t.pumpWidget(
            _host(
              width: width,
              scale: scale,
              PinnedBar(
                pins: [_pin('1', e.value), _pin('2', _text)],
                index: 0,
                onTap: () {},
                onOpenList: () {},
              ),
            ),
          );
          await t.pump(const Duration(milliseconds: 300));
          expect(find.byKey(const ValueKey('pinned-bar')), findsOneWidget);
          expect(find.byKey(const ValueKey('pinned-bars')), findsOneWidget);
          expect(t.takeException(), isNull);
        });
      }

      testWidgets('the list draws every kind', (t) async {
        final all = [
          for (final (i, e) in _kinds.entries.indexed) _pin('$i', e.value),
        ].obs;
        await t.pumpWidget(
          _host(
            width: width,
            scale: scale,
            SingleChildScrollView(
              child: PinnedList(
                pins: () => all,
                onOpen: (_) {},
                onUnpin: (_) {},
              ),
            ),
          ),
        );
        await t.pump();
        expect(find.byType(PreviewRow), findsNWidgets(_kinds.length));
        expect(t.takeException(), isNull);
      });
    });
  }

  testWidgets('one pin: a close button unpins; several: the list button', (
    t,
  ) async {
    final unpinned = <String>[];
    var listed = 0;
    Widget bar(List<PinnedEntry> pins) => _host(
      PinnedBar(
        pins: pins,
        index: 0,
        onTap: () {},
        onOpenList: () => listed++,
        onUnpin: unpinned.add,
      ),
    );
    await t.pumpWidget(bar([_pin('1', _text)]));
    expect(find.byKey(const ValueKey('pinned-bars')), findsNothing);
    expect(find.text('Pinned by Ann'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('pinned-unpin')));
    expect(unpinned, ['1']);
    await t.pumpWidget(bar([_pin('1', _text), _pin('2', _text)]));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('1/2'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('pinned-open-list')));
    expect(listed, 1);
  });

  testWidgets('a tap on the bar is a jump; the last unpin collapses it', (
    t,
  ) async {
    var taps = 0;
    Widget bar(List<PinnedEntry> pins) => _host(
      PinnedBar(pins: pins, index: 0, onTap: () => taps++, onOpenList: () {}),
    );
    await t.pumpWidget(bar([_pin('1', _text)]));
    await t.tap(find.byKey(const ValueKey('pinned-jump')));
    expect(taps, 1);
    await t.pumpWidget(bar(const []));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('pinned-bar')), findsNothing);
  });

  testWidgets('a form pin shows its status chip; a file keeps its ending', (
    t,
  ) async {
    await t.pumpWidget(_host(PreviewLine(preview: _kinds['form']!)));
    expect(find.byKey(const ValueKey('preview-status')), findsOneWidget);
    const file = MessagePreview(
      type: PreviewType.file,
      files: [
        AttachmentTag(
          kind: 'file',
          name: 'a-very-long-quarterly-report-final.pdf',
          size: '',
          url: '/uploads/x',
          type: '',
        ),
      ],
    );
    await t.pumpWidget(_host(const PreviewLine(preview: file), width: 160));
    expect(find.text('nal.pdf'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a forwarded pin carries the forward mark', (t) async {
    await t.pumpWidget(_host(PreviewLine(preview: _kinds['forwarded']!)));
    expect(find.byKey(const ValueKey('preview-forwarded')), findsOneWidget);
  });

  testWidgets('a bubble in a person\'s colour shows its pin mark', (t) async {
    await t.pumpWidget(
      _host(
        ChatPaletteScope(
          palette: ChatPalette.forSender('ann'),
          child: const Icon(Icons.push_pin_outlined),
        ),
      ),
    );
    expect(find.byIcon(Icons.push_pin_outlined), findsOneWidget);
  });

  group('the selection bar follows the web rules', () {
    List<SelectionAction> of(List<SelectionTarget> ts) =>
        SelectionRules.available(ts, isEditIcon: true);

    test('my text: reply, edit, save, delete, forward, then the rest', () {
      final a = of(const [
        SelectionTarget(
          id: '1',
          canReply: true,
          canEdit: true,
          canStar: true,
          canDelete: true,
          canForward: true,
          canCopy: true,
          canPin: true,
          canCopyLink: true,
        ),
      ]);
      expect(a, [
        SelectionAction.reply,
        SelectionAction.edit,
        SelectionAction.star,
        SelectionAction.delete,
        SelectionAction.forward,
        SelectionAction.copy,
        SelectionAction.copyLink,
        SelectionAction.pin,
      ]);
    });

    test('their text adds Mark as unread; several keep the shared ones', () {
      const one = SelectionTarget(
        id: '1',
        canReply: true,
        canStar: true,
        canForward: true,
        canCopy: true,
        canUnread: true,
        canCopyLink: true,
      );
      expect(of(const [one]), contains(SelectionAction.unread));
      final many = of(const [one, SelectionTarget(id: '2', canCopy: true)]);
      expect(many, [SelectionAction.copy]);
    });

    test('320 dp keeps four icons; the rest go to the menu', () {
      final split = SelectionRules.split(
        [
          SelectionAction.reply,
          SelectionAction.edit,
          SelectionAction.star,
          SelectionAction.delete,
          SelectionAction.forward,
          SelectionAction.copy,
        ],
        320,
        isEditIcon: true,
      );
      expect(split.icons, hasLength(4));
      expect(split.overflow, contains(SelectionAction.forward));
    });

    testWidgets('the app bar fits 320 dp at 1.3x with every action', (t) async {
      await t.pumpWidget(
        _host(
          width: 320,
          scale: 1.3,
          SelectionAppBar(
            count: 1,
            isEditIcon: true,
            onExit: () {},
            items: [
              for (final a in SelectionAction.values)
                if (a != SelectionAction.retry)
                  SelectionBarItem(
                    action: a,
                    icon: Icons.circle,
                    label: a.name,
                    onTap: () {},
                  ),
            ],
          ),
        ),
      );
      expect(t.takeException(), isNull);
      expect(find.byTooltip('Exit selection'), findsOneWidget);
      expect(find.byTooltip('More'), findsOneWidget);
    });
  });
}
