import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import '../models/ticket_action_style.dart';
import 'record_status_block.dart';

/// What a record card shows under its fields, in a chat and in the Work
/// Space: where the record stands (status, who it is with, completion, the
/// last update) and one button per action the server returned and enabled.
/// It follows one record's live state, so only this card rebuilds when that
/// record changes.
///
/// Drawing never reads anything: while the card is on screen it tells the
/// repository's queue so ([TicketRepository.loadActions]) and the bar fades in
/// when the answer arrives. A card that is no record is not built with this.
class RecordCardActions extends StatelessWidget {
  const RecordCardActions({
    super.key,
    required this.recordId,
    required this.tickets,
    required this.onAction,
    this.summary,
  });

  final int recordId;
  final TicketRepository tickets;

  /// The `record` object the card came with; null when it had none (the
  /// record is then unknown and asked for with `records.summary`).
  final RecordSummary? summary;

  /// A button was tapped: [actionId] is `send` or `status`.
  final void Function(BuildContext context, String actionId) onAction;

  @override
  Widget build(BuildContext context) {
    return RecordOnScreen(
      recordId: recordId,
      tickets: tickets,
      summary: summary,
      child: Obx(
        () => RecordCardActionsBody(
          live: tickets.liveOf(recordId).value,
          actions: tickets.itemsOf(recordId),
          onTap: (id) => onAction(context, id),
        ),
      ),
    );
  }
}

/// The drawn part of [RecordCardActions]: the status block and the action
/// bar from what they are given, with no repository. The studio uses it too.
class RecordCardActionsBody extends StatelessWidget {
  const RecordCardActionsBody({
    super.key,
    required this.live,
    required this.actions,
    required this.onTap,
    this.now,
  });

  final RecordLive live;
  final List<RecordActionItem> actions;
  final void Function(String actionId) onTap;

  /// The clock the status block's "when" is shown against; null is the
  /// phone's clock (tests and the screenshot studio fix it).
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final footer =
        AppFormCardScope.maybeOf(context)?.footer ?? const SizedBox.shrink();
    if (actions.isEmpty && live.isKnown && !live.isShown) return footer;
    return AppFormCardActionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RecordStatusBlock(live: live, now: now),
          _Appear(
            child: actions.isEmpty
                ? null
                : AppActionBar(
                    inset: AppFormCardActionArea.inset,
                    items: actionItemsOf(actions),
                    onTap: (item) => onTap(item.id),
                  ),
          ),
          if (actions.isEmpty) footer,
        ],
      ),
    );
  }
}

/// Tells the queue this record's card is on screen while it is built and its
/// screen is the one in front (a covered screen has its tickers off).
class RecordOnScreen extends StatefulWidget {
  const RecordOnScreen({
    super.key,
    required this.recordId,
    required this.tickets,
    required this.child,
    this.summary,
  });

  final int recordId;
  final TicketRepository tickets;
  final RecordSummary? summary;
  final Widget child;

  @override
  State<RecordOnScreen> createState() => _RecordOnScreenState();
}

class _RecordOnScreenState extends State<RecordOnScreen> {
  bool _isShown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _set(TickerMode.of(context));
  }

  @override
  void didUpdateWidget(RecordOnScreen old) {
    super.didUpdateWidget(old);
    if (old.recordId != widget.recordId) {
      if (_isShown) old.tickets.releaseActions([old.recordId]);
      _isShown = false;
      _set(TickerMode.of(context));
    }
  }

  // Deferred out of the build that mounts the card: the queue may change
  // observables.
  void _set(bool isOn) {
    if (isOn == _isShown) return;
    _isShown = isOn;
    final id = widget.recordId;
    final tickets = widget.tickets;
    if (isOn) {
      scheduleMicrotask(() {
        if (!mounted || !_isShown) return;
        tickets.showSummary(id, widget.summary);
        tickets.loadActions([id]);
      });
    } else {
      tickets.releaseActions([id]);
    }
  }

  @override
  void dispose() {
    if (_isShown) widget.tickets.releaseActions([widget.recordId]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The bar grows in and fades in (150 ms) when it first has something to
/// show, so the card does not jump.
class _Appear extends StatelessWidget {
  const _Appear({required this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: AppDurations.reduced,
      curve: AppCurves.out,
      alignment: Alignment.topCenter,
      child: child == null
          ? const SizedBox(width: double.infinity)
          : TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: AppDurations.reduced,
              curve: AppCurves.out,
              builder: (context, t, child) => Opacity(opacity: t, child: child),
              child: child,
            ),
    );
  }
}
