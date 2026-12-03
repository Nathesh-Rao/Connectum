import 'package:get/get.dart';

import 'studio_controller.dart';

class StudioBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut(
      () => StudioController(initialSceneId: Get.parameters['scene']),
    );
  }
}
