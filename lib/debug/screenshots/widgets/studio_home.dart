import 'package:flutter/material.dart';

import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/features/home_shell/home_shell_view.dart';
import 'package:connectum/features/home_shell/home_tab.dart';

/// A home tab as the app shows it: the screen above the real bottom bar, with
/// [tab] selected. The tabs do nothing here.
class StudioHome extends StatelessWidget {
  const StudioHome({super.key, required this.tab, required this.child});

  final HomeTab tab;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(child: child),
      AppBottomNav(
        index: tab.index,
        onSelected: (_) {},
        items: HomeShellView.navItems(hasUnread: true),
      ),
    ],
  );
}
