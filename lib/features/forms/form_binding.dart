import 'package:get/get.dart';

import '../../data/form_logic/form_logic_service.dart';
import '../../data/location/geocoder_service.dart';
import '../../data/location/google_lookup.dart';
import '../../data/ocr/ocr_documents.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import '../../data/session_store.dart';
import 'form_controller.dart';
import 'models/form_launch.dart';
import 'models/form_places.dart';

/// One controller per opening of a form (its tag), so two forms, or a form
/// and its replacement, never share or delete each other's.
class FormBinding extends Bindings {
  @override
  void dependencies() {
    final launch = Get.arguments as FormLaunch;
    Get.put(
      FormController(
        launch: launch,
        submissions: Get.find<SubmissionRepository>(),
        options: Get.find<FormOptionsRepository>(),
        loader: Get.find<OptionsLoader>(),
        store: Get.find<SessionStore>(),
        connectivity: Get.find<ConnectivityService>(),
        logic: Get.find<FormLogicService>(),
        files: Get.find<FormFileRepository>(),
        places: FormPlaces(
          geocoder: GeocoderService(google: Get.find<GoogleLookup>()),
        ),
        ocrRepository: Get.isRegistered<OcrRepository>()
            ? Get.find<OcrRepository>()
            : null,
        ocrDocuments: OcrDocuments(),
      ),
      tag: launch.tag,
    );
  }
}
