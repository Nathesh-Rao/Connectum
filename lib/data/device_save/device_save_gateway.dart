import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// Android's two public folders a file is saved to.
enum SaveFolder { pictures, downloads }

enum GatewayStatus { saved, denied, cancelled, failed }

class GatewayResult {
  const GatewayResult(this.status, {this.uri = ''});

  final GatewayStatus status;

  /// What "Open" opens (Android).
  final String uri;
}

/// The only place the save feature touches the platform. The copy is made
/// natively from a path: a file is never read into memory to be saved.
class DeviceSaveGateway {
  const DeviceSaveGateway();

  static const _channel = MethodChannel('connectum/device');

  bool get isAndroid => defaultTargetPlatform == TargetPlatform.android;

  /// Android 9 and older ask for the storage permission here; newer ones need
  /// none. False when the person refused.
  Future<bool> prepare() async =>
      await _channel.invokeMethod<bool>('prepareSave') ?? false;

  /// The names already in [folder]/Connectum.
  Future<Set<String>> namesIn(SaveFolder folder) async {
    final names = await _channel.invokeListMethod<String>('savedNames', {
      'folder': folder.name,
    });
    return {...?names};
  }

  /// MediaStore: Pictures/Connectum or Download/Connectum. Never overwrites.
  Future<GatewayResult> saveToFolder(
    String path,
    String name,
    String mime,
    SaveFolder folder,
  ) async {
    final reply = await _channel.invokeMapMethod<String, Object?>('saveFile', {
      'path': path,
      'name': name,
      'mime': mime,
      'folder': folder.name,
    });
    final uri = reply?['uri'];
    return GatewayResult(
      _statusOf(reply?['status']),
      uri: uri is String ? uri : '',
    );
  }

  /// iOS: into Photos, with the add-only permission.
  Future<GatewayResult> savePhoto(String path, String name) async =>
      GatewayResult(
        _statusOf(
          await _channel.invokeMethod<String>('savePhoto', {
            'path': path,
            'name': name,
          }),
        ),
      );

  /// iOS: the system share sheet ("Save to Files").
  Future<GatewayResult> export(String path, String name, String mime) async {
    final size =
        PlatformDispatcher.instance.views.first.physicalSize /
        PlatformDispatcher.instance.views.first.devicePixelRatio;
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path, mimeType: mime.isEmpty ? null : mime)],
        fileNameOverrides: [name],
        // An iPad needs a place to hang the sheet from.
        sharePositionOrigin: Rect.fromLTWH(0, 0, size.width, size.height / 2),
      ),
    );
    return GatewayResult(switch (result.status) {
      ShareResultStatus.dismissed => GatewayStatus.cancelled,
      _ => GatewayStatus.saved,
    });
  }

  /// False when nothing on the phone can show it.
  Future<bool> open(String uri, String mime) async =>
      await _channel.invokeMethod<bool>('openSaved', {
        'uri': uri,
        'mime': mime,
      }) ??
      false;

  Future<bool> openPhotos() async =>
      await _channel.invokeMethod<bool>('openPhotos') ?? false;

  Future<void> openSettings() => _channel.invokeMethod<void>('openSettings');

  static GatewayStatus _statusOf(Object? s) => switch (s) {
    'saved' => GatewayStatus.saved,
    'denied' => GatewayStatus.denied,
    _ => GatewayStatus.failed,
  };
}
