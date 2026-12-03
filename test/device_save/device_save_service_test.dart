import 'dart:async';
import 'dart:io';

import 'package:connectum/data/device_save/device_save_gateway.dart';
import 'package:connectum/data/device_save/device_save_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/save_fakes.dart';

void main() {
  late Directory temp;
  late File file;
  late FakeSaveGateway gateway;
  var isOnline = true;
  late DeviceSaveService service;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('save');
    file = File('${temp.path}/0abc.pdf')..writeAsStringSync('content');
    gateway = FakeSaveGateway();
    isOnline = true;
    service = DeviceSaveService(isOnline: () => isOnline, gateway: gateway);
  });
  tearDown(() => temp.deleteSync(recursive: true));

  test('Android: a document to Downloads, a picture to the gallery', () async {
    final doc = await service.save(saveSource(file));
    expect(doc.status, SaveStatus.saved);
    expect(doc.place, SavePlace.downloads);
    final photo = await service.save(
      saveSource(file, name: 'me.jpg', mime: 'image/jpeg', isImage: true),
    );
    expect(photo.place, SavePlace.pictures);
    expect(gateway.calls, [
      'downloads:report.pdf:application/pdf',
      'pictures:me.jpg:image/jpeg',
    ]);
    expect(gateway.savedPath, file.path);
    expect(await service.openSaved(photo), isTrue);
  });

  test('a name already there is not overwritten', () async {
    gateway.folders[SaveFolder.downloads]!.add('report.pdf');
    expect((await service.save(saveSource(file))).name, 'report (1).pdf');
    expect((await service.save(saveSource(file))).name, 'report (2).pdf');
  });

  test('a name from a message never becomes a path', () async {
    final result = await service.save(
      saveSource(file, name: '../../.ssh/authorized_keys'),
    );
    expect(result.name, 'authorized_keys.pdf');
  });

  test('a refused permission is told and remembered', () async {
    gateway.isAllowed = false;
    final result = await service.save(saveSource(file));
    expect(result.status, SaveStatus.denied);
    expect(gateway.calls, isEmpty);
    expect(service.job(file.path).isDenied.value, isTrue);
  });

  test('offline: a cached file saves, one that is not says so', () async {
    isOnline = false;
    expect((await service.save(saveSource(file))).status, SaveStatus.saved);
    final result = await service.save(saveSource(file, isLocal: false));
    expect(result.status, SaveStatus.offline);
    expect(gateway.calls, hasLength(1));
  });

  test('a failed download or a platform error is a failure', () async {
    final result = await service.save(
      saveSource(file, isLocal: false, failure: const FileSystemException()),
    );
    expect(result.status, SaveStatus.failed);
    gateway.failure = const FileSystemException('full');
    expect((await service.save(saveSource(file))).status, SaveStatus.failed);
    expect(service.job(file.path).isBusy.value, isFalse);
  });

  test('progress while fetching, one save at a time, and cancel', () async {
    final released = <File>[];
    final source = saveSource(
      file,
      isLocal: false,
      gate: Completer<void>(),
      released: released,
    );
    final saving = service.save(source);
    await Future<void>.delayed(Duration.zero);
    final job = service.job(file.path);
    expect(job.isBusy.value, isTrue);
    expect(job.progress.value, 0.5);
    expect((await service.save(source)).status, SaveStatus.busy);
    service.cancel(file.path);
    expect((await saving).status, SaveStatus.cancelled);
    expect(job.isBusy.value, isFalse);
    expect(gateway.calls, isEmpty);
  });

  test('a temporary decrypted copy is removed after the save', () async {
    final released = <File>[];
    await service.save(saveSource(file, released: released));
    expect(released, [file]);
  });

  test('a large file reaches the platform as a path', () async {
    final big = File('${temp.path}/big.mp4');
    // 300 MB, sparse: nothing is written for the gap.
    big.openSync(mode: FileMode.write)
      ..setPositionSync(300 * 1024 * 1024)
      ..writeByteSync(1)
      ..closeSync();
    final before = ProcessInfo.currentRss;
    final result = await service.save(
      saveSource(big, name: 'big.mp4', mime: 'video/mp4'),
    );
    expect(result.status, SaveStatus.saved);
    expect(gateway.savedPath, big.path);
    // Nowhere near the file's size was read into memory.
    expect(ProcessInfo.currentRss - before, lessThan(100 * 1024 * 1024));
  });

  test('iOS: pictures to Photos, other files to the share sheet', () async {
    final ios = FakeSaveGateway(isAndroid: false);
    final s = DeviceSaveService(isOnline: () => true, gateway: ios);
    final photo = await s.save(
      saveSource(file, name: 'me.jpg', mime: 'image/jpeg', isImage: true),
    );
    expect(photo.place, SavePlace.photos);
    expect(photo.status, SaveStatus.saved);
    final doc = await s.save(saveSource(file));
    expect(doc.status, SaveStatus.exported);
    ios.answer = GatewayStatus.cancelled;
    expect((await s.save(saveSource(file))).status, SaveStatus.cancelled);
    ios.answer = GatewayStatus.denied;
    expect(
      (await s.save(saveSource(file, name: 'a.png', mime: 'image/png'))).status,
      SaveStatus.denied,
    );
    expect(ios.calls, [
      'photos:me.jpg',
      'export:report.pdf',
      'export:report.pdf',
      'photos:a.png',
    ]);
  });
}
