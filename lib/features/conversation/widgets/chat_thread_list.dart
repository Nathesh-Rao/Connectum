import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';

/// The message list of a conversation, newest at the bottom (a reversed
/// scroll view). [notice] (the end-to-end notice) is the oldest thing in the
/// thread and always sits at its top: the last sliver of the reversed view is
/// a fill-remaining sliver that holds it, so
/// - when the whole thread fits in the viewport, the fill takes the free
///   space and the notice is at the very top of the area, below the header,
///   while the messages stay at the bottom;
/// - when the thread is longer, the fill is only as tall as the notice and the
///   notice is the first item of the list, scrolling with the history (not
///   pinned, never hidden).
/// The switch is the layout of one sliver, so it follows the viewport (a new
/// message, the keyboard, the emoji panel) in the same frame, with no
/// measuring, no state and nothing to rebuild.
class ChatThreadList extends StatelessWidget {
  const ChatThreadList({
    super.key,
    required this.scrollKey,
    required this.controller,
    required this.itemCount,
    required this.itemBuilder,
    this.notice,
  });

  final Key? scrollKey;
  final ScrollController controller;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  /// Drawn at the top of the thread, or null.
  final Widget? notice;

  @override
  Widget build(BuildContext context) {
    final hasNotice = notice != null;
    return CustomScrollView(
      key: scrollKey,
      reverse: true,
      controller: controller,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.chatSidePad,
            0,
            AppSpacing.chatSidePad,
            AppSpacing.sm,
          ),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              itemBuilder,
              childCount: itemCount,
            ),
          ),
        ),
        if (hasNotice)
          SliverFillRemaining(
            key: const ValueKey('chat-notice-slot'),
            hasScrollBody: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.chatSidePad,
                  AppSpacing.sm,
                  AppSpacing.chatSidePad,
                  0,
                ),
                child: notice,
              ),
            ),
          ),
      ],
    );
  }
}
