import 'dart:async';

import 'package:connectum/core/utils/attachment_tag.dart';
import 'package:connectum/data/e2e/e2e_models.dart';
import 'package:connectum/data/models/attachment_tray.dart';
import 'package:connectum/data/repositories/attachment_repository.dart';
import 'package:connectum/data/repositories/attachment_sender.dart';
import 'package:connectum/data/repositories/e2e_repository.dart';
import 'package:connectum/data/repositories/message_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

// Fakes only: no server, no socket, no phone.

class _Messages extends Fake implements MessageRepository {
  AttachMode? mode = AttachMode.plain;
  SendResult result = SendResult.queued;

  @override
  String lastBlock = '';

  final sent =
      <
        ({
          String conv,
          String words,
          List<AttachmentTag> files,
          String? replyTo,
        })
      >[];

  @override
  Future<AttachMode?> attachMode(String convId) async => mode;

  @override
  Future<SendResult> sendAttachments(
    String convId,
    String words,
    List<AttachmentTag> files, {
    String? replyTo,
  }) async {
    sent.add((conv: convId, words: words, files: files, replyTo: replyTo));
    return result;
  }
}

class _Attachments extends Fake implements AttachmentRepository {
  final failing = <String, AttachmentException>{};
  final plainUploads = <String>[];
  final blobUploads = <String>[];
  final gates = <String, Completer<void>>{};
  var inFlight = 0;
  var peak = 0;
  var _seq = 0;
  String? _lastBlobName;

  Completer<void>? hold;

  @override
  Future<UploadedFile> upload(
    PickedAttachment image, {
    required void Function(double progress) onProgress,
    required CancelToken cancel,
  }) async {
    inFlight++;
    peak = peak < inFlight ? inFlight : peak;
    try {
      await hold?.future;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final e = failing[image.name];
      if (e != null) throw e;
      plainUploads.add(image.name);
      onProgress(1);
      return UploadedFile(
        url: '/uploads/plain-${_seq++}.pdf',
        type: image.mime,
      );
    } finally {
      inFlight--;
    }
  }

  @override
  void checkBlobSize(PickedAttachment file) {}

  @override
  Future<Uint8List> readBytes(PickedAttachment file) async {
    _lastBlobName = file.name;
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<UploadedFile> uploadBlob(
    Uint8List blob, {
    required void Function(double progress) onProgress,
    required CancelToken cancel,
    required bool isImage,
  }) async {
    blobUploads.add(_lastBlobName ?? '?');
    onProgress(1);
    return UploadedFile(
      url: '/uploads/blob-${_seq++}.e2e',
      type: AttachmentRepository.blobMime,
    );
  }
}

class _E2e extends Fake implements E2eRepository {
  var _n = 0;

