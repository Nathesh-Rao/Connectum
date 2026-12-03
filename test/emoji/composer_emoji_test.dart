import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/repositories/emoji_recents_repository.dart';
import 'package:connectum/features/conversation/conversation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Harness {
  _Harness(this.tester)
    : text = TextEditingController(),
      focus = FocusNode(),
      recents = EmojiRecentsRepository.memory() {
    emoji = ComposerEmoji(
      text: text,
      focus: focus,
      onEdited: edited.add,
      recents: recents,
    );
  }

  final WidgetTester tester;
  final TextEditingController text;
  final FocusNode focus;
  final EmojiRecentsRepository recents;
  late final ComposerEmoji emoji;
  final edited = <String>[];
  var attached = 0;
  var forms = 0;
  var sent = 0;

  Future<void> pump({
    Size size = const Size(411, 800),
    double scale = 1,
    bool isReduced = false,
    bool hasAttach = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: isReduced,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: EmojiBackGuard(
            emoji: emoji,
            child: Column(
              children: [
                const Spacer(),
                ComposerSurface(
                  input: ComposerInputRow(
                    textController: text,
                    focusNode: focus,
                    emoji: emoji,
                    onAttach: hasAttach ? () => attached++ : null,
                    onForms: () => forms++,
                    isSendActive: true,
                    onSend: () => sent++,
                    onChanged: edited.add,
                  ),
                ),
                EmojiPanelSlot(emoji: emoji),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// Types [value] with the caret at [caret] (the end by default).
  Future<void> type(String value, {int? caret, int? end}) async {
    focus.requestFocus();
    await tester.pump();
    text.value = TextEditingValue(
      text: value,
      selection: TextSelection(
        baseOffset: caret ?? value.length,
        extentOffset: end ?? caret ?? value.length,
      ),
    );
    await tester.pump(const Duration(milliseconds: 130));
  }

  Finder get field => find.byType(TextField).first;
  Finder get search => find.byType(TextField).last;
  Finder get emojiButton =>
      find.bySemanticsLabel(RegExp(r'^(Emoji|Keyboard|Insert .*)$'));
  Future<void> tapEmojiButton() async {
    await tester.tap(emojiButton);
    await tester.pump();
  }

  void dispose() {
    emoji.dispose();
    text.dispose();
    focus.dispose();
  }
}

void main() {
  late _Harness h;

  void ui(String name, Future<void> Function(WidgetTester t) body) =>
      testWidgets(name, (t) async {
        // The asset is read in the real zone, before anything asks for it.
        await t.runAsync(EmojiData.load);
        final semantics = t.ensureSemantics();
        h = _Harness(t);
        try {
          await body(t);
        } finally {
          h.dispose();
          semantics.dispose();
        }
      });

  group('layout', () {
    ui('order: emoji, field, attach, add, send; each opens its flow', (
      t,
    ) async {
      await h.pump(size: const Size(430, 800));
      double x(String label) => t.getCenter(find.bySemanticsLabel(label)).dx;
      final emojiX = t.getCenter(h.emojiButton).dx;
      final fieldX = t.getCenter(h.field).dx;
      expect(emojiX, lessThan(fieldX));
      expect(fieldX, lessThan(x('Attach')));
      expect(x('Attach'), lessThan(x('Forms')));
      expect(x('Forms'), lessThan(x('Send')));
      expect(t.getSize(find.byType(AppTextField)).width, greaterThan(120));

      await t.tap(find.bySemanticsLabel('Attach'));
      await t.tap(find.bySemanticsLabel('Forms'));
      await t.tap(find.bySemanticsLabel('Send'));
      expect([h.attached, h.forms, h.sent], [1, 1, 1]);
      expect(t.takeException(), isNull);
    });

    ui('buttons are at least 44 dp and have tooltips', (t) async {
      await h.pump(size: const Size(430, 800));
      for (final label in ['Emoji', 'Attach', 'Forms', 'Send']) {
        final size = t.getSize(find.bySemanticsLabel(label));
        expect(size.width, greaterThanOrEqualTo(44), reason: label);
        expect(size.height, greaterThanOrEqualTo(44), reason: label);
      }
      expect(find.byType(Tooltip), findsAtLeastNWidgets(4));
    });

    ui('320 dp at 1.3 text: attach and forms fold into Add', (t) async {
      await h.pump(size: const Size(320, 640), scale: 1.3);
      expect(find.bySemanticsLabel('Attach'), findsNothing);
      expect(find.bySemanticsLabel('Forms'), findsNothing);
      expect(find.bySemanticsLabel('Add'), findsOneWidget);
      expect(
        t.getSize(find.byType(AppTextField)).width,
        greaterThanOrEqualTo(120),
      );
      await t.tap(find.bySemanticsLabel('Add'));
      await t.pumpAndSettle();
      expect(find.text('Attach'), findsOneWidget);
      expect(find.text('Forms'), findsOneWidget);
      await t.tap(find.text('Attach'));
      await t.pumpAndSettle();
      expect(h.attached, 1);
      await t.tap(find.bySemanticsLabel('Add'));
      await t.pumpAndSettle();
      await t.tap(find.text('Forms'));
      await t.pumpAndSettle();
      expect(h.forms, 1);
      expect(t.takeException(), isNull);
    });

    ui('a wide row keeps all five and the field is wide', (t) async {
      await h.pump(size: const Size(390, 800));
      expect(find.bySemanticsLabel('Add'), findsNothing);
      expect(
        t.getSize(find.byType(AppTextField)).width,
        greaterThanOrEqualTo(120),
      );
    });

    ui('no attach button where there is no attach (workspace)', (t) async {
      await h.pump(size: const Size(320, 640), hasAttach: false);
      expect(find.bySemanticsLabel('Attach'), findsNothing);
      expect(find.bySemanticsLabel('Add'), findsNothing);
      expect(find.bySemanticsLabel('Forms'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('panel', () {
    ui('the button swaps keyboard and panel, the icon follows', (t) async {
      await h.pump();
      expect(find.byIcon(Icons.emoji_emotions_outlined), findsOneWidget);
      await h.tapEmojiButton();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(EmojiPanel), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_outlined), findsOneWidget);
      expect(find.bySemanticsLabel('Keyboard'), findsOneWidget);
      await h.tapEmojiButton();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(EmojiPanel), findsNothing);
      expect(h.emoji.isPanelOpen.value, isFalse);
    });

    ui('a tap on the field closes the panel', (t) async {
      await h.pump();
      h.emoji.openPanel();
      await t.pump();
      await t.tap(h.field);
      await t.pump(const Duration(milliseconds: 100));
      expect(h.emoji.isPanelOpen.value, isFalse);
    });

    ui('the back gesture closes the panel first', (t) async {
      await h.pump();
      h.emoji.openPanel();
      await t.pump();
      expect(h.emoji.isPanelOpen.value, isTrue);
      await t.binding.handlePopRoute();
      await t.pump();
      expect(h.emoji.isPanelOpen.value, isFalse);
      expect(find.byType(EmojiPanel), findsNothing);
    });

    ui('it takes the keyboard\'s height with no jump', (t) async {
      await h.pump(size: const Size(411, 800));
      // The keyboard is up: its height is learned.
      t.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(t.view.resetViewInsets);
      await t.pump();
      final withKeyboard = t.getBottomLeft(find.byType(ComposerSurface)).dy;
      // The keyboard goes, the panel comes: the composer stays.
      t.view.viewInsets = FakeViewPadding.zero;
      h.emoji.openPanel();
      await t.pump();
      final withPanel = t.getBottomLeft(find.byType(ComposerSurface)).dy;
      expect(withPanel, closeTo(withKeyboard, 0.5));
      expect(t.getSize(find.byType(EmojiPanel)).height, closeTo(300, 0.5));
      expect(t.takeException(), isNull);
    });

    ui('tap inserts at the caret and counts as recent', (t) async {
      await h.pump();
      await h.type('hello world', caret: 5);
      h.emoji.openPanel();
      await t.pump();
      await t.tap(find.bySemanticsLabel('grinning face').first);
      await t.pump();
      expect(h.text.text, 'hello😀 world');
      expect(h.text.selection, const TextSelection.collapsed(offset: 7));
      expect(h.edited.last, 'hello😀 world');
      expect(h.recents.recents.first.emoji, '😀');
    });

    ui('tap replaces a selection', (t) async {
      await h.pump();
      await h.type('hello world', caret: 6, end: 11);
      h.emoji.openPanel();
      await t.pump();
      await t.tap(find.bySemanticsLabel('grinning face').first);
      await t.pump();
      expect(h.text.text, 'hello 😀');
    });

    ui('backspace deletes before the caret', (t) async {
      await h.pump();
      await h.type('ab😀');
      h.emoji.openPanel();
      await t.pump();
      await t.tap(find.bySemanticsLabel('Delete'));
      await t.pump();
      expect(h.text.text, 'ab');
    });

    ui('an emoji does not break # commands or mentions', (t) async {
      await h.pump();
      await h.type('#leave ');
      h.emoji.openPanel();
      await t.pump();
      await t.tap(find.bySemanticsLabel('grinning face').first);
      await t.pump();
      // The host's onChanged saw the new text, as it does for typing.
      expect(h.edited.last, '#leave 😀');
    });

    ui('no Recent section, tab or hint when empty; it appears at the start '
        'after the first use, then by recency', (t) async {
      await h.pump();
      h.emoji.openPanel();
      await t.pump();
      expect(find.text('Recent'), findsNothing);
      expect(find.bySemanticsLabel('Recent'), findsNothing);
      expect(find.text('Emoji you use will show up here.'), findsNothing);
      expect(find.bySemanticsLabel('Smileys & people'), findsWidgets);
      await h.recents.use('🚀', nowMs: 1);
      await h.recents.use('🔥', nowMs: 2);
      await t.pump();
      expect(find.text('Recent'), findsOneWidget);
      expect(find.bySemanticsLabel('Recent'), findsWidgets);
      final first = t.getTopLeft(find.text('🔥').first).dx;
      final second = t.getTopLeft(find.text('🚀').first).dx;
      expect(first, lessThan(second));
    });

    ui('search narrows the grid', (t) async {
      await h.pump();
      h.emoji.openPanel();
      await t.pump();
      await t.enterText(h.search, 'rocket');
      await t.pump();
      expect(find.text('🚀'), findsOneWidget);
      expect(find.text('🔥'), findsNothing);
      await t.enterText(h.search, 'qqqqq');
      await t.pump();
      expect(find.text('No emoji found'), findsOneWidget);
    });

    ui('a tab jumps to its section', (t) async {
      await h.pump();
      h.emoji.openPanel();
      await t.pump();
      await t.tap(find.bySemanticsLabel('Flags'));
      await t.pumpAndSettle();
      expect(find.text('Flags'), findsWidgets);
      expect(t.takeException(), isNull);
    });

    ui('long press on a person offers tones and keeps the choice', (t) async {
      await h.pump();
      h.emoji.openPanel();
      await t.pump();
      await t.enterText(h.search, 'waving hand');
      await t.pump();
      await t.longPress(find.bySemanticsLabel('waving hand').first);
      await t.pumpAndSettle();
      await t.tap(find.bySemanticsLabel('waving hand, tone 3'));
      await t.pumpAndSettle();
      expect(h.text.text, '👋🏽');
      expect(h.recents.tones['👋'], 3);
    });

    ui('no overflow at 320 dp and 1.3 text with the panel open', (t) async {
      await h.pump(size: const Size(320, 640), scale: 1.3);
      h.emoji.openPanel();
      await t.pump();
      expect(t.takeException(), isNull);
    });
  });

  group('suggestions', () {
    String? shown() => h.emoji.suggestion.value?.best.emoji;

    ui('the button morphs into the best match for the last word', (t) async {
      await h.pump();
      await h.type('see you lol');
      expect(shown(), '😂');
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('😂'), findsWidgets);
      expect(
        find.bySemanticsLabel('Insert face with tears of joy'),
        findsOneWidget,
      );
    });

    ui('a tap inserts it after the word and the icon returns', (t) async {
      await h.pump();
      await h.type('see you lol');
      await h.tapEmojiButton();
      await t.pump(const Duration(milliseconds: 300));
      expect(h.text.text, 'see you lol😂');
      expect(h.edited.last, 'see you lol😂');
      await t.pump(const Duration(milliseconds: 200));
      expect(h.emoji.suggestion.value, isNull);
      expect(find.byIcon(Icons.emoji_emotions_outlined), findsOneWidget);
      expect(h.recents.recents.first.emoji, '😂');
    });

    ui('there is no suggestion tray above the field', (t) async {
      await h.pump();
      await h.type('so happy');
      await t.pump(const Duration(milliseconds: 100));
      expect(h.emoji.suggestion.value, isNotNull);
      expect(find.bySemanticsLabel('More emoji'), findsNothing);
    });

    ui('a long press while a suggestion shows opens the full panel', (t) async {
      await h.pump();
      await h.type('thanks');
      await t.pump(const Duration(milliseconds: 100));
      expect(
        find.byTooltip(RegExp(r'Long press for all emoji')),
        findsOneWidget,
      );
      await t.longPress(h.emojiButton);
      await t.pump(const Duration(milliseconds: 100));
      expect(h.emoji.isPanelOpen.value, isTrue);
      expect(h.emoji.suggestion.value, isNull);
      expect(h.text.text, 'thanks');
    });

    ui('a long press with no suggestion does nothing', (t) async {
      await h.pump();
      await t.longPress(h.emojiButton);
      await t.pump(const Duration(milliseconds: 100));
      expect(h.emoji.isPanelOpen.value, isFalse);
    });

    ui('a tap with no suggestion opens the panel', (t) async {
      await h.pump();
      await h.tapEmojiButton();
      await t.pump(const Duration(milliseconds: 100));
      expect(h.emoji.isPanelOpen.value, isTrue);
    });

    ui('the suggestion goes when the word changes or focus is lost', (t) async {
      await h.pump();
      await h.type('thanks');
      expect(shown(), isNotNull);
      await h.type('thanks a');
      expect(shown(), isNull);
      await h.type('lol');
      expect(shown(), isNotNull);
      h.focus.unfocus();
      await t.pump();
      expect(shown(), isNull);
    });

    ui('waits for the debounce and ignores a short word', (t) async {
      await h.pump();
      h.focus.requestFocus();
      await t.pump();
      h.text.value = const TextEditingValue(
        text: 'lol',
        selection: TextSelection.collapsed(offset: 3),
      );
      await t.pump(const Duration(milliseconds: 50));
      expect(shown(), isNull);
      await t.pump(const Duration(milliseconds: 100));
      expect(shown(), '😂');
      await h.type('l');
      expect(shown(), isNull);
    });

    ui('none in URLs, e-mails, mentions, # commands or after an emoji', (
      t,
    ) async {
      await h.pump();
      for (final text in [
        'https://example.com/lol',
        'mail me@lol',
        '@lol',
        '#leave lol',
        'lol😂',
      ]) {
        await h.type(text);
        expect(shown(), isNull, reason: text);
      }
    });

    ui('none while the panel is open', (t) async {
      await h.pump();
      h.emoji.openPanel();
      await t.pump();
      h.text.value = const TextEditingValue(
        text: 'lol',
        selection: TextSelection.collapsed(offset: 3),
      );
      await t.pump(const Duration(milliseconds: 200));
      expect(shown(), isNull);
    });

    ui('reduced motion: no animation, the change is at once', (t) async {
      await h.pump(isReduced: true);
      final morph = find.descendant(
        of: find.byType(ComposerEmojiButton),
        matching: find.byType(AnimatedSwitcher),
      );
      expect(morph, findsNothing);
      await h.type('lol');
      await t.pump();
      expect(find.text('😂'), findsWidgets);
      expect(morph, findsNothing);
    });

    ui('with motion the button cross-fades with a scale', (t) async {
      await h.pump();
      final morph = find.descendant(
        of: find.byType(ComposerEmojiButton),
        matching: find.byType(AnimatedSwitcher),
      );
      expect(morph, findsOneWidget);
      await h.type('lol');
      await t.pump(const Duration(milliseconds: 50));
      expect(find.byType(ScaleTransition), findsWidgets);
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull);
    });

    ui('each suggestion has a name for screen readers', (t) async {
      await h.pump();
      await h.type('lol');
      await t.pump(const Duration(milliseconds: 100));
      final best = h.emoji.suggestion.value!.best;
      expect(find.bySemanticsLabel(RegExp(best.label)), findsWidgets);
    });
  });
}
