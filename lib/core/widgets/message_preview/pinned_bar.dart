import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import '../app_button.dart';
import 'preview_tile.dart';

/// The slim card of pinned messages under a chat's header. It shows one pin:
/// a tap shows that message in the thread and moves on to the next one
/// ([index] is the shown one). Small bars at the start mark the position when
/// there are several, and the button at the end opens the list; with a single
/// pin it unpins. Nothing is drawn when nothing is pinned.
class PinnedBar extends StatelessWidget {
  const PinnedBar({
    super.key,
    required this.pins,
    required this.index,
    required this.onTap,
    required this.onOpenList,
    this.onUnpin,
    this.imageOf,
  });

  /// Newest pin first.
  final List<PinnedEntry> pins;
  final int index;
  final VoidCallback onTap;
  final VoidCallback onOpenList;

  /// Null when I may not unpin.
  final void Function(String msgId)? onUnpin;
  final ImageProvider? Function(PinnedEntry pin)? imageOf;

  @override
  Widget build(BuildContext context) {
    final isReduced = MediaQuery.disableAnimationsOf(context);
    final length = isReduced ? Duration.zero : AppDurations.fast;
    return AnimatedSize(
      duration: length,
      curve: AppCurves.out,
      alignment: Alignment.topCenter,
      child: pins.isEmpty
          ? const SizedBox(width: double.infinity)
          : _card(context, length),
    );
  }

  Widget _card(BuildContext context, Duration length) {
    final p = ChatPalette.of(context);
    final at = index.clamp(0, pins.length - 1);
    final pin = pins[at];
    final isMany = pins.length > 1;
    final header = pin.pinnedBy.isEmpty
        ? AppTexts.pinnedTitle
        : AppTexts.pinnedBy(pin.pinnedBy);
    return Padding(
      key: const ValueKey('pinned-bar'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.chatSidePad,
        AppSpacing.xs,
        AppSpacing.chatSidePad,
        0,
      ),
      child: Material(
        color: p.soft,
        borderRadius: BorderRadius.circular(AppRadius.md),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                label: [
                  header,
                  if (isMany) AppTexts.pinPosition(at + 1, pins.length),
                  pin.preview.title,
                  ?pin.preview.detail,
                ].join(', '),
                hint: AppTexts.showInChat,
                onTap: onTap,
                excludeSemantics: true,
                child: InkWell(
                  key: const ValueKey('pinned-jump'),
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                      vertical: AppSpacing.xs,
                    ),
                    child: Row(
                      children: [
                        if (isMany) ...[
                          _Bars(count: pins.length, index: at),
                          const SizedBox(width: AppSpacing.xs),
                        ],
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: length,
                            layoutBuilder: (current, previous) => Stack(
                              alignment: AlignmentDirectional.centerStart,
                              children: [...previous, ?current],
                            ),
                            child: _content(context, pin, header, at, isMany),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (isMany)
              AppButton.icon(
                key: const ValueKey('pinned-open-list'),
                icon: Icons.format_list_bulleted,
                semanticLabel: AppTexts.showPinned,
                onPressed: onOpenList,
              )
            else if (onUnpin != null)
              AppButton.icon(
                key: const ValueKey('pinned-unpin'),
                icon: Icons.close,
                semanticLabel: AppTexts.unpinAction,
                onPressed: () => onUnpin!(pin.msgId),
              ),
          ],
        ),
      ),
    );
  }

  Widget _content(
    BuildContext context,
    PinnedEntry pin,
    String header,
    int at,
    bool isMany,
  ) {
    final p = ChatPalette.of(context);
    return Row(
      key: ValueKey('pin-${pin.msgId}'),
      children: [
        PreviewTile(preview: pin.preview, image: imageOf?.call(pin)),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.push_pin,
                    size: AppSpacing.voiceBadgeIcon,
                    color: p.strong,
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  Expanded(
                    child: Text(
                      header,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.label.copyWith(color: p.strong),
                    ),
                  ),
                  if (isMany) ...[
                    const SizedBox(width: AppSpacing.xxs),
                    Text(
                      '${at + 1}/${pins.length}',
                      key: const ValueKey('pinned-count'),
                      style: AppText.label.copyWith(color: p.strong),
                    ),
                  ],
                ],
              ),
              PreviewLine(preview: pin.preview),
            ],
          ),
        ),
      ],
    );
  }
}

/// A stack of short bars, the shown pin's one filled. At most a few are drawn;
/// the window follows the shown one.
class _Bars extends StatelessWidget {
  const _Bars({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    const most = AppSpacing.pinBarsShown;
    final shown = count < most ? count : most;
    final first = count <= most ? 0 : (index - most + 1).clamp(0, count - most);
    final each =
        (AppSpacing.pinBarHeight - AppSpacing.pinBarGap * (shown - 1)) / shown;
    return ExcludeSemantics(
      child: Column(
        key: const ValueKey('pinned-bars'),
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < shown; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.pinBarGap),
            Container(
              key: ValueKey(
                first + i == index ? 'pin-bar-current' : 'pin-bar-$i',
              ),
              width: AppSpacing.pinBar,
              height: each,
              decoration: BoxDecoration(
                color: first + i == index
                    ? p.accent
                    : p.accent.withValues(alpha: 0.28),
                borderRadius: AppRadius.pillAll,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
