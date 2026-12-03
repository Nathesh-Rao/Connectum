import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import '../models/approval_rules.dart';
import 'inbox_card_frame.dart';

/// The answers of an approval as one row, the same on an Inbox card, on a
/// team row and on the record screen: the "Waiting for you" status chip on
/// the left (when [status] is given) and up to three solid buttons on the
/// right, Approve, Return, Decline. Only the [actions] that apply show; none
/// draws nothing. While an answer is on its way the tapped button shows a
/// progress ring and every button waits ([isBusy], [busyAction]).
///
/// [expansion] (0 to 1) morphs the round buttons into labelled pills that fill
/// the row while the chip slides out; a card owns that controller. Null means
/// the pill form with no motion (the record screen).
class ApprovalActionBar extends StatelessWidget {
  const ApprovalActionBar({
    super.key,
    required this.actions,
    required this.onTap,
    this.isBusy = false,
    this.busyAction,
    this.status,
    this.text = '',
    this.expansion,
  });

  final List<ApprovalAction> actions;
  final void Function(ApprovalAction action) onTap;
  final bool isBusy;
  final ApprovalAction? busyAction;

  /// Whether the row has a status chip; none leaves the row to the buttons.
  final InboxCardStatus? status;
  final String text;
  final Animation<double>? expansion;

