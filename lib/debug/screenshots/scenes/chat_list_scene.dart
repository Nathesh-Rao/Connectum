import 'package:flutter/material.dart';

import 'package:connectum/features/chats/chats_controller.dart';
import 'package:connectum/features/chats/chats_view.dart';
import 'package:connectum/features/home_shell/home_tab.dart';
import '../data/studio_chats.dart';
import '../studio_scope_binding.dart';
import '../widgets/studio_home.dart';

/// The real chat list with the end actions of the record conversation open.
class ChatListScene extends StatelessWidget {
  const ChatListScene({super.key});

  @override
  Widget build(BuildContext context) => StudioScope<ChatsController>(
    create: () => StudioChatsRig.create().controller,
    afterPut: (c) => WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!c.isClosed) {
        c.swipe.open('group:rec-purchase-1042', isStart: false);
      }
    }),
    builder: (context, _) =>
        const StudioHome(tab: HomeTab.chats, child: ChatsView()),
  );
}
