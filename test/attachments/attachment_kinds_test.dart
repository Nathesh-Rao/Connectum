import 'dart:io';
import 'dart:typed_data';

import 'package:connectum/core/utils/attachment_kinds.dart';
import 'package:connectum/data/models/attachment_tray.dart';
import 'package:connectum/data/models/pending_upload.dart';
import 'package:connectum/data/repositories/attachment_repository.dart';
import 'package:connectum/data/repositories/attachment_sender.dart';
import 'package:connectum/data/repositories/conversation_repository.dart';
import 'package:connectum/data/repositories/e2e_repository.dart';
import 'package:connectum/data/repositories/message_repository.dart';
import 'package:connectum/data/repositories/share_repository.dart';
import 'package:connectum/core/utils/attachment_tag.dart';
import 'package:connectum/data/e2e/e2e_models.dart';
import 'package:connectum/data/socket/socket_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_socket.dart';

// Real files in a temp folder, real describeFile; no server, no socket.

class _Messages extends Fake implements MessageRepository {
  AttachMode? mode = AttachMode.plain;
  final sent = <List<AttachmentTag>>[];

  @override
  String lastBlock = '';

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

class _Uploads extends Fake implements AttachmentRepository {
  final plain = <PickedAttachment>[];
  final blobs = <Uint8List>[];

  @override
  Future<UploadedFile> upload(
    PickedAttachment image, {
    required void Function(double progress) onProgress,
    required CancelToken cancel,
  }) async {
    plain.add(image);
    return UploadedFile(url: '/uploads/a${plain.length}.txt', type: image.mime);
  }

  @override
  void checkBlobSize(PickedAttachment file) {}

  @override
  Future<Uint8List> readBytes(PickedAttachment file) async =>
      Uint8List.fromList([1, 2, 3]);

