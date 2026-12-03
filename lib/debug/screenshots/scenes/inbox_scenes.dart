import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/features/home_shell/home_tab.dart';
import 'package:connectum/features/inbox/inbox_controller.dart';
import 'package:connectum/features/inbox/inbox_view.dart';
import 'package:connectum/features/inbox/models/inbox_filter.dart';
import 'package:connectum/features/inbox/models/inbox_saved_view.dart';
import 'package:connectum/features/inbox/widgets/approval_filter_bar.dart';
import 'package:connectum/features/inbox/widgets/inbox_filter_sheet.dart';
import '../data/studio_inbox.dart';
import '../studio_scope_binding.dart';
import '../widgets/studio_home.dart';

enum InboxMode {
  recordsMe,
  recordsTeam,
  search,
  approvals,
  approvalsExpanded,
  approvalsFilter,
  empty,
  dense,
}

/// The real Inbox on records and requests answered from memory. [mode] picks
/// the frame; the controller, header, tabs, chips, cards and popup are the
/// app's own.
class InboxScene extends StatelessWidget {
  const InboxScene({super.key, required this.mode});

  final InboxMode mode;

  InboxController _make() {
    final rig = StudioInboxRig.create(
      data: switch (mode) {
        InboxMode.empty => StudioInboxData.empty,
        InboxMode.dense => StudioInboxData.dense,
        _ => StudioInboxData.normal,
      },
      scope: mode == InboxMode.recordsTeam ? InboxScope.team : InboxScope.me,
      tab:
          mode == InboxMode.approvals ||
              mode == InboxMode.approvalsExpanded ||
              mode == InboxMode.approvalsFilter
          ? 1
          : 0,
      hasTeam: mode != InboxMode.empty,
    );
    final c = rig.controller;
    if (mode == InboxMode.recordsMe || mode == InboxMode.recordsTeam) {
      c.filter.value = const InboxFilter(from: '2026-11-25');
    }
    if (mode == InboxMode.search) {
      c.isSearchOpen.value = true;
      c.query.value = 'purchase';
      c.searchField.text = 'purchase';
    }
    return c;
  }

  /// The open view is saved and unchanged, so the chip does not say
  /// "changed".
  void _settle(InboxController c) {
    if (mode == InboxMode.approvalsExpanded) c.approvals.expanded.add('a9102');
    if (mode != InboxMode.recordsMe && mode != InboxMode.recordsTeam) return;
    c.views.current.value = 'Weekly review';
    c.views.kept.value = InboxSetup.keyOf(
      InboxSetup.compose(
        const {},
        c.filter.value,
        mode == InboxMode.recordsTeam ? 'team' : 'me',
      ),
    );
  }

  @override
  Widget build(BuildContext context) => StudioScope<InboxController>(
    create: _make,
    afterPut: _settle,
    builder: (context, c) => StudioHome(
      tab: HomeTab.inbox,
      child: Stack(
        children: [
          const Positioned.fill(child: InboxView()),
          if (mode == InboxMode.approvalsFilter)
            Positioned.fill(
              child: Stack(
                children: [
                  const Positioned.fill(
                    child: ColoredBox(color: AppColors.sheetBackdrop),
                  ),
                  Obx(() {
                    // The Scope line shows once the person's reports are known.
                    c.inbox.counts.last.value;
                    return InboxFilterPopupFrame(
                      child: ApprovalQuickPanel(
                        controller: c.approvals,
                        draft: c.approvals.newQuickDraft(),
                      ),
                    );
                  }),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
