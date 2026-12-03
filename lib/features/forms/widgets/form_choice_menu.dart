import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import 'package:connectum/core/log/log.dart';
import 'form_field_shell.dart';

/// Wraps a field box and opens a list's choices as a compact menu anchored
/// under it (or over it when there is no room below). One or several choices.
class FormChoiceMenu extends StatefulWidget {
  const FormChoiceMenu({
    super.key,
    required this.choices,
    required this.selected,
    required this.isMulti,
    required this.onDone,
    required this.builder,
    this.search,
    this.onChosen,
    this.dotOf,
  });

  static const searchFrom = 8;

  final List<FormChoice> choices;
  final List<String> selected;
  final bool isMulti;
  final ValueChanged<List<String>> onDone;
  final Widget Function(
    LayerLink link,
    Key boxKey,
    VoidCallback open,
    bool isOpen,
  )
  builder;

  /// Set for a list whose choices rank: the colour of each one's dot.
  final AppTone Function(String label)? dotOf;

  /// Set for a list the server cut short: typing asks the server, and more of
  /// it can be paged in.
  final Future<FieldRows> Function(String query, int offset)? search;
  final ValueChanged<FormChoice>? onChosen;

  @override
  State<FormChoiceMenu> createState() => _FormChoiceMenuState();
}

class _FormChoiceMenuState extends State<FormChoiceMenu> {
  final _link = LayerLink();
  final _boxKey = GlobalKey();
  final _picked = ValueNotifier<Set<String>>({});
  OverlayEntry? _entry;
  ModalRoute<dynamic>? _route;
  LocalHistoryEntry? _history;
  Set<String> _initial = {};
  bool _isUp = false;
  bool _isDisposing = false;

  bool get _hasSearch =>
      widget.search != null ||
      widget.choices.length > FormChoiceMenu.searchFrom;

  double get _searchExtent =>
      _hasSearch ? AppSpacing.searchHeight + AppSpacing.xs * 2 : 0;

  double get _doneExtent => widget.isMulti ? AppSpacing.minTapTarget : 0;

  double get _cap =>
      AppSpacing.menuRowHeight * AppSpacing.menuMaxRows +
      _searchExtent +
      _doneExtent +
      AppSpacing.xxs * 2;

  @override
  void didUpdateWidget(FormChoiceMenu old) {
    super.didUpdateWidget(old);
    _entry?.markNeedsBuild();
  }

  @override
  void dispose() {
    _isDisposing = true;
    _close();
    _picked.dispose();
    super.dispose();
  }

  void _open() {
    if (_entry != null) return;
    _initial = {...widget.selected};
    _picked.value = {...widget.selected};
    _isUp = false;
    _entry = OverlayEntry(builder: _buildOverlay);
    Overlay.of(context).insert(_entry!);
    _route = ModalRoute.of(context);
    _history = LocalHistoryEntry(onRemove: _remove);
    _route?.addLocalHistoryEntry(_history!);
    setState(() {});
  }

  void _close() {
    final history = _history;
    if (history != null && _route != null) {
      _route!.removeLocalHistoryEntry(history);
    }
    _remove();
  }

  void _remove() {
    final entry = _entry;
    if (entry == null) return;
    _entry = null;
    _history = null;
    entry.remove();
    entry.dispose();
    if (!_isDisposing && mounted) setState(() {});
    if (widget.isMulti &&
        !_isDisposing &&
        !setEquals(_picked.value, _initial)) {
      final listed = [
        for (final c in widget.choices)
          if (_picked.value.contains(c.value)) c.value,
      ];
      // Picked ones the list on screen has not got stay picked.
      widget.onDone([
        ...listed,
        for (final v in _picked.value)
          if (!listed.contains(v)) v,
      ]);
    }
  }

  void _pick(FormChoice c) {
    widget.onChosen?.call(c);
    if (widget.isMulti) {
      final next = {..._picked.value};
      next.contains(c.value) ? next.remove(c.value) : next.add(c.value);
      _picked.value = next;
      return;
    }
    widget.onDone([c.value]);
    _close();
  }

