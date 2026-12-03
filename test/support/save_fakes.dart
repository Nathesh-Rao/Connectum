import 'dart:async';
import 'dart:io';

import 'package:connectum/data/device_save/device_save_gateway.dart';
import 'package:connectum/data/device_save/device_save_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// The platform, in memory: two folders of names and what was asked of it.
class FakeSaveGateway extends Fake implements DeviceSaveGateway {
  FakeSaveGateway({this.isAndroid = true});

  @override
  final bool isAndroid;
  bool isAllowed = true;
  GatewayStatus answer = GatewayStatus.saved;
  Object? failure;
  final folders = {
    SaveFolder.pictures: <String>{},
    SaveFolder.downloads: <String>{},
  };

  /// How each save reached the platform: always a path, never the bytes.
  final calls = <String>[];
  String? savedPath;
  bool hasOpened = false;
  bool hasOpenedSettings = false;

  @override
  Future<bool> prepare() async => isAllowed;

  @override
  Future<Set<String>> namesIn(SaveFolder folder) async => {...folders[folder]!};

  @override
  Future<GatewayResult> saveToFolder(
    String path,
    String name,
    String mime,
    SaveFolder folder,
  ) async {
    final f = failure;
    if (f != null) throw f;
    savedPath = path;
    calls.add('${folder.name}:$name:$mime');
    if (answer == GatewayStatus.saved) folders[folder]!.add(name);
    return GatewayResult(answer, uri: 'content://media/$name');
  }

  @override
  Future<GatewayResult> savePhoto(String path, String name) async {
    savedPath = path;
    calls.add('photos:$name');
    return GatewayResult(answer);
  }

  @override
  Future<GatewayResult> export(String path, String name, String mime) async {
    savedPath = path;
    calls.add('export:$name');
    return GatewayResult(answer);
  }

  @override
  Future<bool> open(String uri, String mime) async => hasOpened = true;

  @override
  Future<bool> openPhotos() async => hasOpened = true;

  @override
  Future<void> openSettings() async => hasOpenedSettings = true;
}

SaveSource saveSource(
  File file, {
  String name = 'report.pdf',
  String mime = 'application/pdf',
  bool isImage = false,
  bool isLocal = true,
  Completer<void>? gate,
  Object? failure,
  List<File>? released,
}) => SaveSource(
  key: file.path,
  name: name,
  mime: mime,
  isImage: isImage,
  local: () async => isLocal ? file : null,
  download: (onProgress, cancel) async {
    onProgress(0.5);
    if (gate != null) {
      await Future.any([gate.future, cancel.whenCancel]);
      if (cancel.isCancelled) throw const FileSystemException('cancelled');
    }
    if (failure != null) throw failure;
    return file;
  },
  release: released == null ? null : (f) async => released.add(f),
);
