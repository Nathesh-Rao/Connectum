import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'emoji_data.dart';
import 'emoji_item.dart';

/// Sizes of the emoji panel.
class EmojiMetrics {
  EmojiMetrics._();

  /// One cell: the smallest tap target, also its fixed grid extent.
  static const double cell = AppSpacing.minTapTarget;
  static const double glyph = 26;
  static const double header = 32;
  static const double searchRow = 56;
  static const double tabRow = 44;

  /// Panel height while its search field has the keyboard.
  static const double compactHeight = 232;

  /// The keyboard height before one was seen.
  static double fallbackKeyboard(double screenHeight) =>
      (screenHeight * 0.4).clamp(260.0, 360.0);
}

/// The emoji panel: a search field, a backspace key (when [onBackspace] is
/// given), the Recents section, category tabs and a lazy grid of fixed
/// cells. A tap calls [onPick]; a long press on a person emoji offers the
/// skin tones and remembers the one chosen. It records nothing itself: the
/// caller counts the use.
class EmojiPanel extends StatefulWidget {
  const EmojiPanel({
    super.key,
    required this.recents,
    required this.onPick,
    this.onBackspace,
    this.onSearchFocus,
    this.isCompact = false,
    this.mine = const {},
  });

  final EmojiRecentsRepository recents;
  final ValueChanged<String> onPick;
  final VoidCallback? onBackspace;
  final ValueChanged<bool>? onSearchFocus;

  /// The keyboard is up for the search: no tabs, a short grid.
  final bool isCompact;

  /// Emoji to mark as already chosen (the reactions I made).
  final Set<String> mine;

  @override
  State<EmojiPanel> createState() => _EmojiPanelState();
}

