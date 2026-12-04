import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import '../inbox_approvals_controller.dart';
import '../inbox_tour_demo.dart';
import '../models/approval_pane.dart';
import '../models/inbox_card_rows.dart';
import '../models/approval_rules.dart';
import 'approval_action_bar.dart';
import 'approval_answer_sheet.dart';
import 'inbox_card_frame.dart';

/// The colours of each state, from the theme's tones (never a hex here).
AppTone approvalToneOf(Approval a) => approvalStatusOf(a).tone;

/// The icon of a kind, shown when the sender has no picture.
IconData approvalIconOf(Approval a) => switch (a.type) {
  'onboarding' => Icons.person_add_alt_1_outlined,
  'membership' || 'associate' => Icons.people_outline,
  'handover' => Icons.swap_horiz,
  'group_invite' => Icons.group_add_outlined,
  'host_transfer' => Icons.sync_alt,
  'submission' => Icons.fact_check_outlined,
  _ => Icons.mail_outline,
};

/// Where a request stands, as the status circle of its card.
InboxCardStatus approvalStatusOf(Approval a) =>
    switch (ApprovalPane.stateOf(a)) {
      ApprovalState.pending =>
        ApprovalPane.isWaitingForMe(a)
            ? InboxCardStatus.pending
            : InboxCardStatus.waiting,
      ApprovalState.approved => InboxCardStatus.completed,
      ApprovalState.rejected =>
        a.isReturned ? InboxCardStatus.returned : InboxCardStatus.rejected,
      ApprovalState.other => InboxCardStatus.closed,
    };

/// One request of the Approvals pane or the Inbox list, as a card
/// (`InboxCardFrame`): the sender's picture (or the kind's icon), the title,
/// the sender's name, `#id`, date and time; the status circle; rows with an
/// icon and "Show more"; the answer buttons at the foot. Only the buttons the
/// server lets the person use (`canRespond`) show.
///
/// Tapping the card opens it: the rows past "Show more" grow in and the three
/// round buttons become labelled pills (a card with no hidden rows only does
/// the buttons; a card with no buttons only the rows); a second tap closes
/// it. "Show more" / "Show less" is the same switch. The state is the
/// controller's, per request, so a refresh does not close it.
class ApprovalCard extends StatelessWidget {
  const ApprovalCard({
    super.key,
    required this.controller,
    required this.request,
    this.sample,
  });

  final InboxApprovals controller;
  final Approval request;

  /// The first-run tour's sample: the buttons answer nothing and the card's
  /// open state is the sample's own.
  final InboxTourDemo? sample;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final a = request;
    final demo = sample;
    final actions = ApprovalRules.actionsFor(a);
    final key = 'a${a.id}';
    final word = ApprovalPane.statusWord(a);
    final rows = [
      for (final (n, v) in ApprovalPane.detailRows(a)) InboxCardRow.plain(n, v),
    ];
    final canToggle =
        rows.length > InboxCardFrame.maxRows || actions.isNotEmpty;
    return Obx(
      () => ApprovalCardView(
        request: a,
        name: c.whoLabelOf(a),
        picture: c.pictureOf(a),
        actions: actions,
        word: word,
        rows: rows,
        isOpen: demo?.isOpen(key) ?? c.isExpanded(key),
        canToggle: canToggle,
        isSample: demo != null,
        isBusy: c.busy.contains(a.id),
        busyAction: c.busyAction.value,
        onAnswer: (action) {
          if (demo != null) return;
          ApprovalAnswerSheet.show(context, c, a, action);
        },
        onToggle: () {
          HapticFeedback.selectionClick();
          demo != null ? demo.toggle(key) : c.toggleExpanded(key);
        },
      ),
    );
  }
}

/// One request as a card, with no controller: the Inbox (`ApprovalCard`) and a
/// direct chat (`ChatApprovalCard`) both draw it. Owns the one animation of a
/// card (a critically damped spring, settled in about half a second): the
/// buttons' morph and the hidden rows follow it. Opens at once, with no
/// motion, when the card is built already open or the person asked the system
/// for less motion.
class ApprovalCardView extends StatefulWidget {
  const ApprovalCardView({
    super.key,
    required this.request,
    required this.name,
    required this.picture,
    required this.actions,
    required this.word,
    required this.rows,
    required this.isOpen,
    required this.canToggle,
    required this.onToggle,
    required this.onAnswer,
    this.isSample = false,
    this.isBusy = false,
    this.busyAction,
    this.bubbleShape,
    this.bubbleGutter = EdgeInsetsDirectional.zero,
    this.title,
  });

  final Approval request;

  /// A title of the card's own place (a chat, My Work Space); null keeps the
  /// Inbox's.
  final String? title;

  /// The sender's name and picture (null: the kind's icon).
  final String name;
  final String? picture;
  final List<ApprovalAction> actions;
  final String word;
  final List<InboxCardRow> rows;
  final bool isOpen;
  final bool canToggle;
  final bool isSample;
  final VoidCallback onToggle;
  final void Function(ApprovalAction action) onAnswer;
  final bool isBusy;
  final ApprovalAction? busyAction;

  /// In a chat: the bubble path, tail and border, and the tail's room.
  final ShapeBorder? bubbleShape;
  final EdgeInsetsGeometry bubbleGutter;

  @override
  State<ApprovalCardView> createState() => _ApprovalCardViewState();
}

