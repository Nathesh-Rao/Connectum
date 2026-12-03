import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import '../forms_picker_controller.dart';
import 'form_option_tiles.dart';
import 'location_texts.dart';

const _sidePadding = EdgeInsets.symmetric(horizontal: AppSpacing.lg);

/// The forms button's sheet: one list (title, search, the forms used lately,
/// every form, the options not available on mobile) over a pinned bar with
/// the count and My Submissions.
class FormsPickerSheet extends StatelessWidget {
  const FormsPickerSheet({super.key, required this.controller});

  final FormsPickerController controller;

  static Future<void> show(
    BuildContext context,
    FormsPickerController controller,
  ) {
    controller.prepare();
    return AppBottomSheet.showPinned<void>(
      context,
      radius: AppRadius.formsSheet,
      handleWidth: AppSpacing.formsHandleWidth,
      child: FormsPickerSheet(controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return _Entrance(
      builder: (enter) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: CustomScrollView(
              shrinkWrap: true,
              slivers: [
                const SliverToBoxAdapter(child: _Header()),
                SliverToBoxAdapter(child: _Search(controller: c)),
                Obx(() => _body(context, enter)),
              ],
            ),
          ),
          Obx(() {
            if (c.viewState != AppViewState.content) {
              return const SizedBox.shrink();
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _LinkStatus(controller: c),
                _Footer(
                  count: c.shown.where(c.isAvailable).length,
                  onMySubmissions: () {
                    Navigator.of(context).pop();
                    c.openMySubmissions();
                  },
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, Animation<double> enter) {
    final c = controller;
    final state = c.viewState;
    if (state != AppViewState.content) {
      return SliverToBoxAdapter(
        child: switch (state) {
          AppViewState.loading => const _Skeleton(),
          AppViewState.error => _Message(
            icon: Icons.error_outline_rounded,
            title: FormTexts.loadFailed,
            onRetry: c.options.refresh,
          ),
          AppViewState.offline => _Message(
            icon: Icons.cloud_off_rounded,
            title: FormTexts.offline,
            message: FormTexts.offlineMessage,
            onRetry: c.options.refresh,
          ),
          _ => const _Message(
            icon: Icons.description_outlined,
            title: FormTexts.empty,
            message: FormTexts.emptyMessage,
          ),
        },
      );
    }
    final isSearching = c.query.value.trim().isNotEmpty;
    final recents = isSearching ? const <FormOption>[] : c.recentOptions;
    final shown = c.shown;
    if (shown.isEmpty) {
      return const SliverToBoxAdapter(
        child: _Message(
          icon: Icons.search_off_rounded,
          title: FormTexts.noResults,
        ),
      );
    }
    final available = [
      for (final o in shown)
        if (c.isAvailable(o)) o,
    ];
    final unavailable = [
      for (final o in shown)
        if (!c.isAvailable(o)) o,
    ];
    return SliverMainAxisGroup(
      slivers: [
        if (recents.isNotEmpty) ...[
          const SliverToBoxAdapter(child: _SectionLabel(FormTexts.recent)),
          SliverToBoxAdapter(
            child: _Entering(
              enter,
              child: _Recents(controller: c, options: recents),
            ),
          ),
        ],
        if (available.isNotEmpty) ...[
          const SliverToBoxAdapter(child: _SectionLabel(FormTexts.forms)),
          _cards(
            available,
            enter,
            (o) => FormListCard(
              label: o.caption,
              picture: c.pictureOf(o),
              onTap: o.isLink
                  ? () => c.openLink(
                      o,
                      closeSheet: () => Navigator.of(context).pop(),
                    )
                  : () {
                      Navigator.of(context).pop();
                      c.open(o);
                    },
            ),
          ),
        ],
        if (unavailable.isNotEmpty) ...[
          const SliverToBoxAdapter(child: _SectionLabel(FormTexts.unavailable)),
          _cards(
            unavailable,
            enter,
            (o) => FormListCard(
              label: o.caption,
              picture: c.pictureOf(o),
              semanticsLabel: FormTexts.unavailableForm(o.caption),
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.md)),
      ],
    );
  }

  Widget _cards(
    List<FormOption> list,
    Animation<double> enter,
    Widget Function(FormOption o) card,
  ) => SliverPadding(
    padding: _sidePadding,
    sliver: SliverList.separated(
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (_, i) => _Entering(enter, child: card(list[i])),
    ),
  );
}

/// Runs once when the sheet opens. Whatever is built after it has run (rows
/// scrolled into view, search results) is simply there.
class _Entrance extends StatefulWidget {
  const _Entrance({required this.builder});

  final Widget Function(Animation<double> enter) builder;

  @override
  State<_Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<_Entrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppDurations.listEnter,
  );
  late final Animation<double> _curved = CurvedAnimation(
    parent: _controller,
    curve: AppCurves.out,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (_controller.isDismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_curved);
}

class _Entering extends StatelessWidget {
  const _Entering(this.enter, {required this.child});

  final Animation<double> enter;
  final Widget child;

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: enter,
    child: AnimatedBuilder(
      animation: enter,
      builder: (_, child) => Transform.translate(
        offset: Offset(0, AppSpacing.xs * (1 - enter.value)),
        child: child,
      ),
      child: child,
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(
      AppSpacing.lg,
      AppSpacing.sm,
      AppSpacing.sm,
      0,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: const Text(FormTexts.title, style: AppText.formsTitle),
              ),
            ),
            Semantics(
              container: true,
              button: true,
              label: FormTexts.close,
              excludeSemantics: true,
              onTap: () => Navigator.of(context).pop(),
              child: InkResponse(
                onTap: () => Navigator.of(context).pop(),
                radius: AppSpacing.minTapTarget / 2,
                child: const SizedBox.square(
                  dimension: AppSpacing.minTapTarget,
                  child: Icon(
                    Icons.close_rounded,
                    size: AppSpacing.formsClose,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ),
          ],
        ),
        const Text(FormTexts.subtitle, style: AppText.formsSubtitle),
      ],
    ),
  );
}

class _Search extends StatelessWidget {
  const _Search({required this.controller});

  final FormsPickerController controller;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.md,
      AppSpacing.lg,
      0,
    ),
    child: AppSearchField(
      controller: controller.queryField,
      hint: FormTexts.search,
      height: AppSpacing.controlHeight,
      borderRadius: AppRadius.lgAll,
      borderColor: AppColors.line,
      onChanged: (v) => controller.query.value = v,
    ),
  );
}

/// The small spaced capitals over a section.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.lg,
      AppSpacing.lg,
      AppSpacing.sm,
    ),
    child: Semantics(
      header: true,
      label: label,
      excludeSemantics: true,
      child: Text(label.toUpperCase(), style: AppText.formsSection),
    ),
  );
}