  @override
  Future<E2eEncryptedFile> encryptFile(List<int> bytes) async {
    _n++;
    return E2eEncryptedFile(ciphertext: [9, 9, 9], key: 'key$_n', iv: 'iv$_n');
  }
}

PickedAttachment _file(String name, {String kind = 'file'}) => PickedAttachment(
  kind: kind,
  path: '/tmp/$name',
  name: name,
  mime: kind == 'image' ? 'image/jpeg' : 'application/pdf',
  bytes: 1500,
  modifiedMs: 1,
);

void main() {
  late _Messages messages;
  late _Attachments attachments;
  late AttachmentSender sender;
  late AttachmentTray tray;

  setUp(() {
    messages = _Messages();
    attachments = _Attachments();
    sender = AttachmentSender(
      messages: messages,
      attachments: attachments,
      e2e: _E2e(),
    );
    tray = AttachmentTray();
  });

  Future<int> send({String words = '', String? replyTo}) => sender.sendTray(
    tray.items.toList(),
    'dm:ana',
    words: words,
    replyTo: replyTo,
  );

  test(
    'one press, one message: words and the files in the tray order',
    () async {
      tray.add([_file('a.jpg', kind: 'image'), _file('b.pdf'), _file('c.pdf')]);
      expect(await send(words: 'look'), 0);
      expect(messages.sent, hasLength(1));
      final m = messages.sent.single;
      expect(m.words, 'look');
      expect(m.files.map((f) => f.name), ['a.jpg', 'b.pdf', 'c.pdf']);
      expect(m.files.map((f) => f.kind), ['image', 'file', 'file']);
      expect(m.files.every((f) => f.url.startsWith('/uploads/')), isTrue);
    },
  );

  test('no words, and a reply, still one message', () async {
    tray.add([_file('a.jpg', kind: 'image'), _file('b.jpg', kind: 'image')]);
    expect(await send(replyTo: '42'), 0);
    expect(messages.sent.single.words, '');
    expect(messages.sent.single.replyTo, '42');
  });

  test('a single file with no words is one message with one tag', () async {
    tray.add([_file('a.pdf')]);
    await send();
    final m = messages.sent.single;
    expect(
      AttachmentMessage.compose(m.words, [m.files.single.build()]),
      m.files.single.build(),
    );
  });

  test('uploads run three at a time, never more', () async {
    tray.add([for (var i = 0; i < 8; i++) _file('f$i.pdf')]);
    expect(await send(), 0);
    expect(attachments.peak, 3);
    expect(attachments.plainUploads, hasLength(8));
    expect(AttachmentSender.parallel, 3);
  });

  test('nothing is uploaded before send, and nothing goes out early', () async {
    tray.add([_file('a.pdf'), _file('b.pdf')]);
    expect(attachments.plainUploads, isEmpty);
    expect(messages.sent, isEmpty);
    expect(tray.items.every((u) => !u.isReady.value), isTrue);
  });

  test(
    'one upload fails: nothing is sent, the file keeps its reason',
    () async {
      tray.add([_file('a.pdf'), _file('bad.pdf'), _file('c.pdf')]);
      attachments.failing['bad.pdf'] = const AttachmentException(
        'The server refused it.',
      );
      expect(await send(words: 'x'), 1);
      expect(messages.sent, isEmpty);
      final bad = tray.items.firstWhere((u) => u.file.name == 'bad.pdf');
      expect(bad.isFailed.value, isTrue);
      expect(bad.error.value, 'The server refused it.');
      expect(bad.isUploading.value, isFalse);
      final good = tray.items.firstWhere((u) => u.file.name == 'a.pdf');
      expect(good.isReady.value, isTrue);
      expect(tray.items, hasLength(3));
    },
  );

  test('the sentence for failures', () {
    expect(
      AttachmentSender.failedText(2),
      '2 files could not be uploaded. Try again, or remove them; nothing was sent.',
    );
    expect(
      AttachmentSender.failedText(1),
      '1 file could not be uploaded. Try again, or remove it; nothing was sent.',
    );
  });

  test('retry uploads only what failed, then sends once', () async {
    tray.add([_file('a.pdf'), _file('bad.pdf')]);
    attachments.failing['bad.pdf'] = const AttachmentException('Nope.');
    expect(await send(), 1);
    attachments.plainUploads.clear();
    attachments.failing.clear();
    expect(await send(), 0);
    expect(attachments.plainUploads, ['bad.pdf']);
    expect(messages.sent, hasLength(1));
    expect(messages.sent.single.files.map((f) => f.name), ['a.pdf', 'bad.pdf']);
  });

  test('removing the failed file lets the rest go', () async {
    tray.add([_file('a.pdf'), _file('bad.pdf')]);
    attachments.failing['bad.pdf'] = const AttachmentException('Nope.');
    await send();
    tray.remove(tray.items.firstWhere((u) => u.file.name == 'bad.pdf'));
    expect(await send(), 0);
    expect(messages.sent.single.files.map((f) => f.name), ['a.pdf']);
  });

  test('a blocked chat throws and uploads nothing', () async {
    messages
      ..mode = null
      ..lastBlock = 'No keys yet';
    tray.add([_file('a.pdf')]);
    await expectLater(
      send(),
      throwsA(
        isA<AttachmentException>().having(
          (e) => e.message,
          'message',
          'No keys yet',
        ),
      ),
    );
    expect(attachments.plainUploads, isEmpty);
    expect(messages.sent, isEmpty);
  });

  test(
    'the message itself refused: the files stay uploaded for a retry',
    () async {
      messages.result = SendResult.blocked;
      messages.lastBlock = 'Blocked';
      tray.add([_file('a.pdf')]);
      await expectLater(send(), throwsA(isA<AttachmentException>()));
      expect(tray.items.single.isReady.value, isTrue);
      messages.result = SendResult.queued;
      expect(await send(), 0);
      expect(attachments.plainUploads, ['a.pdf']);
    },
  );

  test('a removed file is not uploaded and the message waits', () async {
    tray.add([_file('a.pdf'), _file('b.pdf')]);
    final gone = tray.items.last;
    tray.remove(gone);
    expect(await send(), 0);
    expect(messages.sent.single.files.map((f) => f.name), ['a.pdf']);
  });

  group('end to end', () {
    test(
      'each file is sealed alone with its own key and iv, in its own tag',
      () async {
        messages.mode = AttachMode.encrypted;
        tray.add([
          _file('a.pdf'),
          _file('b.pdf'),
          _file('c.jpg', kind: 'image'),
        ]);
        expect(await send(words: 'secret'), 0);
        final files = messages.sent.single.files;
        expect(files.every((f) => f.isEncrypted), isTrue);
        expect({for (final f in files) f.e2eKey}, hasLength(3));
        expect({for (final f in files) f.e2eIv}, hasLength(3));
        expect(files.every((f) => f.url.endsWith('.e2e')), isTrue);
        expect(attachments.plainUploads, isEmpty);
        expect(attachments.blobUploads, hasLength(3));
        expect(files.map((f) => f.name), ['a.pdf', 'b.pdf', 'c.jpg']);
      },
    );

    test(
      'plain upload, then the chat turns encrypted: uploaded again sealed',
      () async {
        tray.add([_file('a.pdf'), _file('b.pdf')]);
        messages.result = SendResult.blocked;
        await expectLater(send(), throwsA(isA<AttachmentException>()));
        expect(attachments.plainUploads, hasLength(2));
        messages
          ..result = SendResult.queued
          ..mode = AttachMode.encrypted;
        expect(await send(), 0);
        expect(attachments.blobUploads, hasLength(2));
        expect(messages.sent.last.files.every((f) => f.isEncrypted), isTrue);
        expect(
          messages.sent.last.files.every((f) => f.url.endsWith('.e2e')),
          isTrue,
        );
      },
    );

    test(
      'sealed, then the chat is plain: the key is dropped, uploaded plain',
      () async {
        messages.mode = AttachMode.encrypted;
        tray.add([_file('a.pdf')]);
        messages.result = SendResult.blocked;
        await expectLater(send(), throwsA(isA<AttachmentException>()));
        messages
          ..result = SendResult.queued
          ..mode = AttachMode.plain;
        expect(await send(), 0);
        final f = messages.sent.last.files.single;
        expect(f.isEncrypted, isFalse);
        expect(f.e2eKey, isNull);
        expect(f.url.endsWith('.e2e'), isFalse);
        expect(attachments.plainUploads, ['a.pdf']);
      },
    );
  });
}