  static const _chip = 'chip';

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    final raw = expansion ?? const AlwaysStoppedAnimation<double>(1);
    // One progress value; every part below is a soft, overlapping window of
    // it, so nothing starts or stops on its own clock.
    final chipT = raw.drive(
      CurveTween(curve: const Interval(0, 0.4, curve: Curves.easeOut)),
    );
    final labelT = raw.drive(
      CurveTween(curve: const Interval(0.45, 1, curve: Curves.easeOutCubic)),
    );
    final hasChip = status != null && text.isNotEmpty;
    return RepaintBoundary(
      child: Padding(
        key: const ValueKey('approval-action-bar'),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.approvalFooterInset,
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final isSmall = box.maxWidth < AppSpacing.approvalCompactBelow;
            final hit = isSmall
                ? AppSpacing.approvalCircleSmall
                : AppSpacing.approvalHit;
            final circle = isSmall
                ? AppSpacing.approvalCircleSmall
                : AppSpacing.approvalCircle;
            final n = actions.length;
            final pillWidth = math.max(
              circle,
              (box.maxWidth - (n - 1) * AppSpacing.approvalFooterInset) / n,
            );
            return Padding(
              padding: EdgeInsets.only(
                bottom: AppSpacing.approvalFooterInset - (hit - circle) / 2,
              ),
              child: CustomMultiChildLayout(
                delegate: _BarDelegate(
                  t: raw,
                  count: n,
                  hasChip: hasChip,
                  hit: hit,
                  circle: circle,
                ),
                children: [
                  if (hasChip)
                    LayoutId(
                      id: _chip,
                      child: FadeTransition(
                        opacity: chipT.drive(Tween(begin: 1.0, end: 0.0)),
                        child: SlideTransition(
                          position: chipT.drive(
                            Tween(
                              begin: Offset.zero,
                              end: const Offset(
                                -AppSpacing.approvalChipSlide,
                                0,
                              ),
                            ),
                          ),
                          child: _StatusChip(text: text),
                        ),
                      ),
                    ),
                  for (var i = 0; i < n; i++)
                    LayoutId(
                      id: i,
                      child: ApprovalButton(
                        action: actions[i],
                        isSmall: isSmall,
                        circle: circle,
                        hit: hit,
                        pillWidth: pillWidth,
                        widthT: raw,
                        labelT: labelT,
                        isBusy: isBusy && busyAction == actions[i],
                        isDisabled: isBusy,
                        onTap: () => onTap(actions[i]),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Places the status chip at the left and the buttons from the right edge:
/// slots [circle] wide (round buttons) widen to equal pills that fill the row
/// as `t` goes from 0 to 1, always [AppSpacing.approvalFooterInset] apart.
/// Lays out on the animation only, never rebuilds.
class _BarDelegate extends MultiChildLayoutDelegate {
  _BarDelegate({
    required this.t,
    required this.count,
    required this.hasChip,
    required this.hit,
    required this.circle,
  }) : super(relayout: t);

  final Animation<double> t;
  final int count;
  final bool hasChip;
  final double hit;
  final double circle;

  static const _gap = AppSpacing.approvalFooterInset;

  @override
  Size getSize(BoxConstraints constraints) => Size(constraints.maxWidth, hit);

  @override
  void performLayout(Size size) {
    final e = t.value;
    final pill = math.max(circle, (size.width - (count - 1) * _gap) / count);
    final w = lerpDouble(circle, pill, e)!;
    var x = size.width - (count * w + (count - 1) * _gap);
    for (var i = 0; i < count; i++) {
      layoutChild(i, BoxConstraints.tightFor(width: w, height: hit));
      positionChild(i, Offset(x, 0));
      x += w + _gap;
    }
    if (hasChip && hasChild(ApprovalActionBar._chip)) {
      final roundWidth = count * circle + (count - 1) * _gap;
      final room = math.max(0.0, size.width - roundWidth - AppSpacing.xs);
      final s = layoutChild(
        ApprovalActionBar._chip,
        BoxConstraints(maxWidth: room),
      );
      positionChild(
        ApprovalActionBar._chip,
        Offset(0, (size.height - s.height) / 2),
      );
    }
  }

  @override
  bool shouldRelayout(_BarDelegate old) =>
      old.t != t ||
      old.count != count ||
      old.hasChip != hasChip ||
      old.hit != hit ||
      old.circle != circle;
}

/// "Waiting for you": a small pill in the pending violet ([InboxCardStatus.pending]), with an hourglass.
class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    const tone = AppTones.violet;
    return Semantics(
      container: true,
      label: text,
      excludeSemantics: true,
      child: DecoratedBox(
        key: const ValueKey('approval-status-chip'),
        decoration: BoxDecoration(
          color: tone.tint,
          borderRadius: AppRadius.pillAll,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs + 2,
            vertical: AppSpacing.xxs + 1,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.hourglass_top_rounded,
                size: AppSpacing.inboxMetaIcon + 2,
                color: tone.strong,
              ),
              const SizedBox(width: AppSpacing.xxs + 1),
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.readableStrong.copyWith(color: tone.strong),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One answer button, round at `widthT` 0 and a labelled pill at 1: a solid
/// shape of [circle] height in a [hit] tall slot whose width the bar lays out.
/// The content is laid out once at the pill's width and clipped by the shape,
/// so the text is never measured again while the width moves; the icon glides
/// from the middle to the left of the label, which fades in at the end. The
/// icon is white, with a tooltip and a screen reader label.
class ApprovalButton extends StatefulWidget {
  const ApprovalButton({
    super.key,
    required this.action,
    required this.onTap,
    required this.widthT,
    required this.labelT,
    required this.pillWidth,
    required this.circle,
    required this.hit,
    this.isSmall = false,
    this.isBusy = false,
    this.isDisabled = false,
  });

  final ApprovalAction action;
  final VoidCallback onTap;
  final Animation<double> widthT;
  final Animation<double> labelT;
  final double pillWidth;
  final double circle;
  final double hit;
  final bool isSmall;

  /// This button's answer is on its way: it shows a ring.
  final bool isBusy;

  /// Nothing can be pressed (an answer is on its way).
  final bool isDisabled;

  static AppTone toneOf(ApprovalAction a) => switch (a) {
    ApprovalAction.accept => AppTones.approve,
    ApprovalAction.returnIt => AppTones.sendBack,
    ApprovalAction.reject => AppTones.decline,
  };

  static IconData iconOf(ApprovalAction a) => switch (a) {
    ApprovalAction.accept => Icons.check_rounded,
    ApprovalAction.returnIt => Icons.undo_rounded,
    ApprovalAction.reject => Icons.close_rounded,
  };

  @override
  State<ApprovalButton> createState() => _ApprovalButtonState();
}

class _ApprovalButtonState extends State<ApprovalButton> {
  bool _isDown = false;

  double _labelWidth(BuildContext context, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: widget.action.label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final w = painter.width;
    painter.dispose();
    return w;
  }

  void _press() {
    if (widget.isDisabled) return;
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final tone = ApprovalButton.toneOf(w.action);
    final icon = w.isSmall
        ? AppSpacing.approvalIconSmall
        : AppSpacing.approvalIcon;
    final style = AppText.readableStrong.copyWith(color: AppColors.white);
    final room =
        w.pillWidth -
        2 * AppSpacing.approvalPillPad -
        icon -
        AppSpacing.approvalPillIconGap;
    final labelWidth = math.min(
      _labelWidth(context, style),
      math.max(0.0, room),
    );
    final shift = (AppSpacing.approvalPillIconGap + labelWidth) / 2;
    final inset = (w.hit - w.circle) / 2;
    final content = OverflowBox(
      minWidth: w.pillWidth,
      maxWidth: w.pillWidth,
      minHeight: w.circle,
      maxHeight: w.circle,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.approvalPillPad,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SlideTransition(
              position: w.widthT.drive(
                Tween(begin: Offset(shift / icon, 0), end: Offset.zero),
              ),
              child: SizedBox(
                width: icon,
                height: icon,
                child: w.isBusy
                    ? const AppSpinner(
                        size: AppSpinnerSize.sm,
                        color: AppColors.white,
                      )
                    : Icon(
                        ApprovalButton.iconOf(w.action),
                        size: icon,
                        color: AppColors.white,
                      ),
              ),
            ),
            Flexible(
              child: FadeTransition(
                opacity: w.labelT,
                child: SlideTransition(
                  position: w.labelT.drive(
                    Tween(begin: const Offset(0.2, 0), end: Offset.zero),
                  ),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSpacing.approvalPillIconGap,
                    ),
                    child: Text(
                      w.action.label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: !w.isDisabled,
      label: w.action.label,
      excludeSemantics: true,
      onTap: w.isDisabled ? null : w.onTap,
      child: Tooltip(
        message: w.action.label,
        excludeFromSemantics: true,
        child: SizedBox(
          key: ValueKey('approval-${w.action.wire}'),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: inset),
            child: AnimatedScale(
              scale: _isDown ? 0.94 : 1,
              duration: AppDurations.fast,
              curve: AppCurves.out,
              child: AnimatedOpacity(
                opacity: w.isDisabled && !w.isBusy ? 0.45 : 1,
                duration: AppDurations.fast,
                child: Material(
                  color: tone.solid,
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: _press,
                    onHighlightChanged: (v) => setState(() => _isDown = v),
                    child: content,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