  Widget _buildOverlay(BuildContext overlayContext) {
    final box = _boxKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) {
      return const SizedBox.shrink();
    }
    final mq = MediaQuery.of(overlayContext);
    final top = box.localToGlobal(Offset.zero).dy;
    final bottomEdge =
        mq.size.height -
        (mq.viewInsets.bottom > mq.padding.bottom
            ? mq.viewInsets.bottom
            : mq.padding.bottom) -
        AppSpacing.menuEdge;
    final below = bottomEdge - (top + box.size.height) - AppSpacing.menuGap;
    final above =
        top - mq.padding.top - AppSpacing.menuEdge - AppSpacing.menuGap;
    final natural = _naturalHeight();
    final fits = _isUp ? above >= natural : below >= natural;
    if (!fits) _isUp = above > below;
    final room = _isUp ? above : below;
    final maxHeight = room.clamp(AppSpacing.menuRowHeight, natural).toDouble();
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _close,
            onVerticalDragStart: (_) => _close(),
            child: const SizedBox.expand(),
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          width: box.size.width,
          child: CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            targetAnchor: _isUp ? Alignment.topLeft : Alignment.bottomLeft,
            followerAnchor: _isUp ? Alignment.bottomLeft : Alignment.topLeft,
            offset: Offset(0, _isUp ? -AppSpacing.menuGap : AppSpacing.menuGap),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: _MenuPanel(
                choices: widget.choices,
                picked: _picked,
                isMulti: widget.isMulti,
                hasSearch: _hasSearch,
                maxHeight: maxHeight,
                search: widget.search,
                dotOf: widget.dotOf,
                onPick: _pick,
                onDone: _close,
              ),
            ),
          ),
        ),
      ],
    );
  }

  double _naturalHeight() {
    final rows = widget.choices.length * AppSpacing.menuRowHeight;
    final listed = _hasSearch
        ? AppSpacing.menuRowHeight * AppSpacing.menuMaxRows
        : rows;
    final h = listed + _searchExtent + _doneExtent + AppSpacing.xxs * 2;
    return h < _cap ? h : _cap;
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(_link, _boxKey, _open, _entry != null);
}

class _MenuPanel extends StatefulWidget {
  const _MenuPanel({
    required this.choices,
    required this.picked,
    required this.isMulti,
    required this.hasSearch,
    required this.maxHeight,
    required this.search,
    required this.onPick,
    required this.onDone,
    this.dotOf,
  });

  final AppTone Function(String label)? dotOf;
  final Future<FieldRows> Function(String query, int offset)? search;
  final List<FormChoice> choices;
  final ValueNotifier<Set<String>> picked;
  final bool isMulti;
  final bool hasSearch;
  final double maxHeight;
  final ValueChanged<FormChoice> onPick;
  final VoidCallback onDone;

  @override
  State<_MenuPanel> createState() => _MenuPanelState();
}

