import 'package:get/get.dart';

import 'package:connectum/data/models/models.dart';
import 'photo_edit_controller.dart';

class PhotoEditBinding extends Bindings {
  @override
  void dependencies() {
    final args = (Get.arguments as Map?) ?? const {};
    Get.lazyPut(
      () => PhotoEditController(
        upload: args['upload'] as PendingUpload,
        tray: args['tray'] as AttachmentTray,
      ),
    );
  }
}
