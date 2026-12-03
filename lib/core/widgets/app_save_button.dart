import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import '../../data/device_save/device_save_service.dart';
import '../../data/device_save/device_save_texts.dart';
import 'app_circle_icon_button.dart';
import 'app_notice_card.dart';
import 'app_notices.dart';

/// Runs a save and says how it ended. The one set of words and actions for
/// every place that offers "Save to device".
class AppDeviceSave {
  AppDeviceSave._();

  static const _progressKey = 'device-save';

  /// [showsProgress] puts a notice with Cancel up, for a save started from a
  /// menu (a button shows its own progress).
  static Future<void> run(
    DeviceSaveService service,
    SaveSource source, {
    bool showsProgress = false,
  }) async {
    if (showsProgress && !service.job(source.key).isBusy.value) {
      AppNotices.show(
        DeviceSaveTexts.saving,
        key: _progressKey,
        isPersistent: true,
        actionLabel: DeviceSaveTexts.cancelAction,
        onAction: () => service.cancel(source.key),
      );
    }
    final SaveResult result;
    try {
      result = await service.save(source);
    } finally {
      if (showsProgress) AppNotices.hide(_progressKey);
    }
    void again() => fireAndLog(
      'device_save',
      () => run(service, source, showsProgress: showsProgress),
    );
    switch (result.status) {
      case SaveStatus.saved:
        AppNotices.show(
          switch (result.place) {
            SavePlace.pictures => DeviceSaveTexts.savedPictures,
            SavePlace.photos => DeviceSaveTexts.savedPhotos,
            _ => DeviceSaveTexts.savedDownloads,
          },
          variant: AppNoticeVariant.success,
          actionLabel: DeviceSaveTexts.open,
          onAction: () => fireAndLog('device_save', () async {
            if (!await service.openSaved(result)) {
              AppNotices.warning(DeviceSaveTexts.cannotOpen);
            }
          }),
        );
      case SaveStatus.denied:
        AppNotices.show(
          service.gateway.isAndroid
              ? DeviceSaveTexts.deniedStorage
              : DeviceSaveTexts.deniedPhotos,
          variant: AppNoticeVariant.warning,
          actionLabel: DeviceSaveTexts.settings,
          onAction: () => fireAndLog('device_save', service.openSettings),
        );
      case SaveStatus.offline || SaveStatus.failed:
        AppNotices.show(
          result.status == SaveStatus.offline
              ? DeviceSaveTexts.offline
              : DeviceSaveTexts.failed,
          variant: AppNoticeVariant.error,
          actionLabel: DeviceSaveTexts.retry,
          onAction: again,
        );
      // The share sheet has said what it did; a cancel needs no words.
      case SaveStatus.exported || SaveStatus.cancelled || SaveStatus.busy:
        break;
    }
  }
}

/// The icon-only "Save to device" button of a viewer's top bar. While the file
/// is fetched it shows the progress and cancels; after a refused permission a
/// Settings button stands beside it.
class AppSaveButton extends StatelessWidget {
  const AppSaveButton({super.key, required this.service, required this.source});

  final DeviceSaveService service;
  final SaveSource source;

  @override
  Widget build(BuildContext context) {
    final job = service.job(source.key);
    return Obx(() {
      final isBusy = job.isBusy.value;
      final progress = job.progress.value;
      final button = AppCircleIconButton(
        icon: isBusy ? Icons.close : Icons.download_rounded,
        label: isBusy ? DeviceSaveTexts.cancel : DeviceSaveTexts.save,
        onPressed: isBusy
            ? () => service.cancel(source.key)
            : () => fireAndLog(
                'device_save',
                () => AppDeviceSave.run(service, source),
              ),
      );
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (job.isDenied.value)
            AppCircleIconButton(
              icon: Icons.settings_outlined,
              label: DeviceSaveTexts.openSettings,
              onPressed: () => fireAndLog('device_save', service.openSettings),
            ),
          if (!isBusy)
            button
          else
            Stack(
              alignment: Alignment.center,
              children: [
                button,
                IgnorePointer(
                  child: SizedBox.square(
                    dimension: AppSpacing.circleButton,
                    child: CircularProgressIndicator(
                      value: progress > 0 ? progress : null,
                      strokeWidth: 2,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
        ],
      );
    });
  }
}
