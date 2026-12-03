import 'dart:io';

import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;

import '../../core/log/app_log.dart';
import 'device_save_gateway.dart';
import 'save_name.dart';

/// One file that can be saved: how to find it on the phone, and how to get it.
/// The file handed over is the real content, as the viewer shows it (an
/// encrypted attachment already decrypted).
class SaveSource {
  const SaveSource({
    required this.key,
    required this.name,
    required this.local,
    required this.download,
    this.mime = '',
    this.isImage = false,
    this.release,
  });

  /// One save per key runs at a time.
  final String key;

  /// The name as it came; it is cleaned before use.
  final String name;
  final String mime;
  final bool isImage;

  /// The file when no network is needed for it, else null.
  final Future<File?> Function() local;

  /// Fetches it, streaming to disk.
  final Future<File> Function(
    void Function(double progress) onProgress,
    CancelToken cancel,
  )
  download;

  /// Removes a temporary copy made for this save.
  final Future<void> Function(File file)? release;
}

enum SaveStatus { saved, exported, cancelled, denied, offline, failed, busy }

enum SavePlace { pictures, downloads, photos, chosen }

class SaveResult {
  const SaveResult(
    this.status, {
    this.place = SavePlace.chosen,
    this.name = '',
    this.uri = '',
    this.mime = '',
  });

  final SaveStatus status;
  final SavePlace place;

  /// The name it was saved under.
  final String name;
  final String uri;
  final String mime;
}

/// Where one save stands, for its button.
class DeviceSaveJob {
  final isBusy = false.obs;

  /// 0 to 1; 0 while the length is unknown.
  final progress = 0.0.obs;

  /// The last try was refused the permission.
  final isDenied = false.obs;
  CancelToken? cancel;
}

/// "Save to device": images to the gallery or Photos, other files to Downloads
/// (Android) or through the share sheet (iOS). No UI here.
class DeviceSaveService {
  DeviceSaveService({
    required this.isOnline,
    this.gateway = const DeviceSaveGateway(),
  });

  final bool Function() isOnline;
  final DeviceSaveGateway gateway;
  final _jobs = <String, DeviceSaveJob>{};

  DeviceSaveJob job(String key) => _jobs.putIfAbsent(key, DeviceSaveJob.new);

  void cancel(String key) => _jobs[key]?.cancel?.cancel();

  Future<SaveResult> save(SaveSource source) async {
    final job = this.job(source.key);
    if (job.isBusy.value) return const SaveResult(SaveStatus.busy);
    job.isBusy.value = true;
    job.isDenied.value = false;
    job.progress.value = 0;
    final cancel = job.cancel = CancelToken();
    File? file;
    try {
      file = await source.local();
      if (file == null) {
        if (!isOnline()) return const SaveResult(SaveStatus.offline);
        file = await source.download((v) => job.progress.value = v, cancel);
      }
      if (cancel.isCancelled) return const SaveResult(SaveStatus.cancelled);
      final result = await _write(source, file);
      job.isDenied.value = result.status == SaveStatus.denied;
      AppLog.i(
        'device_save',
        'save ${result.status.name} ${result.place.name}',
      );
      return result;
    } on Exception catch (e, st) {
      if (cancel.isCancelled) return const SaveResult(SaveStatus.cancelled);
      // The kind only: the error's words can carry a file name.
      AppLog.e('device_save', e.runtimeType, st);
      return SaveResult(isOnline() ? SaveStatus.failed : SaveStatus.offline);
    } finally {
      job.isBusy.value = false;
      job.cancel = null;
      final made = file;
      if (made != null) await _release(source, made);
    }
  }

  Future<SaveResult> _write(SaveSource source, File file) async {
    final extension = p.extension(file.path);
    var name = SaveName.clean(
      source.name,
      fallbackExtension: extension.isEmpty ? '' : extension.substring(1),
    );
    final mime = source.mime.isEmpty ? 'application/octet-stream' : source.mime;
    final isPicture = source.isImage || mime.startsWith('image/');
    final GatewayResult done;
    var place = SavePlace.chosen;
    if (gateway.isAndroid) {
      if (!await gateway.prepare()) return const SaveResult(SaveStatus.denied);
      // The gallery only takes what says it is a picture.
      final isGallery = isPicture && mime.startsWith('image/');
      final folder = isGallery ? SaveFolder.pictures : SaveFolder.downloads;
      place = isGallery ? SavePlace.pictures : SavePlace.downloads;
      name = SaveName.unique(name, await gateway.namesIn(folder));
      done = await gateway.saveToFolder(file.path, name, mime, folder);
    } else if (isPicture) {
      place = SavePlace.photos;
      done = await gateway.savePhoto(file.path, name);
    } else {
      done = await gateway.export(file.path, name, mime);
    }
    return SaveResult(
      switch (done.status) {
        GatewayStatus.saved =>
          place == SavePlace.chosen ? SaveStatus.exported : SaveStatus.saved,
        GatewayStatus.denied => SaveStatus.denied,
        GatewayStatus.cancelled => SaveStatus.cancelled,
        GatewayStatus.failed => SaveStatus.failed,
      },
      place: place,
      name: name,
      uri: done.uri,
      mime: mime,
    );
  }

  Future<void> _release(SaveSource source, File file) async {
    try {
      await source.release?.call(file);
    } on Exception catch (e, st) {
      AppLog.e('device_save', e.runtimeType, st, 'release');
    }
  }

  /// "Open" on the saved notice. False when nothing can show it.
  Future<bool> openSaved(SaveResult result) async {
    try {
      return result.place == SavePlace.photos
          ? await gateway.openPhotos()
          : await gateway.open(result.uri, result.mime);
    } on Exception catch (e, st) {
      AppLog.e('device_save', e.runtimeType, st, 'open');
      return false;
    }
  }

  Future<void> openSettings() async {
    try {
      await gateway.openSettings();
    } on Exception catch (e, st) {
      AppLog.e('device_save', e.runtimeType, st, 'settings');
    }
  }
}