  @override
  Future<UploadedFile> uploadBlob(
    Uint8List blob, {
    required void Function(double progress) onProgress,
    required CancelToken cancel,
    required bool isImage,
  }) async {
    blobs.add(blob);
    return const UploadedFile(
      url: '/uploads/b.e2e',
      type: AttachmentRepository.blobMime,
    );
  }
}

class _E2e extends Fake implements E2eRepository {
  @override
  Future<E2eEncryptedFile> encryptFile(List<int> bytes) async =>
      E2eEncryptedFile(ciphertext: [9, 9, 9], key: 'k', iv: 'i');
}

void main() {
  late Directory dir;
  late AttachmentRepository repo;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('attach_kinds');
    repo = AttachmentRepository(FakeStore());
  });
  tearDown(() => dir.deleteSync(recursive: true));

  String write(String name, List<int> bytes) {
    final f = File('${dir.path}/$name')..writeAsBytesSync(bytes);
    return f.path;
  }

  Future<Object> run(String name, List<int> bytes) async {
    try {
      return await repo.describeFile(write(name, bytes), name);
    } on AttachmentException catch (e) {
      return e;
    }
  }

  const text = [104, 105, 10, 0xE2, 0x9C, 0x93]; // "hi\n✓"
  const pdf = [0x25, 0x50, 0x44, 0x46, 0x2D, 1];
  const zip = [0x50, 0x4B, 0x03, 0x04, 0, 0];
  const binary = [0, 1, 2, 0xFF, 0xFE, 0];
  const png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

  group('describeFile: the kinds the server takes', () {
    test('every text kind goes as text/plain with its own name', () async {
      for (final n in [
        'notes.md',
        'README.markdown',
        'data.csv',
        'data.tsv',
        'config.json',
        'memo.rtf',
        'run.log',
        'a.yaml',
        'a.yml',
        'Plain.TXT',
      ]) {
        final r = await run(n, text);
        expect(
          r,
          isA<PickedAttachment>()
              .having((p) => p.mime, 'mime', 'text/plain')
              .having((p) => p.kind, 'kind', 'file')
              .having((p) => p.name, 'name', n),
          reason: n,
        );
      }
    });

    test('pdf and the three Office kinds keep their own types', () async {
      expect(
        await run('a.pdf', pdf),
        isA<PickedAttachment>().having(
          (p) => p.mime,
          'mime',
          'application/pdf',
        ),
      );
      for (final n in ['a.docx', 'a.xlsx', 'a.pptx']) {
        expect(
          await run(n, zip),
          isA<PickedAttachment>().having(
            (p) => p.mime,
            'mime',
            startsWith('application/vnd.openxmlformats'),
          ),
          reason: n,
        );
      }
    });

    test('a picture is still an image', () async {
      expect(
        await run('a.png', png),
        isA<PickedAttachment>().having((p) => p.kind, 'kind', 'image'),
      );
    });
  });

  group('describeFile: what stays refused, and why', () {
    Future<String> why(String name) async {
      final r = await run(name, text);
      expect(r, isA<AttachmentException>(), reason: name);
      return (r as AttachmentException).message;
    }

    test('scripts and installers can run code', () async {
      for (final n in [
        'a.apk',
        'a.exe',
        'a.msi',
        'a.bat',
        'a.cmd',
        'a.sh',
        'a.jar',
        'a.dmg',
        'a.app',
        'a.js',
      ]) {
        expect(await why(n), contains('can run code'), reason: n);
      }
    });

    test('html, svg and xml open as a web page', () async {
      for (final n in ['a.html', 'a.htm', 'a.svg', 'a.xml']) {
        expect(await why(n), contains('web page'), reason: n);
      }
    });

    test('archives and old Office are not taken by the server', () async {
      expect(await why('a.zip'), contains('archive'));
      expect(await why('a.doc'), contains('.docx'));
      expect(await why('a.xls'), contains('.xlsx'));
      expect(await why('a.ppt'), contains('.pptx'));
    });

    test('video and sound stay out; an unknown kind gets the list', () async {
      expect(await why('a.mp4'), contains('video or sound'));
      expect(await why('a.mp3'), contains('video or sound'));
      expect(await why('a.zzz'), AttachmentKinds.onlyDocuments);
    });

    test('the sentence names the file', () async {
      expect(await why('a.exe'), startsWith('"a.exe"'));
    });
  });

  group('the bytes must be what the name says', () {
    test('a binary file renamed .md, .csv, .json or .txt is refused', () async {
      for (final n in ['a.md', 'a.csv', 'a.json', 'a.txt', 'a.rtf']) {
        final r = await run(n, binary);
        expect(
          r,
          isA<AttachmentException>().having(
            (e) => e.message,
            'message',
            allOf(startsWith('"$n"'), contains('plain text')),
          ),
          reason: n,
        );
      }
    });

    test('text with a NUL byte or broken UTF-8 is refused', () async {
      expect(await run('a.md', [104, 0, 105]), isA<AttachmentException>());
      expect(await run('a.md', [104, 0xC3]), isA<AttachmentException>());
      expect(await run('a.md', [0xC3, 0x28]), isA<AttachmentException>());
    });

    test(
      'a text file renamed .docx, .xlsx, .pptx or .pdf is refused',
      () async {
        for (final n in ['a.docx', 'a.xlsx', 'a.pptx', 'a.pdf']) {
          expect(await run(n, text), isA<AttachmentException>(), reason: n);
        }
        expect(await run('a.zip', text), isA<AttachmentException>());
      },
    );

    test('the whole file is read, not only its start', () async {
      final late = [for (var i = 0; i < 20000; i++) 65, 0xFF];
      expect(await run('a.md', late), isA<AttachmentException>());
    });

    test('a text file bigger than 20 MB is refused', () async {
      final big = List<int>.filled(20 * 1024 * 1024 + 1, 65);
      final r = await run('a.csv', big);
      expect(
        r,
        isA<AttachmentException>().having(
          (e) => e.message,
          'm',
          contains('20 MB'),
        ),
      );
    });

    test('an empty file is refused', () async {
      expect(await run('a.md', const []), isA<AttachmentException>());
    });
  });

  group('per-kind limits', () {
    test('the table holds the server numbers', () {
      expect(AttachmentRepository.limitOf('file'), 20 * 1024 * 1024);
      expect(AttachmentRepository.limitOf('image'), 8 * 1024 * 1024);
      expect(AttachmentRepository.limitOf('audio'), 8 * 1024 * 1024);
      expect(AttachmentRepository.limitOf('video'), 25 * 1024 * 1024);
      for (final k in AttachmentKinds.all) {
        expect(k.maxBytes, AttachmentKinds.limitOfTagKind(k.tagKind));
      }
    });

    test('a picture over 8 MB is refused', () async {
      final big = [...png, ...List<int>.filled(8 * 1024 * 1024, 0)];
      expect(await run('a.png', big), isA<AttachmentException>());
    });

    test('no kind the picker offers can be a video or sound', () {
      final offered = AttachmentKinds.documentExtensions;
      for (final e in ['mp4', 'mov', 'mp3', 'm4a', 'wav', 'webm', 'ogg']) {
        expect(offered, isNot(contains(e)));
      }
    });

    test('nothing that can run or open as a page is on the list', () {
      for (final e in [
        'apk', 'exe', 'msi', 'bat', 'cmd', 'sh', 'jar', 'dmg', 'app', //
        'html', 'htm', 'svg', 'xml', 'js', 'zip', 'doc', 'xls', 'ppt',
      ]) {
        expect(AttachmentKinds.ofExtension(e), isNull, reason: e);
      }
    });
  });

  group('a mixed tray', () {
    test('what is good goes in, what is not is named once', () async {
      final tray = AttachmentTray();
      final good = <PickedAttachment>[];
      final refused = <AttachRefusal>[];
      final files = {
        'notes.md': text,
        'data.csv': text,
        'cfg.json': text,
        'a.pdf': pdf,
        'bad.md': binary,
        'tool.exe': text,
        'page.html': text,
        'pack.zip': zip,
      };
      for (final e in files.entries) {
        try {
          good.add(await repo.describeFile(write(e.key, e.value), e.key));
        } on AttachmentException catch (x) {
          refused.add(AttachRefusal(e.key, x.message));
        }
      }
      final notice = tray.add(good);
      expect(tray.items.map((u) => u.file.name), [
        'notes.md',
        'data.csv',
        'cfg.json',
        'a.pdf',
      ]);
      expect(notice, isNull);
      expect(refused.map((r) => r.name), [
        'bad.md',
        'tool.exe',
        'page.html',
        'pack.zip',
      ]);
    });

    test('the tray judges size by the kind', () {
      final tray = AttachmentTray();
      PickedAttachment f(String name, String kind, int bytes) =>
          PickedAttachment(
            kind: kind,
            path: '/x/$name',
            name: name,
            mime: kind == 'image' ? 'image/png' : 'text/plain',
            bytes: bytes,
            modifiedMs: 1,
          );
      final notice = tray.add([
        f('ok.md', 'file', 20 * 1024 * 1024),
        f('big.md', 'file', 20 * 1024 * 1024 + 1),
        f('p.png', 'image', 8 * 1024 * 1024 + 1),
      ]);
      expect(tray.items.map((u) => u.file.name), ['ok.md']);
      expect(notice, contains('"big.md" is too big (at most 20 MB'));
      expect(notice, contains('1 more'));
    });
  });

  group('the share path', () {
    test('prepare takes the same kinds and refuses the same ones', () async {
      final share = ShareRepository(
        conversations: _Never(),
        sender: _Never2(),
        attachments: repo,
        socket: _Never3(),
      );
      final ok = await share.prepare([
        ShareFile(name: 'a.md', path: write('a.md', text)),
        ShareFile(name: 'b.csv', path: write('b.csv', text)),
        ShareFile(name: 'c.json', path: write('c.json', text)),
      ]);
      expect(ok.map((f) => f.mime), everyElement('text/plain'));
      expect(
        () => share.prepare([
          ShareFile(name: 'x.html', path: write('x.html', text)),
        ]),
        throwsA(isA<AttachmentException>()),
      );
      expect(
        () => share.prepare([
          ShareFile(name: 'x.md', path: write('x.md', binary)),
        ]),
        throwsA(isA<AttachmentException>()),
      );
    });
  });

  group('plain and encrypted send', () {
    Future<(_Messages, _Uploads)> sendOne(
      AttachMode mode,
      PickedAttachment file,
    ) async {
      final messages = _Messages()..mode = mode;
      final uploads = _Uploads();
      final sender = AttachmentSender(
        messages: messages,
        attachments: uploads,
        e2e: _E2e(),
      );
      final failed = await sender.sendTray([
        PendingUpload(id: 'u', file: file),
      ], 'dm:ana');
      expect(failed, 0);
      return (messages, uploads);
    }

    Future<PickedAttachment> md() =>
        repo.describeFile(write('notes.md', text), 'notes.md');

    test('plain: uploaded as text/plain, the tag keeps the .md name', () async {
      final (messages, uploads) = await sendOne(AttachMode.plain, await md());
      expect(uploads.plain.single.mime, 'text/plain');
      expect(uploads.plain.single.name, 'notes.md');
      final tag = messages.sent.single.single;
      expect(tag.name, 'notes.md');
      expect(tag.type, 'text/plain');
      expect(tag.kind, 'file');
      expect(tag.isEncrypted, isFalse);
    });

    test(
      'encrypted: a sealed blob; the tag inside carries name and type',
      () async {
        final (messages, uploads) = await sendOne(
          AttachMode.encrypted,
          await md(),
        );
        expect(uploads.plain, isEmpty);
        expect(uploads.blobs, hasLength(1));
        final tag = messages.sent.single.single;
        expect(tag.name, 'notes.md');
        expect(tag.type, 'text/plain');
        expect(tag.url, endsWith('.e2e'));
        expect(tag.isEncrypted, isTrue);
      },
    );

    test('the blob is sent under the neutral type, never the real one', () {
      expect(AttachmentRepository.blobMime, 'application/x-connectum-e2e');
    });
  });
}

class _Never extends Fake implements ConversationRepository {}

class _Never2 extends Fake implements AttachmentSender {}

class _Never3 extends Fake implements SocketService {}