class _Recents extends StatelessWidget {
  const _Recents({required this.controller, required this.options});

  final FormsPickerController controller;
  final List<FormOption> options;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: _sidePadding,
    child: Row(
      children: [
        for (final (i, o) in options.indexed) ...[
          if (i > 0) const SizedBox(width: AppSpacing.xs),
          FormRecentChip(
            label: o.caption,
            picture: controller.pictureOf(o),
            semanticsLabel: FormTexts.openForm(o.caption),
            onTap: () {
              Navigator.of(context).pop();
              controller.open(o);
            },
          ),
        ],
      ],
    ),
  );
}

class _LinkStatus extends StatelessWidget {
  const _LinkStatus({required this.controller});

  final FormsPickerController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final c = controller;
    final notice = c.linkNotice.value;
    if (c.isLinkOpening.value) {
      return const LinearProgressIndicator(
        minHeight: 2,
        color: AppColors.primary,
        backgroundColor: AppColors.line,
      );
    }
    if (notice == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.xs,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                notice,
                style: AppText.readable.copyWith(color: AppColors.error),
              ),
            ),
            if (c.linkToCopy.value != null)
              AppButton.text(
                label: FormTexts.copyLink,
                onPressed: c.copyLinkToClipboard,
              ),
          ],
        ),
      ),
    );
  });
}

class _Footer extends StatelessWidget {
  const _Footer({required this.count, required this.onMySubmissions});

  final int count;
  final VoidCallback onMySubmissions;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final inset = media.viewInsets.bottom > 0 ? 0.0 : media.padding.bottom;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.sm + inset,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '$count', style: AppText.formsCountNumber),
                    TextSpan(text: ' ${FormTexts.formWord(count)}'),
                  ],
                ),
                style: AppText.formsCount,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Flexible(
              flex: 3,
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: _SubmissionsButton(onTap: onMySubmissions),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubmissionsButton extends StatelessWidget {
  const _SubmissionsButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: FormTexts.mySubmissions,
    excludeSemantics: true,
    onTap: onTap,
    child: Material(
      color: AppColors.surfaceSubtle,
      shape: const RoundedRectangleBorder(
        borderRadius: AppRadius.cardAll,
        side: BorderSide(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        splashColor: AppColors.primaryTint,
        highlightColor: AppColors.primarySoft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.sm,
              AppSpacing.xs,
              AppSpacing.xs,
              AppSpacing.xs,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppPngIcon(
                  asset: AppIcons.bottomNav.submissionsUnselected,
                  size: AppSpacing.formsChipIcon,
                  color: AppColors.primary,
                ),
                const SizedBox(width: AppSpacing.xs),
                const Flexible(
                  child: Text(
                    FormTexts.mySubmissions,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.formsButton,
                  ),
                ),
                const SizedBox(width: AppSpacing.xxs),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: AppSpacing.formsChevron,
                  color: AppColors.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// A centred icon with a line or two, and a refresh button where there is
/// something to try again.
class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    this.message,
    this.onRetry,
  });

  final IconData icon;
  final String title;
  final String? message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.lg,
      vertical: AppSpacing.xxl,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: AppSpacing.formsMessageCircle,
          height: AppSpacing.formsMessageCircle,
          decoration: BoxDecoration(
            color: AppTones.slate.tint,
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: AppSpacing.formsMessageIcon,
            color: AppTones.slate.strong,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(title, textAlign: TextAlign.center, style: AppText.formsRow),
        if (message != null) ...[
          const SizedBox(height: AppSpacing.xxs),
          Text(
            message!,
            textAlign: TextAlign.center,
            style: AppText.formsSubtitle,
          ),
        ],
        if (onRetry != null) ...[
          const SizedBox(height: AppSpacing.sm),
          AppCircleIconButton(
            icon: Icons.refresh_rounded,
            label: FormTexts.retry,
            onPressed: onRetry,
          ),
        ],
      ],
    ),
  );
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  static const _cards = 5;

  @override
  Widget build(BuildContext context) => AppSkeletonScope(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Column(
        children: [
          for (var i = 0; i < _cards; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.sm),
            const AppSkeleton(
              width: double.infinity,
              height: AppSpacing.formsRow,
              radius: AppRadius.lg,
            ),
          ],
        ],
      ),
    ),
  );
}
