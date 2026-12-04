import 'package:get/get.dart';

import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import '../../data/attachment_cache.dart';
import '../../data/session_store.dart';
import 'saved_controller.dart';

class SavedBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut(
      () => SavedController(
        marks: Get.find<MarksRepository>(),
        conversations: Get.find<ConversationRepository>(),
        tickets: Get.find<TicketRepository>(),
        store: Get.find<SessionStore>(),
        socket: Get.find<SocketService>(),
        attachmentCache: Get.isRegistered<AttachmentCache>()
            ? Get.find<AttachmentCache>()
            : null,
      ),
    );
  }
}
