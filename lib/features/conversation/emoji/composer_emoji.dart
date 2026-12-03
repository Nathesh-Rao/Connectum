import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'emoji_data.dart';
import 'emoji_item.dart';
import 'emoji_suggester.dart';
import 'emoji_text.dart';

/// The emoji side of one composer: the panel that stands in for the keyboard,
/// the suggestion for the word before the caret (shown only in the emoji
/// button) and the edits both make to
/// the text. The screen's controller owns one and gives it its own `onChanged`
/// as [onEdited], called after every edit, so the `#` command and `@` mention
/// logic see an emoji like any typed character. It reads and writes nothing
/// but emoji; what the person types is never stored or logged.
class ComposerEmoji {
  ComposerEmoji({
    required this.text,
    required this.focus,
    required this.onEdited,
    EmojiRecentsRepository? recents,
    this.debounce = const Duration(milliseconds: 120),
  }) : recents = recents ?? EmojiRecentsRepository.memory() {
    text.addListener(_onText);
    focus.addListener(_onFocus);
    fireAndLog('composer_emoji', _warmUp);
  }

  final TextEditingController text;
  final FocusNode focus;
  final void Function(String value) onEdited;
  final EmojiRecentsRepository recents;
  final Duration debounce;

  /// The panel is open (the keyboard is hidden).
  final isPanelOpen = false.obs;

  /// The panel was just closed by a tap on the field or the keyboard button:
  /// it keeps filling the keyboard's room until the keyboard has risen.
  final isHolding = false.obs;

  /// The panel's search field has focus (the keyboard is up for it).
  final isSearching = false.obs;

  /// The best match for the word before the caret, or null.
  final suggestion = Rxn<EmojiSuggestion>();

  EmojiData? _data;
  Timer? _debounce;
  Timer? _holdTimer;
  bool _isDisposed = false;

  /// [item] in the tone remembered for it.
  String shown(EmojiItem item) => item.withTone(recents.tones[item.emoji] ?? 0);

  Future<void> _warmUp() async {
    await recents.load();
    _data ??= await EmojiData.load();
  }

  // ---- panel ---------------------------------------------------------------

  /// The emoji button: closes the panel, inserts the shown suggestion, or
  /// opens the panel.
  void onButton() {
    if (isPanelOpen.value) {
      closePanel(isShowingKeyboard: true);
    } else if (suggestion.value != null) {
      insertSuggestion(suggestion.value!.best);
    } else {
      openPanel();
    }
  }

  /// A long press on the button: while a suggestion shows, the full panel.
  void onButtonLongPress() {
    if (!isPanelOpen.value && suggestion.value != null) openPanel();
  }

  void openPanel() {
    _clearSuggestion();
    _debounce?.cancel();
    isHolding.value = false;
    isPanelOpen.value = true;
    fireAndLog('composer_emoji', _hideKeyboard);
  }

  /// Closes the panel. With [isShowingKeyboard] the keyboard comes back and
  /// the panel keeps its room until it has.
  void closePanel({bool isShowingKeyboard = false}) {
    if (!isPanelOpen.value) return;
    isPanelOpen.value = false;
    isSearching.value = false;
    if (!isShowingKeyboard) return;
    _hold();
    focus.requestFocus();
    fireAndLog('composer_emoji', _showKeyboard);
  }

  /// A tap on the text field while the panel is open: the keyboard returns.
  void onFieldTap() {
    if (!isPanelOpen.value) return;
    isPanelOpen.value = false;
    isSearching.value = false;
    _hold();
  }

  void _hold() {
    isHolding.value = true;
    _holdTimer?.cancel();
    _holdTimer = Timer(const Duration(milliseconds: 800), releaseHold);
  }

  void releaseHold() {
    _holdTimer?.cancel();
    if (!_isDisposed) isHolding.value = false;
  }

  Future<void> _hideKeyboard() =>
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');

  Future<void> _showKeyboard() =>
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');

  // ---- edits ---------------------------------------------------------------

  /// An emoji from the panel: over the selection or at the caret.
  void insert(String emoji) =>
      _apply(EmojiEdit.insert(text.value, emoji), emoji);

  /// The panel's backspace key.
  void backspace() {
    final next = EmojiEdit.backspace(text.value);
    if (next.text == text.text && next.selection == text.selection) return;
    text.value = next;
    onEdited(next.text);
  }

  /// A suggestion: the emoji goes right after the typed word, which stays.
  void insertSuggestion(EmojiItem item) {
    final s = suggestion.value;
    if (s == null) return;
    final emoji = shown(item);
    _clearSuggestion();
    _apply(EmojiEdit.insertAt(text.value, s.word.end, emoji), emoji);
    if (!focus.hasFocus) focus.requestFocus();
  }

  void _apply(TextEditingValue next, String emoji) {
    text.value = next;
    onEdited(next.text);
    fireAndLog('composer_emoji', () => recents.use(emoji));
  }

  // ---- suggestions ----------------------------------------------------------

  void _onText() {
    if (isPanelOpen.value) return;
    final current = suggestion.value;
    if (current != null) {
      final now = EmojiWord.before(text.text, text.selection.baseOffset);
      if (now != current.word) _clearSuggestion();
    }
    _debounce?.cancel();
    _debounce = Timer(debounce, recompute);
  }

  void _onFocus() {
    if (!focus.hasFocus) {
      _debounce?.cancel();
      _clearSuggestion();
    }
  }

  void _clearSuggestion() {
    if (suggestion.value != null) suggestion.value = null;
  }

  /// The suggestion for the caret now (the debounce calls it).
  void recompute() {
    if (_isDisposed) return;
    final sel = text.selection;
    if (isPanelOpen.value ||
        !focus.hasFocus ||
        !sel.isValid ||
        !sel.isCollapsed) {
      _clearSuggestion();
      return;
    }
    final data = _data ?? EmojiData.loaded;
    if (data == null) {
      fireAndLog('composer_emoji', () async {
        _data = await EmojiData.load();
        recompute();
      });
      return;
    }
    _data = data;
    final next = EmojiSuggester(
      data,
    ).suggest(text.text, sel.baseOffset, recents: recents.recents);
    final old = suggestion.value;
    if (old != null &&
        next != null &&
        old.word == next.word &&
        old.best.emoji == next.best.emoji) {
      return;
    }
    suggestion.value = next;
  }

  void dispose() {
    _isDisposed = true;
    _debounce?.cancel();
    _holdTimer?.cancel();
    text.removeListener(_onText);
    focus.removeListener(_onFocus);
  }
}