class _MenuPanelState extends State<_MenuPanel> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  var _query = '';

  /// What the server answered for [_query] and the pages after it; null while
  /// the list the field holds is shown.
  List<FormChoice>? _found;
  var _isMore = true;
  var _isAsking = false;
  String? _failure;
  Timer? _timer;
  var _run = 0;

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _type(String text) {
    final query = text.trim();
    if (widget.search == null) {
      setState(() => _query = query.toLowerCase());
      return;
    }
    if (query == _query) return;
    _timer?.cancel();
    _run++;
    setState(() {
      _query = query;
      _found = query.isEmpty ? null : const [];
      _isMore = query.isEmpty;
      _isAsking = query.isNotEmpty;
      _failure = null;
    });
    if (query.isEmpty) return;
    _timer = Timer(
      OptionsLoader.searchDelay,
      () => fireAndLog('form_choice_menu', () => _ask(const [])),
    );
  }

  /// The page after [have] for the typed text.
  Future<void> _ask(List<FormChoice> have) async {
    final run = ++_run;
    setState(() {
      _isAsking = true;
      _failure = null;
    });
    try {
      final rows = await widget.search!(_query, have.length);
      if (!mounted || run != _run) return;
      final seen = {for (final c in have) c.value};
      final added = [
        for (final c in rows.choices)
          if (!seen.contains(c.value)) c,
      ];
      setState(() {
        _found = [...have, ...added];
        _isMore = rows.isTruncated && added.isNotEmpty;
        _isAsking = false;
      });
    } on SocketCallError catch (e) {
      if (!mounted || run != _run) return;
      setState(() {
        _found = have;
        _failure = OptionsLoader.messageOf(e);
        _isAsking = false;
      });
    } on OptionsDropped {
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppDurations.fast,
      curve: AppCurves.out,
      builder: (context, t, child) => Opacity(opacity: t, child: child),
      child: Container(
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        decoration: const BoxDecoration(
          color: AppColors.white,
          borderRadius: AppRadius.controlAll,
          boxShadow: AppShadows.soft,
        ),
        child: Material(
          color: AppColors.white,
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadius.controlAll,
            side: BorderSide(color: AppColors.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.hasSearch)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  child: AppTextField(
                    controller: _search,
                    hint: 'Search',
                    minHeight: AppSpacing.searchHeight,
                    fillColor: AppColors.surface,
                    borderRadius: AppRadius.controlAll,
                    leading: const Icon(
                      Icons.search,
                      size: 18,
                      color: AppColors.muted,
                    ),
                    onChanged: _type,
                  ),
                ),
              Flexible(child: _list()),
              if (widget.isMulti) _doneRow(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list() {
    final isServer = widget.search != null;
    final base = _found ?? widget.choices;
    final shown = isServer
        ? base
        : [
            for (final c in base)
              if (_query.isEmpty || c.label.toLowerCase().contains(_query)) c,
          ];
    final tail = !isServer
        ? null
        : _isAsking
        ? _note('Searching...')
        : _failure != null
        ? _action(Icons.refresh, 'Retry', () => _ask(base), message: _failure)
        : _isMore && shown.isNotEmpty
        ? _action(Icons.expand_more, 'Load more', () => _ask(base))
        : null;
    if (shown.isEmpty) return tail ?? _note('Nothing matches.');
    return ValueListenableBuilder<Set<String>>(
      valueListenable: widget.picked,
      builder: (context, picked, _) => Scrollbar(
        controller: _scroll,
        thickness: 3,
        radius: const Radius.circular(AppRadius.pill),
        child: ListView.builder(
          controller: _scroll,
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
          itemCount: shown.length + (tail == null ? 0 : 1),
          itemBuilder: (context, i) {
            if (i == shown.length) return tail;
            final c = shown[i];
            final isOn = picked.contains(c.value);
            return InkWell(
              onTap: () => widget.onPick(c),
              child: Container(
                height: AppSpacing.menuRowHeight,
                color: isOn ? AppColors.primarySoft : null,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.controlPaddingX,
                ),
                child: Row(
                  children: [
                    if (widget.dotOf != null) ...[
                      FormDot(widget.dotOf!(c.label)),
                      const SizedBox(width: AppSpacing.xs),
                    ],
                    Expanded(
                      child: Text(
                        c.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.input.copyWith(
                          fontWeight: isOn ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (isOn)
                      const Icon(
                        Icons.check,
                        size: 18,
                        color: AppColors.primaryBright,
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _note(String text) => SizedBox(
    height: AppSpacing.menuRowHeight,
    child: Center(
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppText.readable,
      ),
    ),
  );

  Widget _action(
    IconData icon,
    String label,
    Future<void> Function() run, {
    String? message,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.controlPaddingX),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (message != null) ...[
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.error,
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
        AppCircleIconButton(
          icon: icon,
          label: label,
          onPressed: () => fireAndLog('form_choice_menu', run),
        ),
      ],
    ),
  );

  Widget _doneRow() => InkWell(
    onTap: widget.onDone,
    child: Container(
      height: AppSpacing.minTapTarget,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: const Text('Done', style: AppText.action),
    ),
  );
}
