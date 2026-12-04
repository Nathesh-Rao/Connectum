import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'saved_controller.dart';

class SavedView extends GetView<SavedController> {
  const SavedView({super.key});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return AppScaffold(
      isScrollable: false,
      padding: EdgeInsets.zero,
      body: Column(
        children: [
          const _Header(),
          const AppOfflineBar(),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.xs,
            ),
            child: AppSearchField(
              hint: 'Search',
              controller: c.search,
              onChanged: (v) => c.query.value = v,
            ),
          ),
          Expanded(
            child: Obx(
              () => AppStateView(
                state: c.viewState.value,
                emptyImage: AppStateImageKind.emptyGeneric,
                emptyTitle: AppTexts.savedEmpty,
                emptyMessage: AppTexts.savedEmptyHint,
                errorMessage: AppTexts.savedFailed,
                onRetry: () => fireAndLog('saved_view', c.refreshList),
                child: _SavedList(controller: c),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(
      minHeight: AppSpacing.conversationHeaderHeight,
    ),
    padding: const EdgeInsetsDirectional.symmetric(horizontal: AppSpacing.xs),
    decoration: const BoxDecoration(
      color: AppColors.white,
      border: Border(bottom: BorderSide(color: AppColors.line)),
    ),
    child: Row(
      children: [
        AppButton.icon(
          icon: Icons.arrow_back,
          semanticLabel: 'Back',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        const SizedBox(width: AppSpacing.xs),
        const Expanded(
          child: Text(
            AppTexts.savedTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.chatHeaderName,
          ),
        ),
      ],
    ),
  );
}

class _SavedList extends StatelessWidget {
  const _SavedList({required this.controller});

  final SavedController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Obx(() {
      final rows = c.visible;
      final hasMore = c.hasMore.value;
      // Reads the pictures and names, so rows follow them.
      c.thumbs.length;
      final is24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
      return AppRefresh(
        onRefresh: c.refreshList,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            sliver: SliverList.builder(
              itemCount: rows.length + 1,
              itemBuilder: (context, i) {
                if (i == rows.length) {
                  if (!hasMore) return const SizedBox(height: AppSpacing.lg);
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.md,
                    ),
                    child: Obx(
                      () => AppButton.secondary(
                        label: AppTexts.savedMore,
                        onPressed: c.isLoadingMore.value
                            ? null
                            : () => fireAndLog('saved_view', c.loadMore),
                      ),
                    ),
                  );
                }
                final e = rows[i];
                final chat = c.chatOf(e);
                return PreviewRow(
                  key: ValueKey('saved-${e.msgId}'),
                  preview: c.previewOf(e),
                  image: c.imageOf(e),
                  sender: c.senderOf(e),
                  where: chat.isEmpty ? '' : AppTexts.savedIn(chat),
                  when: e.ts <= 0
                      ? ''
                      : '${ChatTime.date(e.ts)}  ${ChatTime.time(e.ts, is24Hour: is24Hour)}',
                  onTap: () => c.show(e),
                  actionIcon: Icons.bookmark_remove_outlined,
                  actionLabel: AppTexts.unsaveAction,
                  onAction: () => fireAndLog('saved_view', () => c.remove(e)),
                );
              },
            ),
          ),
        ],
      );
    });
  }
}
