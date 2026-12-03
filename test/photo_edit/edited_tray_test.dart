import 'dart:io';

import 'package:connectum/core/utils/attachment_tag.dart';
import 'package:connectum/data/e2e/e2e_models.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/attachment_repository.dart';
import 'package:connectum/data/repositories/attachment_sender.dart';
import 'package:connectum/data/repositories/e2e_repository.dart';
import 'package:connectum/data/repositories/message_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

// Fakes only: no server, no socket, no phone.

const _mb = 1024 * 1024;

PickedAttachment _photo(String name, {int bytes = 3 * _mb, String? path}) =>
    PickedAttachment(
      kind: 'image',
      path: path ?? '/tmp/$name',
      name: name,
      mime: 'image/jpeg',
      bytes: bytes,
      modifiedMs: 1,
    );

PickedAttachment _edited(String name, {int bytes = 1 * _mb, String? path}) =>
    _photo(name, bytes: bytes, path: path ?? '/tmp/edited-$name');

class _Messages extends Fake implements MessageRepository {
  AttachMode? mode = AttachMode.plain;

  @override
  String lastBlock = '';

  final sent = <List<AttachmentTag>>[];

  @override
  Future<AttachMode?> attachMode(String convId) async => mode;

  @override
  Future<SendResult> sendAttachments(
    String convId,
    String words,
    List<AttachmentTag> files, {
    String? replyTo,
  }) async {
    sent.add(files);
    return SendResult.queued;
  }
}

class _Attachments extends Fake implements AttachmentRepository {
  final uploaded = <PickedAttachment>[];
  final sealed = <String>[];
  var _seq = 0;

  @override
  Future<UploadedFile> upload(
    PickedAttachment image, {
    required void Function(double progress) onProgress,
    required CancelToken cancel,
  }) async {
    uploaded.add(image);
    onProgress(1);
    return UploadedFile(url: '/uploads/p-${_seq++}.jpg', type: image.mime);
  }

  @override
  void checkBlobSize(PickedAttachment file) {}

