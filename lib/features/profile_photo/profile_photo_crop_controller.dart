import 'dart:typed_data';

import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';

/// The crop screen's state: the picture and the gesture engine that moves it.
/// The maths and the gestures are in [GestureCropController].
class ProfilePhotoCropController extends GetxController {
  ProfilePhotoCropController({required this.bytes});

  /// The saved picture: 512 x 512, like the web's cropper.
  static const outputSize = 512;

  /// The picture chosen, as the file bytes.
  final Uint8List bytes;

  final photo = Rxn<CropImage>();
  final crop = Rxn<GestureCropController>();
  final isLoading = true.obs;
  final hasLoadFailed = false.obs;
  final isRendering = false.obs;

  /// Mirrors of the engine's state, for the buttons and the hint.
  final canReset = false.obs;
  final hasInteracted = false.obs;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  @override
  void onClose() {
    crop.value?.removeListener(_mirror);
    crop.value?.dispose();
    photo.value?.image.dispose();
    super.onClose();
  }

  Future<void> load() async {
    isLoading.value = true;
    hasLoadFailed.value = false;
    try {
      final decoded = await CropImageLoader.decode(
        bytes,
        CropImageLoader.previewSide,
      );
      photo.value = decoded;
      crop.value = GestureCropController(
        imageSize: decoded.size,
        // The result is a square shown round: cover the whole square.
        shape: const CropShape.circle(coversBounds: true),
        sourceRatio: decoded.sourceRatio,
      )..addListener(_mirror);
    } catch (e, st) {
      AppLog.e('profile_photo_crop_controller', e, st);
      hasLoadFailed.value = true;
    } finally {
      isLoading.value = false;
    }
  }

  void _mirror() {
    final c = crop.value;
    if (c == null) return;
    canReset.value = c.canReset;
    hasInteracted.value = c.hasInteracted;
  }

  void rotate(int direction) => crop.value?.rotateQuarter(direction);

  void reset() => crop.value?.reset();

  void cancel() {
    if (!isRendering.value) Get.back<Uint8List>();
  }

  /// Cuts the part under the outline out of the full-size picture and hands
  /// the PNG back to whoever opened the screen.
  Future<void> done() async {
    final c = crop.value;
    final geometry = c?.geometry;
    if (c == null || geometry == null || isRendering.value) return;
    isRendering.value = true;
    CropImage? full;
    try {
      full = await CropImageLoader.decode(bytes, CropImageLoader.sourceSide);
      final out = await CropExporter.render(
        source: full.image,
        transform: c.transform,
        geometry: geometry,
        outputWidth: outputSize,
        background: AppColors.white,
      );
      Get.back<Uint8List>(result: out);
    } catch (e, st) {
      AppLog.e('profile_photo_crop_controller', e, st);
      AppNotices.show(
        "This photo couldn't be prepared. Try another one.",
        variant: AppNoticeVariant.error,
      );
    } finally {
      full?.image.dispose();
      isRendering.value = false;
    }
  }
}
