import 'package:get/get.dart';

import 'package:connectum/data/repositories/repositories.dart';
import 'debug_form_json_controller.dart';

class DebugFormJsonBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut(
      () => DebugFormJsonController(Get.find<SubmissionRepository>()),
    );
  }
}
