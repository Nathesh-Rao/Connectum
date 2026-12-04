import 'package:get/get.dart';

import 'package:connectum/core/tour/tour.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import 'package:connectum/features/commands/commands.dart';
import 'package:connectum/features/conversation/conversation.dart';
import 'package:connectum/features/home_shell/home_shell.dart';
import 'package:connectum/features/tickets/tickets.dart';
import '../../data/session_store.dart';
import 'workspace_tour.dart';
import 'workspace_controller.dart';
import '../../data/voice/voice_player_service.dart';

class WorkspaceBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut(() {
      final tours = Get.isRegistered<TourService>()
          ? Get.find<TourService>()
          : null;
      late final WorkspaceController controller;
      final store = Get.find<SessionStore>();
      final connectivity = Get.find<ConnectivityService>();
      return controller = WorkspaceController(
        approvals: Get.isRegistered<ApprovalRepository>()
            ? ChatApprovals(
                approvals: Get.find<ApprovalRepository>(),
                peer: '',
                isWorkspace: true,
                me: () => (store.userId ?? '').toLowerCase(),
                nameOf: Get.find<TicketRepository>().nameOf,
                pictureOf: Get.find<PeopleAvatars>().urlOf,
                isOnline: () => connectivity.hasNetwork.value,
              )
            : null,
        feed: Get.isRegistered<FeedRepository>()
            ? Get.find<FeedRepository>()
            : null,
        voicePlayer: Get.isRegistered<VoicePlayerService>()
            ? Get.find<VoicePlayerService>()
            : null,
        submissions: Get.find<SubmissionRepository>(),
        store: Get.find<SessionStore>(),
        connectivity: Get.find<ConnectivityService>(),
        formOptions: Get.find<FormOptionsRepository>(),
        shell: Get.isRegistered<HomeShellController>()
            ? Get.find<HomeShellController>()
            : null,
        commands: Get.find<CommandRepository>(),
        messages: Get.find<MessageRepository>(),
        marks: Get.find<MarksRepository>(),
        conversations: Get.find<ConversationRepository>(),
        workspace: Get.find<WorkspaceRepository>(),
        tickets: Get.find<TicketRepository>(),
        smartView: Get.find<SmartViewRepository>(),
        emojiRecents: Get.find<EmojiRecentsRepository>(),
        e2e: Get.isRegistered<E2eRepository>()
            ? Get.find<E2eRepository>()
            : null,
        newTicketDetail: (id) => TicketDetailController(
          ticketId: id,
          tickets: Get.find<TicketRepository>(),
          files: Get.find<FormFileRepository>(),
          connectivity: Get.find<ConnectivityService>(),
          submissions: Get.find<SubmissionRepository>(),
        ),
        tour: tours == null ? null : WorkspaceTour(service: tours),
        commandsTour: tours == null
            ? null
            : CommandsTour(
                service: tours,
                isListOpen: () => controller.prompt.isNameList,
                hasRows: () => controller.prompt.hasRows,
              ),
      );
    });
  }
}