class _EmojiPanelState extends State<EmojiPanel> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _scroll = ScrollController();
  final _query = ''.obs;
  final _tab = 0.obs;
  EmojiData? _data;
  bool _hasError = false;
  List<double> _offsets = const [];

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(
      () => widget.onSearchFocus?.call(_searchFocus.hasFocus),
    );
    _scroll.addListener(_syncTab);
    _load();
  }

  @override
  void dispose() {
    if (_searchFocus.hasFocus) widget.onSearchFocus?.call(false);
    _search.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final loaded = EmojiData.loaded;
    if (loaded != null) {
      _data = loaded;
      return;
    }
    try {
      final data = await EmojiData.load();
      if (mounted) setState(() => _data = data);
    } catch (_) {
      // Logged by EmojiData; the panel shows its retry.
      if (mounted) setState(() => _hasError = true);
    }
  }

  void _retry() {
    setState(() => _hasError = false);
    _load();
  }

  void _syncTab() {
    if (_offsets.isEmpty || !_scroll.hasClients) return;
    final at = _scroll.offset + 1;
    var tab = 0;
    for (var i = 0; i < _offsets.length; i++) {
      if (_offsets[i] <= at) tab = i;
    }
    if (_tab.value != tab) _tab.value = tab;
  }

  void _jumpTo(int tab) {
    if (tab >= _offsets.length || !_scroll.hasClients) return;
    final target = math.min(_offsets[tab], _scroll.position.maxScrollExtent);
    _tab.value = tab;
    final isReduced = MediaQuery.disableAnimationsOf(context);
    if (isReduced) {
      _scroll.jumpTo(target);
    } else {
      _scroll.animateTo(
        target,
        duration: AppDurations.smartControls,
        curve: AppCurves.out,
      );
    }
  }

  Future<void> _pickTone(EmojiItem item) async {
    final tone = await AppBottomSheet.show<int>(
      context,
      title: 'Skin tone',
      child: _TonePicker(item: item),
    );
    if (tone == null) return;
    await widget.recents.setTone(item.emoji, tone);
    widget.onPick(item.withTone(tone));
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final palette = ChatPalette.of(context);
    return ColoredBox(
      color: AppColors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: EmojiMetrics.searchRow,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.xxs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: AppTextField(
                      controller: _search,
                      focusNode: _searchFocus,
                      hint: 'Search emoji',
                      minHeight: EmojiMetrics.searchRow - AppSpacing.sm,
                      fillColor: palette.soft,
                      borderColor: Colors.transparent,
                      borderRadius: BorderRadius.circular(
                        AppRadius.composerPill,
                      ),
                      hasFocusRing: false,
                      textInputAction: TextInputAction.search,
                      leading: Icon(
                        Icons.search,
                        size: 20,
                        color: palette.onSoft,
                      ),
                      onChanged: (v) => _query.value = v.trim(),
                    ),
                  ),
                  if (widget.onBackspace != null)
                    _BackspaceKey(onTap: widget.onBackspace!),
                ],
              ),
            ),
          ),
          Expanded(
            child: _hasError
                ? Center(
                    child: AppButton.text(
                      label: 'Try again',
                      onPressed: _retry,
                    ),
                  )
                : data == null
                ? const Center(child: AppSpinner(size: AppSpinnerSize.sm))
                : _body(data, palette),
          ),
        ],
      ),
    );
  }

  Widget _body(EmojiData data, ChatPalette palette) {
    final recents = widget.recents;
    return Obx(() {
      final query = _query.value;
      final used = recents.recents.toList();
      final tones = Map<String, int>.of(recents.tones);
      return LayoutBuilder(
        builder: (context, box) {
          final cols = math.max(1, (box.maxWidth / EmojiMetrics.cell).floor());
          final delegate = SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisExtent: EmojiMetrics.cell,
          );

          Widget cell(EmojiItem? item, String emoji) => _Cell(
            emoji: emoji,
            label: item?.label ?? emoji,
            isMine: widget.mine.contains(emoji),
            onTap: () => widget.onPick(emoji),
            onLongPress: item != null && item.hasTones
                ? () => _pickTone(item)
                : null,
          );

          Widget grid(List<EmojiItem> list) => SliverGrid(
            gridDelegate: delegate,
            delegate: SliverChildBuilderDelegate(
              (context, i) =>
                  cell(list[i], list[i].withTone(tones[list[i].emoji] ?? 0)),
              childCount: list.length,
            ),
          );

          if (query.isNotEmpty) {
            final found = data.search(query);
            if (found.isEmpty) {
              return const Center(
                child: Text('No emoji found', style: AppText.readable),
              );
            }
            return CustomScrollView(
              key: const ValueKey('emoji-results'),
              slivers: [grid(found)],
            );
          }

          // Section offsets, so a tab can jump and the scroll can pick a tab.
          int rows(int n) => (n / cols).ceil();
          final hasRecents = used.isNotEmpty;
          final offsets = <double>[];
          var y = hasRecents
              ? EmojiMetrics.header + rows(used.length) * EmojiMetrics.cell
              : 0.0;
          if (hasRecents) offsets.add(0);
          for (var t = 0; t < EmojiData.tabs.length; t++) {
            offsets.add(y);
            y +=
                EmojiMetrics.header +
                rows(data.inTab(t).length) * EmojiMetrics.cell;
          }
          _offsets = offsets;

          final view = CustomScrollView(
            key: const ValueKey('emoji-sections'),
            controller: _scroll,
            slivers: [
              if (hasRecents) ...[
                _Header('Recent', palette),
                SliverGrid(
                  gridDelegate: delegate,
                  delegate: SliverChildBuilderDelegate(
                    (context, i) =>
                        cell(data.itemOf(used[i].emoji), used[i].emoji),
                    childCount: used.length,
                  ),
                ),
              ],
              for (var t = 0; t < EmojiData.tabs.length; t++) ...[
                _Header(EmojiData.tabs[t], palette),
                grid(data.inTab(t)),
              ],
            ],
          );
          if (widget.isCompact) return view;
          return Column(
            children: [
              _Tabs(
                selected: _tab,
                palette: palette,
                hasRecents: hasRecents,
                onTab: _jumpTo,
              ),
              Expanded(child: view),
            ],
          );
        },
      );
    });
  }
}

class _Header extends StatelessWidget {
  const _Header(this.title, this.palette);

  final String title;
  final ChatPalette palette;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: SizedBox(
      height: EmojiMetrics.header,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sm,
          AppSpacing.xs,
          AppSpacing.sm,
          0,
        ),
        child: Semantics(
          header: true,
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption.copyWith(color: palette.onSoft),
          ),
        ),
      ),
    ),
  );
}