  @override
  Future<Uint8List> readBytes(PickedAttachment file) async {
    sealed.add(file.path);
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<UploadedFile> uploadBlob(
    Uint8List blob, {
    required void Function(double progress) onProgress,
    required CancelToken cancel,
    required bool isImage,
  }) async {
    onProgress(1);
    return UploadedFile(
      url: '/uploads/b-${_seq++}.e2e',
      type: AttachmentRepository.blobMime,
    );
  }
}

class _E2e extends Fake implements E2eRepository {
  @override
  Future<E2eEncryptedFile> encryptFile(List<int> bytes) async =>
      E2eEncryptedFile(ciphertext: [9, 9, 9], key: 'key', iv: 'iv');
}

void main() {
  late AttachmentTray tray;
  late PendingUpload up;

  setUp(() {
    tray = AttachmentTray()..add([_photo('a.heic'), _photo('b.jpg')]);
    up = tray.items.first;
  });

  group('replacing the file', () {
    test('an edit takes the same place and keeps the picked file', () {
      final picked = up.file;
      expect(
        tray.applyEdit(up, PhotoEditResult.edited(_edited('a.jpg'))),
        isNull,
      );
      expect(tray.items.first, same(up));
      expect(up.file.name, 'a.jpg');
      expect(up.file.bytes, 1 * _mb);
      expect(up.file.path, '/tmp/edited-a.jpg');
      expect(up.isEdited, isTrue);
      expect(up.original, same(picked));
      expect(tray.totalBytes, 1 * _mb + 3 * _mb);
      expect(tray.items.map((u) => u.id), ['u0', 'u1']);
    });

    test('a second edit replaces the first, still keeping the picked file', () {
      final picked = up.file;
      tray.applyEdit(
        up,
        PhotoEditResult.edited(_edited('a.jpg', path: '/tmp/e1')),
      );
      tray.applyEdit(
        up,
        PhotoEditResult.edited(_edited('a.jpg', path: '/tmp/e2')),
      );
      expect(up.file.path, '/tmp/e2');
      expect(up.original, same(picked));
    });

    test('restore puts the picked file back', () {
      final picked = up.file;
      tray.applyEdit(up, PhotoEditResult.edited(_edited('a.jpg')));
      expect(tray.applyEdit(up, const PhotoEditResult.restore()), isNull);
      expect(up.file, same(picked));
      expect(up.isEdited, isFalse);
      expect(tray.totalBytes, 6 * _mb);
    });

    test('what was uploaded of the old file is forgotten', () {
      up.uploaded = const UploadedFile(
        url: '/uploads/old.jpg',
        type: 'image/jpeg',
      );
      up.isReady.value = true;
      up.isFailed.value = true;
      up.error.value = 'x';
      tray.applyEdit(up, PhotoEditResult.edited(_edited('a.jpg')));
      expect(up.uploaded, isNull);
      expect(up.isReady.value, isFalse);
      expect(up.isFailed.value, isFalse);
      expect(up.error.value, isNull);
    });
  });

  group('who can edit', () {
    test('a photo that nothing is sending can', () {
      expect(tray.canEdit(up), isTrue);
    });

    test('not a photo on its way, not while sending, not a document', () {
      up.isUploading.value = true;
      expect(tray.canEdit(up), isFalse);
      expect(
        tray.applyEdit(up, PhotoEditResult.edited(_edited('a.jpg'))),
        AttachmentTray.editBusyNotice,
      );
      expect(up.file.name, 'a.heic');
      up.isUploading.value = false;
      tray.isSending.value = true;
      expect(tray.canEdit(up), isFalse);
      expect(
        tray.applyEdit(up, PhotoEditResult.edited(_edited('a.jpg'))),
        AttachmentTray.busyNotice,
      );
      tray.isSending.value = false;
      final doc = AttachmentTray()
        ..add([
          const PickedAttachment(
            kind: 'file',
            path: '/tmp/x.pdf',
            name: 'x.pdf',
            mime: 'application/pdf',
            bytes: 10,
            modifiedMs: 1,
          ),
        ]);
      expect(doc.canEdit(doc.items.first), isFalse);
    });
  });

  group('the size rules again', () {
    test('a copy over the kind limit is refused with the usual sentence', () {
      final big = AttachmentRepository.limitOf('image') + 1;
      final said = tray.applyEdit(
        up,
        PhotoEditResult.edited(_edited('a.jpg', bytes: big)),
      );
      expect(
        said,
        '"a.jpg" is too big (at most ${AttachmentRepository.limitText('image')} for this kind of file).',
      );
      expect(up.isEdited, isFalse);
      expect(up.file.name, 'a.heic');
    });

    test('the limit of an edit counts the others in the 100 MB total', () {
      final t = AttachmentTray();
      final limit = AttachmentRepository.limitOf('image');
      // Twelve other photos would not fit; fill the total with big ones.
      final others = <PickedAttachment>[];
      var n = 0;
      while (others.length < 9 &&
          (n + 1) * limit <= AttachmentTray.maxTotalBytes - limit) {
        others.add(_photo('o$n.jpg', bytes: limit, path: '/tmp/o$n'));
        n++;
      }
      t.add([...others, _photo('mine.jpg', bytes: 1 * _mb, path: '/tmp/mine')]);
      final mine = t.items.last;
      final room =
          AttachmentTray.maxTotalBytes - (t.totalBytes - mine.file.bytes);
      expect(t.editLimitFor(mine), room < limit ? room : limit);
      if (room < limit) {
        final said = t.applyEdit(
          mine,
          PhotoEditResult.edited(_edited('mine.jpg', bytes: room + 1)),
        );
        expect(said, contains('one message carries at most 100 MB in all'));
        expect(mine.isEdited, isFalse);
      }
    });

    test('a smaller copy always fits, and the total follows it', () {
      expect(tray.editLimitFor(up), AttachmentRepository.limitOf('image'));
      tray.applyEdit(up, PhotoEditResult.edited(_edited('a.jpg', bytes: 10)));
      expect(tray.totalBytes, 10 + 3 * _mb);
    });
  });

  group('the files', () {
    late Directory dir;
    late File picked;
    late File edited;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('edited_tray');
      picked = File('${dir.path}/p.jpg')..writeAsBytesSync([1]);
      edited = File('${dir.path}/e.jpg')..writeAsBytesSync([2]);
      tray = AttachmentTray()
        ..add([_photo('p.jpg', bytes: 1, path: picked.path)]);
      up = tray.items.first;
      tray.applyEdit(
        up,
        PhotoEditResult.edited(_edited('p.jpg', bytes: 1, path: edited.path)),
      );
    });

    tearDown(() => dir.deleteSync(recursive: true));

    testWidgets('both are deleted when the item is removed', (tester) async {
      await tester.runAsync(() async {
        expect(tray.remove(up), isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(picked.existsSync(), isFalse);
        expect(edited.existsSync(), isFalse);
      });
    });

    testWidgets('both are deleted when the tray is cleared', (tester) async {
      await tester.runAsync(() async {
        tray.clear();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(picked.existsSync(), isFalse);
        expect(edited.existsSync(), isFalse);
      });
    });

    testWidgets('both stay while the item is in the tray', (tester) async {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(picked.existsSync(), isTrue);
        expect(edited.existsSync(), isTrue);
      });
    });

