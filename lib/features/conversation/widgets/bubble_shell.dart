import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'bubble_shape.dart';

/// Where the time and ticks sit in a bubble.
enum BubbleFooterPlacement {
  /// At the bottom end, on the last line of the text when there is room, else
  /// on a line of its own. The content leaves the room with the reserve widget
  /// it is given.
  inline,

  /// On a line of its own under the content.
  below,

  /// A small translucent chip over the bottom end of a picture that has no
  /// caption.
  overlay,

  /// On the content's own last line: the content fills its start and leaves
  /// the end free (a voice message's length sits beside the time).
  shared,

  /// No footer.
  none,
}

/// What the footer of a bubble shows: the time (with "edited"), the small
/// pinned and saved marks, and on mine the status mark.
class BubbleFooterSpec {
  const BubbleFooterSpec({
    required this.timeLabel,
    this.mark,
    this.isPinned = false,
    this.isSaved = false,
  });

  final String timeLabel;

  /// The status mark of my own message; null on a received one.
  final Widget? mark;
  final bool isPinned;
  final bool isSaved;
}

/// The footer row: the same everywhere, bottom end of the bubble. There is no
/// lock here: encryption shows in the header and in the notice at the top.
class BubbleFooter extends StatelessWidget {
  const BubbleFooter({
    super.key,
    required this.spec,
    required this.isMine,
    this.isChip = false,
    this.isWaiting = false,
  });

  final BubbleFooterSpec spec;
  final bool isMine;

  /// Drawn as a translucent chip (over a picture).
  final bool isChip;

  /// On the translucent "waiting" bubble: the time uses the waiting meta
  /// colour, which is fitted to that background.
  final bool isWaiting;

  static const _gap = AppSpacing.xxs;

  /// The time's style, the one every bubble uses.
  static TextStyle styleOf(BuildContext context, Color color) =>
      AppText.chatTime.copyWith(color: color);

  /// The height of the footer line at the current text scale.
  static double heightOf(BuildContext context) => MediaQuery.textScalerOf(
    context,
  ).scale((AppText.chatTime.fontSize ?? 11) * (AppText.chatTime.height ?? 1.4));

  /// How wide the footer is, so a line of text can leave room for it.
  static double widthOf(BuildContext context, BubbleFooterSpec spec) {
    final painter = TextPainter(
      text: TextSpan(text: spec.timeLabel, style: AppText.chatTime),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final icons = (spec.isPinned ? 1 : 0) + (spec.isSaved ? 1 : 0);
    final width =
        painter.width +
        icons * (AppSpacing.statusIcon + _gap) +
        (spec.mark == null ? 0 : _gap + AppSpacing.statusIcon);
    painter.dispose();
    return width.ceilToDouble() + AppSpacing.xs;
  }

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    final color = isChip
        ? p.onMediaChip
        : isWaiting
        ? p.waitingMeta
        : p.metaFor(isMine: isMine);
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (spec.isPinned) ...[
          Icon(
            Icons.push_pin_outlined,
            size: AppSpacing.statusIcon,
            color: color,
            semanticLabel: 'Pinned',
          ),
          const SizedBox(width: _gap),
        ],
        if (spec.isSaved) ...[
          Icon(
            Icons.bookmark,
            size: AppSpacing.statusIcon,
            color: isChip || isMine ? color : p.accent,
            semanticLabel: 'Saved',
          ),
          const SizedBox(width: _gap),
        ],
        Text(spec.timeLabel, style: styleOf(context, color)),
        if (spec.mark != null) ...[const SizedBox(width: _gap), spec.mark!],
      ],
    );
    if (!isChip) return row;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.mediaChipFill,
        borderRadius: AppRadius.pillAll,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: 1,
        ),
        child: row,
      ),
    );
  }
}