class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.selected,
    required this.palette,
    required this.hasRecents,
    required this.onTab,
  });

  final RxInt selected;
  final ChatPalette palette;

  /// The first tab is Recent only when there is something to show in it.
  final bool hasRecents;
  final ValueChanged<int> onTab;

  static const _icons = [
    Icons.access_time,
    Icons.emoji_emotions_outlined,
    Icons.pets_outlined,
    Icons.fastfood_outlined,
    Icons.sports_soccer_outlined,
    Icons.directions_car_outlined,
    Icons.lightbulb_outline,
    Icons.emoji_symbols_outlined,
    Icons.flag_outlined,
  ];

  @override
  Widget build(BuildContext context) => SizedBox(
    height: EmojiMetrics.tabRow,
    child: ListView.builder(
      scrollDirection: Axis.horizontal,
      itemCount: hasRecents ? _icons.length : _icons.length - 1,
      itemBuilder: (context, i) {
        final slot = hasRecents ? i : i + 1;
        final name = slot == 0 ? 'Recent' : EmojiData.tabs[slot - 1];
        return Obx(() {
          final isOn = selected.value == i;
          return Semantics(
            button: true,
            selected: isOn,
            label: name,
            excludeSemantics: true,
            child: Tooltip(
              message: name,
              excludeFromSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTab(i),
                child: SizedBox(
                  width: EmojiMetrics.cell,
                  height: EmojiMetrics.tabRow,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        _icons[slot],
                        size: 22,
                        color: isOn ? palette.accent : AppColors.muted,
                      ),
                      if (isOn)
                        Positioned(
                          left: AppSpacing.xs,
                          right: AppSpacing.xs,
                          bottom: 0,
                          child: Container(height: 2, color: palette.accent),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        });
      },
    ),
  );
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.emoji,
    required this.label,
    required this.isMine,
    required this.onTap,
    this.onLongPress,
  });

  final String emoji;
  final String label;
  final bool isMine;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: isMine,
    label: label,
    onTap: onTap,
    onLongPress: onLongPress,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: isMine ? ChatPalette.of(context).soft : null,
            shape: BoxShape.circle,
          ),
          child: SizedBox.square(
            dimension: EmojiMetrics.cell - AppSpacing.xxs,
            child: Center(
              child: Text(
                emoji,
                textScaler: MediaQuery.textScalerOf(
                  context,
                ).clamp(maxScaleFactor: 1.2),
                style: const TextStyle(
                  fontSize: EmojiMetrics.glyph,
                  height: 1.2,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Backspace: one tap deletes one character, a long press repeats.
class _BackspaceKey extends StatefulWidget {
  const _BackspaceKey({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_BackspaceKey> createState() => _BackspaceKeyState();
}

class _BackspaceKeyState extends State<_BackspaceKey> {
  Timer? _repeat;

  void _start() {
    widget.onTap();
    _repeat?.cancel();
    _repeat = Timer.periodic(
      const Duration(milliseconds: 70),
      (_) => widget.onTap(),
    );
  }

  void _stop() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Delete',
    onTap: widget.onTap,
    excludeSemantics: true,
    child: Tooltip(
      message: 'Delete',
      excludeFromSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onLongPressStart: (_) => _start(),
        onLongPressEnd: (_) => _stop(),
        onLongPressCancel: _stop,
        child: const SizedBox(
          width: EmojiMetrics.cell,
          height: EmojiMetrics.cell,
          child: Center(
            child: Icon(
              Icons.backspace_outlined,
              size: 22,
              color: AppColors.muted,
            ),
          ),
        ),
      ),
    ),
  );
}

/// The default and the five skin tones of one emoji; pops with the tone
/// (0 is the default).
class _TonePicker extends StatelessWidget {
  const _TonePicker({required this.item});

  final EmojiItem item;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      bottom: AppSpacing.md + MediaQuery.paddingOf(context).bottom,
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        for (var tone = 0; tone <= 5; tone++)
          Expanded(
            child: _Cell(
              emoji: item.withTone(tone),
              label: tone == 0 ? item.label : '${item.label}, tone $tone',
              isMine: false,
              onTap: () => Navigator.of(context).pop(tone),
            ),
          ),
      ],
    ),
  );
}