    testWidgets('restoring deletes the edited copy and keeps the picked', (
      tester,
    ) async {
      await tester.runAsync(() async {
        tray.applyEdit(up, const PhotoEditResult.restore());
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(edited.existsSync(), isFalse);
        expect(picked.existsSync(), isTrue);
      });
    });

    testWidgets('a photo never edited keeps its file on removal', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final other = File('${dir.path}/o.jpg')..writeAsBytesSync([3]);
        final t = AttachmentTray()
          ..add([_photo('o.jpg', bytes: 1, path: other.path)]);
        t.remove(t.items.first);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(other.existsSync(), isTrue);
      });
    });
  });

  group('sending an edited photo', () {
    late _Messages messages;
    late _Attachments attachments;
    late AttachmentSender sender;

    setUp(() {
      messages = _Messages();
      attachments = _Attachments();
      sender = AttachmentSender(
        messages: messages,
        attachments: attachments,
        e2e: _E2e(),
      );
      tray.applyEdit(up, PhotoEditResult.edited(_edited('a.jpg', bytes: 777)));
    });

    test('a plain message uploads the edited file and tags it', () async {
      final failed = await sender.sendTray(tray.items.toList(), 'dm:bob');
      expect(failed, 0);
      expect(
        attachments.uploaded.map((f) => f.path),
        containsAll(['/tmp/edited-a.jpg', '/tmp/b.jpg']),
      );
      expect(
        attachments.uploaded.map((f) => f.path),
        isNot(contains('/tmp/a.heic')),
      );
      final tags = messages.sent.single;
      expect(tags.map((t) => t.name), ['a.jpg', 'b.jpg']);
      expect(tags.first.size, AttachmentTag.sizeText(777));
      expect(tags.first.type, 'image/jpeg');
      expect(tags.first.e2eKey, isNull);
    });

    test('an encrypted chat seals the edited file at send', () async {
      messages.mode = AttachMode.encrypted;
      final failed = await sender.sendTray(tray.items.toList(), 'dm:bob');
      expect(failed, 0);
      expect(attachments.uploaded, isEmpty);
      expect(
        attachments.sealed,
        containsAll(['/tmp/edited-a.jpg', '/tmp/b.jpg']),
      );
      final tags = messages.sent.single;
      expect(tags.first.name, 'a.jpg');
      expect(tags.first.e2eKey, isNotNull);
    });

    test('an edit after a failed send is uploaded afresh', () async {
      up.uploaded = const UploadedFile(
        url: '/uploads/old.jpg',
        type: 'image/jpeg',
      );
      tray.applyEdit(
        up,
        PhotoEditResult.edited(_edited('a.jpg', bytes: 555, path: '/tmp/e2')),
      );
      await sender.sendTray(tray.items.toList(), 'dm:bob');
      expect(attachments.uploaded.map((f) => f.path), contains('/tmp/e2'));
      expect(messages.sent.single.first.url, isNot('/uploads/old.jpg'));
    });
  });
}