/// The one shell of every chat bubble, whatever it holds: the same radius,
/// padding, widest share, footer, tail and colours. Bubble and tail are one
/// path ([BubbleShape]); the gutter for the tail is reserved on every bubble.
/// The tap and the long press use the body of the bubble.
class ChatBubbleShell extends StatelessWidget {
  const ChatBubbleShell({
    super.key,
    required this.isMine,
    required this.hasTail,
    required this.contentBuilder,
    this.footer,
    this.placement = BubbleFooterPlacement.inline,
    this.isHighlighted = false,
    this.isWaiting = false,
    this.onTap,
    this.onLongPress,
  });

  final bool isMine;
  final bool hasTail;

  /// The content. [reserve] is a blank box the size of the footer to place at
  /// the end of the last line of text (inline), or null.
  final Widget Function(BuildContext context, Widget? reserve) contentBuilder;
  final BubbleFooterSpec? footer;
  final BubbleFooterPlacement placement;
  final bool isHighlighted;

  /// The slim translucent "waiting" bubble: wraps to its content.
  final bool isWaiting;

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// The widest a bubble is, of the width it may use.
  static double maxWidthOf(double available) =>
      available * AppSpacing.chatBubbleMaxFraction;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final isTailOnRight = isMine != isRtl;
    final spec = footer;
    final where = spec == null ? BubbleFooterPlacement.none : placement;
    final fill = isWaiting
        ? p.waitingFill
        : isHighlighted
        ? (isMine ? p.outgoingFlash : p.softStrong)
        : p.fillFor(isMine: isMine);
    final border = isMine
        ? null
        : isWaiting
        ? p.waitingBorder
        : p.edgeFor(isMine: false);
    const gutter = AppSpacing.bubbleTailWidth;
    const padX = AppSpacing.chatBubblePadX;
    final padding = EdgeInsets.fromLTRB(
      isTailOnRight ? padX : padX + gutter,
      AppSpacing.chatBubblePadY,
      isTailOnRight ? padX + gutter : padX,
      AppSpacing.chatBubblePadY,
    );
    final reserve = switch (where) {
      BubbleFooterPlacement.inline => SizedBox(
        width: BubbleFooter.widthOf(context, spec!),
        height: BubbleFooter.heightOf(context),
      ),
      BubbleFooterPlacement.below => SizedBox(
        height: BubbleFooter.heightOf(context),
      ),
      _ => null,
    };
    final content = contentBuilder(
      context,
      where == BubbleFooterPlacement.inline ? reserve : null,
    );
    final Widget inner = switch (where) {
      BubbleFooterPlacement.none => content,
      BubbleFooterPlacement.inline || BubbleFooterPlacement.shared => Stack(
        children: [
          content,
          PositionedDirectional(
            end: 0,
            bottom: 0,
            child: BubbleFooter(
              spec: spec!,
              isMine: isMine,
              isWaiting: isWaiting,
            ),
          ),
        ],
      ),
      BubbleFooterPlacement.below => Stack(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [content, reserve!],
          ),
          PositionedDirectional(
            end: 0,
            bottom: 0,
            child: BubbleFooter(
              spec: spec!,
              isMine: isMine,
              isWaiting: isWaiting,
            ),
          ),
        ],
      ),
      BubbleFooterPlacement.overlay => Stack(
        children: [
          content,
          PositionedDirectional(
            end: AppSpacing.xs,
            bottom: AppSpacing.xs,
            child: BubbleFooter(spec: spec!, isMine: isMine, isChip: true),
          ),
        ],
      ),
    };
    return ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: isWaiting ? gutter : AppSpacing.chatBubbleMinWidth,
      ),
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: RepaintBoundary(
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(begin: fill, end: fill),
            duration: AppDurations.fast,
            builder: (context, color, child) => DecoratedBox(
              key: const ValueKey('bubble-shell'),
              decoration: ShapeDecoration(
                color: color,
                shape: BubbleShape(
                  hasTail: hasTail,
                  isTailOnRight: isTailOnRight,
                  borderColor: border,
                ),
              ),
              child: child,
            ),
            child: Padding(
              padding: padding,
              child: DefaultTextStyle.merge(
                style: TextStyle(color: p.textFor(isMine: isMine)),
                child: inner,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
