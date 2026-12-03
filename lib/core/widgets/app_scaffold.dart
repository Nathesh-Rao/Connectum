import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:connectum/core/theme/theme.dart';
import 'app_ambient_backdrop.dart';
import 'app_content_width.dart';
import 'app_offline_bar.dart';

class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.body,
    this.bottomBar,
    this.bottomBarColor = AppColors.white,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpacing.page),
    this.backgroundColor = AppColors.white,
    this.hasDarkBackground = false,
    this.showOfflineBar = false,
    this.isScrollable = true,
    this.ambient,
    this.hasOuterBottomBar = false,
    this.hasWidthLimit = true,
  });

  final Widget body;
  final Widget? bottomBar;
  final Color bottomBarColor;
  final EdgeInsetsGeometry padding;
  final Color backgroundColor;
  final bool hasDarkBackground;
  final bool showOfflineBar;

  /// False for a body that holds its own scrollable (a page view): it then
  /// gets the viewport height, because an intrinsic height can't be measured.
  final bool isScrollable;

  /// Paints the ambient backdrop behind the content when set.
  final AppAmbientVariant? ambient;

  /// True when a parent (the tab shell) draws the bottom bar and already
  /// keeps the content clear of the system inset.
  final bool hasOuterBottomBar;

  /// True: the body is centred and at most [AppSpacing.contentMaxWidth] wide.
  /// False for a screen that paints edge to edge and limits its own content.
  final bool hasWidthLimit;

  Widget _limit(Widget child) =>
      hasWidthLimit ? AppContentWidth(child: child) : child;

  @override
  Widget build(BuildContext context) {
    final iconBrightness = hasDarkBackground
        ? Brightness.light
        : Brightness.dark;
    final overlay = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: iconBrightness,
      statusBarBrightness: hasDarkBackground
          ? Brightness.dark
          : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: iconBrightness,
      systemNavigationBarContrastEnforced: false,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: Scaffold(
        backgroundColor: backgroundColor,
        resizeToAvoidBottomInset: true,
        body: Stack(
          children: [
            if (ambient != null)
              Positioned.fill(child: AppAmbientBackdrop(variant: ambient!)),
            Column(
              children: [
                Expanded(
                  child: SafeArea(
                    bottom: bottomBar == null && !hasOuterBottomBar,
                    child: Column(
                      children: [
                        if (showOfflineBar) const AppOfflineBar(),
                        Expanded(
                          child: _limit(
                            isScrollable
                                ? _PackedScroll(padding: padding, body: body)
                                : Padding(padding: padding, child: body),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (bottomBar != null)
                  ColoredBox(
                    color: bottomBarColor,
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom: MediaQuery.paddingOf(context).bottom,
                      ),
                      child: _limit(bottomBar!),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PackedScroll extends StatelessWidget {
  const _PackedScroll({required this.padding, required this.body});

  final EdgeInsetsGeometry padding;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: padding,
          sliver: SliverFillRemaining(hasScrollBody: false, child: body),
        ),
      ],
    );
  }
}