class _ApprovalCardViewState extends State<ApprovalCardView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim =
      AnimationController(vsync: this, value: widget.isOpen ? 1 : 0)
        ..addListener(_follow)
        ..addStatusListener(_settle);
  bool _isFollowQueued = false;

  @override
  void didUpdateWidget(ApprovalCardView old) {
    super.didUpdateWidget(old);
    if (old.isOpen == widget.isOpen) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _anim.stop();
      _anim.value = widget.isOpen ? 1 : 0;
      if (widget.isOpen) _queueReveal();
      return;
    }
    // One critically damped spring (no overshoot) both ways; a tap in the
    // middle of a run starts from the current value and speed.
    _anim.animateWith(
      SpringSimulation(
        AppSpring.approval,
        _anim.value,
        widget.isOpen ? 1 : 0,
        _anim.velocity,
      ),
    );
  }

  /// The spring stops within a thousandth of its target; this lands exactly.
  void _settle(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _anim.value = widget.isOpen ? 1 : 0;
  }

  /// While the card opens, keeps its bottom in view on every frame of the same
  /// run, so the scroll moves with the growth instead of after it.
  void _follow() {
    if (!widget.isOpen || !_anim.isAnimating) return;
    _queueReveal();
  }

  void _queueReveal() {
    if (_isFollowQueued || widget.isSample) return;
    _isFollowQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _isFollowQueued = false;
      if (!mounted || !widget.isOpen) return;
      if (Scrollable.maybeOf(context) == null) return;
      Scrollable.ensureVisible(
        context,
        duration: Duration.zero,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final a = w.request;
    return RepaintBoundary(
      child: InboxCardFrame(
        leading: _Face(request: a, name: w.name, picture: w.picture),
        title: w.title ?? ApprovalPane.titleOf(a),
        name: w.name,
        idText: '#${a.id}',
        ts: a.createdTs,
        status: approvalStatusOf(a),
        statusLabel: w.word,
        strip: '',
        hasFooterDivider: false,
        rows: w.rows,
        isExpanded: w.isOpen,
        onToggle: w.onToggle,
        onTap: w.canToggle ? w.onToggle : null,
        expansion: _anim,
        bubbleShape: w.bubbleShape,
        bubbleGutter: w.bubbleGutter,
        footer: w.word.isEmpty && w.actions.isEmpty
            ? null
            : _Foot(
                request: a,
                actions: w.actions,
                word: w.word,
                expansion: _anim,
                isBusy: w.isBusy,
                busyAction: w.busyAction,
                onAnswer: w.onAnswer,
              ),
      ),
    );
  }
}

class _Face extends StatelessWidget {
  const _Face({
    required this.request,
    required this.name,
    required this.picture,
  });

  final Approval request;
  final String name;
  final String? picture;

  @override
  Widget build(BuildContext context) {
    final p = picture;
    if (p == null) return _icon();
    return AppAvatar(name: name, size: AppSpacing.inboxFaceSize, picture: p);
  }

  /// A form request wears its form's icon and colour; the status circle
  /// still says where it stands.
  Widget _icon() {
    final form = request.type == 'submission' && request.formId.isNotEmpty
        ? FormIcons.of(id: request.formId, caption: request.caption)
        : null;
    final tone = form?.tone ?? approvalStatusOf(request).tone;
    return Container(
      width: AppSpacing.inboxFaceSize,
      height: AppSpacing.inboxFaceSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: tone.tint,
        border: Border.all(color: tone.tintStrong),
      ),
      child: Icon(
        form?.icon ?? approvalIconOf(request),
        size: AppSpacing.inboxFaceSize / 2,
        color: tone.strong,
      ),
    );
  }
}

/// The foot of a card: the answer buttons next to the status chip
/// ([ApprovalActionBar]) while the person can answer, the result strip once
/// they cannot. The two swap with a short fade.
class _Foot extends StatelessWidget {
  const _Foot({
    required this.request,
    required this.actions,
    required this.word,
    required this.expansion,
    required this.isBusy,
    required this.busyAction,
    required this.onAnswer,
  });

  final Approval request;
  final List<ApprovalAction> actions;
  final String word;
  final Animation<double> expansion;
  final bool isBusy;
  final ApprovalAction? busyAction;
  final void Function(ApprovalAction action) onAnswer;

  @override
  Widget build(BuildContext context) {
    final status = approvalStatusOf(request);
    return AnimatedSwitcher(
      duration: AppDurations.fast,
      child: actions.isEmpty
          ? InboxStatusStrip(
              key: ValueKey('strip-${request.id}'),
              status: status,
              text: word,
            )
          : ApprovalActionBar(
              key: ValueKey('bar-${request.id}'),
              actions: actions,
              status: status,
              text: word,
              expansion: expansion,
              isBusy: isBusy,
              busyAction: busyAction,
              onTap: onAnswer,
            ),
    );
  }
}

/// Wraps a card so that, once answered and no longer in the list, it slides
/// out (size and opacity) before the list is read again.
class ApprovalSlot extends StatelessWidget {
  const ApprovalSlot({
    super.key,
    required this.controller,
    required this.request,
    this.isLeavingNow,
  });

  final InboxApprovals controller;
  final Approval request;

  /// Says whether the card has left the list it is drawn in (the Inbox list
  /// has its own rules); the pane's own filter when null.
  final bool Function()? isLeavingNow;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final isLeaving = isLeavingNow?.call() ?? controller.isLeaving(request);
      return AnimatedSize(
        duration: AppDurations.fast,
        curve: AppCurves.out,
        alignment: Alignment.topCenter,
        child: isLeaving
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: ApprovalCard(controller: controller, request: request),
              ),
      );
    });
  }
}
