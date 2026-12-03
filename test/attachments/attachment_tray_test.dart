import 'package:connectum/core/utils/attachment_tag.dart';
import 'package:connectum/data/models/attachment_tray.dart';
import 'package:connectum/data/repositories/attachment_repository.dart';
import 'package:connectum/data/repositories/message_repository.dart';
import 'package:flutter_test/flutter_test.dart';

const _mb = 1024 * 1024;

PickedAttachment _file(
  String name, {
  int bytes = 1000,
  String kind = 'file',
  int modifiedMs = 1,
}) => PickedAttachment(
  kind: kind,
  path: '/tmp/$name',
  name: name,
  mime: kind == 'image' ? 'image/jpeg' : 'application/pdf',
  bytes: bytes,
  modifiedMs: modifiedMs,
);

void main() {
  group('count', () {
    test('10 files go in, the 11th is refused with one sentence', () {
      final tray = AttachmentTray();
      final said = tray.add([for (var i = 0; i < 10; i++) _file('f$i.pdf')]);
      expect(said, isNull);
      expect(tray.items, hasLength(10));
      final refusal = tray.add([_file('x.pdf')]);
      expect(tray.items, hasLength(10));
      expect(
        refusal,
        '"x.pdf" was not added: at most 10 files go in one message.',
      );
    });

    test('several refused in one go: still one sentence', () {
      final tray = AttachmentTray();
      tray.add([for (var i = 0; i < 10; i++) _file('f$i.pdf')]);
      final refusal = tray.add([
        _file('a.pdf'),
        _file('b.pdf'),
        _file('c.pdf'),
      ]);
      expect(
        refusal,
        '"a.pdf" was not added: at most 10 files go in one message, and 2 more were not added.',
      );
      expect(refusal, isNot(contains('\n')));
    });

    test('what fits goes in, the rest is named in the sentence', () {
      final tray = AttachmentTray();
      final refusal = tray.add([for (var i = 0; i < 12; i++) _file('f$i.pdf')]);
      expect(tray.items, hasLength(10));
      expect(refusal, contains('and 1 more were not added'));
    });
  });

  group('total size', () {
    test('exactly 100 MB is ok, one byte over is refused', () {
      final tray = AttachmentTray();
      expect(
        tray.add([
          for (var i = 0; i < 5; i++) _file('d$i.pdf', bytes: 20 * _mb),
        ]),
        isNull,
      );
      expect(tray.totalBytes, 100 * _mb);
      final refusal = tray.add([_file('one.pdf', bytes: 1)]);
      expect(tray.items, hasLength(5));
      expect(
        refusal,
        '"one.pdf" was not added: one message carries at most 100 MB in all.',
      );
    });

    test(
      'a file that would cross 100 MB is refused, a small one still fits',
      () {
        final tray = AttachmentTray();
        tray.add([
          for (var i = 0; i < 4; i++) _file('d$i.pdf', bytes: 20 * _mb),
          _file('v.mp4', bytes: 19 * _mb, kind: 'video'),
        ]);
        expect(tray.totalBytes, 99 * _mb);
        final refusal = tray.add([
          _file('big.pdf', bytes: 2 * _mb),
          _file('small.pdf', bytes: _mb),
        ]);
        expect(refusal, contains('"big.pdf"'));
        expect(tray.items.map((u) => u.file.name), contains('small.pdf'));
        expect(tray.totalBytes, 100 * _mb);
      },
    );
  });

  group('per kind', () {
    test('pictures and sound 8 MB, documents 20 MB, video 25 MB', () {
      expect(AttachmentRepository.limitOf('image'), 8 * _mb);
      expect(AttachmentRepository.limitOf('audio'), 8 * _mb);
      expect(AttachmentRepository.limitOf('file'), 20 * _mb);
      expect(AttachmentRepository.limitOf('video'), 25 * _mb);
    });

    test('at the limit is ok, one byte over is refused', () {
      for (final (kind, limit) in [
        ('image', 8 * _mb),
        ('file', 20 * _mb),
        ('video', 25 * _mb),
        ('audio', 8 * _mb),
      ]) {
        final tray = AttachmentTray();
        expect(tray.add([_file('ok', bytes: limit, kind: kind)]), isNull);
        expect(
          tray.add([_file('over', bytes: limit + 1, kind: kind)]),
          isNotNull,
          reason: kind,
        );
        expect(tray.items, hasLength(1));
      }
    });

    test('the sentence matches the doc', () {
      final tray = AttachmentTray();
      final refusal = tray.add([
        _file('x.pdf', bytes: 21 * _mb),
        _file('y.pdf', bytes: 21 * _mb),
        _file('z.pdf', bytes: 21 * _mb),
      ]);
      expect(
        refusal,
        '"x.pdf" is too big (at most 20 MB for this kind of file), and 2 more were not added.',
      );
    });

    test('a picture over 8 MB says 8 MB', () {
      final tray = AttachmentTray();
      expect(
        tray.add([_file('p.jpg', bytes: 9 * _mb, kind: 'image')]),
        '"p.jpg" is too big (at most 8 MB for this kind of file).',
      );
    });
  });

  group('empty and twice', () {
    test('an empty file is refused', () {
      final tray = AttachmentTray();
      expect(tray.add([_file('e.pdf', bytes: 0)]), '"e.pdf" is empty.');
      expect(tray.items, isEmpty);
    });

    test('the same name, size and date twice is refused, once kept', () {
      final tray = AttachmentTray();
      expect(tray.add([_file('a.pdf')]), isNull);
      expect(tray.add([_file('a.pdf')]), '"a.pdf" is already added.');
      expect(tray.items, hasLength(1));
    });

    test('inside one pick as well', () {
      final tray = AttachmentTray();
      expect(
        tray.add([_file('a.pdf'), _file('a.pdf')]),
        '"a.pdf" is already added.',
      );
      expect(tray.items, hasLength(1));
    });

    test('another date or size is another file', () {
      final tray = AttachmentTray();
      expect(
        tray.add([
          _file('a.pdf'),
          _file('a.pdf', modifiedMs: 2),
          _file('a.pdf', bytes: 2000),
        ]),
        isNull,
      );
      expect(tray.items, hasLength(3));
    });

    test('files the picker refused join the same sentence', () {
      final tray = AttachmentTray();
      expect(
        tray.add(
          [_file('ok.pdf')],
          refused: const [AttachRefusal('m.mp4', 'is not a PDF')],
        ),
        '"m.mp4" is not a PDF.',
      );
      expect(tray.items, hasLength(1));
    });
  });

  group('while sending, on leaving', () {
    test('no adding and no removing while the files are on their way', () {
      final tray = AttachmentTray();
      tray.add([_file('a.pdf')]);
      final item = tray.items.single;
      tray.isSending.value = true;
      expect(tray.add([_file('b.pdf')]), AttachmentTray.busyNotice);
      expect(tray.remove(item), isFalse);
      expect(tray.items, hasLength(1));
      tray.isSending.value = false;
      expect(tray.remove(item), isTrue);
      expect(tray.items, isEmpty);
    });

    test('changing conversation empties the tray and says so', () {
      final tray = AttachmentTray();
      tray.add([_file('a.pdf'), _file('b.pdf')]);
      expect(
        tray.leave(),
        'Attachments were removed because you changed conversation.',
      );
      expect(tray.items, isEmpty);
      expect(tray.isSending.value, isFalse);
    });

    test('an empty tray says nothing on leaving', () {
      expect(AttachmentTray().leave(), isNull);
    });
  });

  group('one message', () {
    String tag(String name, {String kind = 'file'}) => AttachmentTag(
      kind: kind,
      name: name,
      size: '1 KB',
      url: '/uploads/$name',
      type: 'x',
    ).build();

    test('words then one tag per file, in order', () {
      final text = AttachmentMessage.compose('look', [
        tag('a.jpg', kind: 'image'),
        tag('b.pdf'),
      ]);
      final m = AttachmentMessage.parse(text);
      expect(m.words, 'look');
      expect(m.files.map((f) => f.name), ['a.jpg', 'b.pdf']);
      expect(text.startsWith('look [ATTACHMENT:'), isTrue);
    });

    test('no words: only the tags', () {
      final tags = [tag('a.jpg'), tag('b.jpg'), tag('c.jpg')];
      final text = AttachmentMessage.compose('  ', tags);
      expect(text, tags.join());
      expect(AttachmentMessage.parse(text).words, '');
    });

    test('a single file with no words is the old single-file message', () {
      final one = tag('a.pdf');
      expect(AttachmentMessage.compose('', [one]), one);
    });

    test('the same text an edit sends again', () {
      final tags = [tag('a.pdf'), tag('b.pdf')];
      final text = AttachmentMessage.compose('hi', tags);
      expect(AttachmentMessage.parse(text).withWords('hi'), text);
    });
  });

  group('server refusals and the envelope', () {
    test('known server words become clear messages', () {
      expect(
        MessageRepository.sendRefusalText(
          'Too many attachments (max 10 in one message)',
        ),
        MessageRepository.tooManyFiles,
      );
      expect(
        MessageRepository.sendRefusalText('Message too long (max 2000 chars)'),
        MessageRepository.messageTooLong,
      );
      expect(MessageRepository.sendRefusalText('rate_limited'), isNull);
    });

    test('120000 characters is the most an envelope may be', () {
      expect(MessageRepository.isEnvelopeTooLarge('a' * 120000), isFalse);
      expect(MessageRepository.isEnvelopeTooLarge('a' * 120001), isTrue);
      expect(MessageRepository.tooLargeEnvelope, contains('too big'));
    });

    test('a long line is fine only with valid tags', () {
      final tags = List.generate(
        10,
        (i) => AttachmentTag(
          kind: 'file',
          name: 'f$i.pdf',
          size: '1 KB',
          url: '/uploads/${'a' * 48}.pdf',
          type: 'application/pdf',
        ).build(),
      );
      final line = AttachmentMessage.compose('w' * 2000, tags);
      expect(line.length, greaterThan(2000));
      expect(AttachmentMessage.fitsLine(line, 2000), isTrue);
      expect(
        AttachmentMessage.fitsLine(
          AttachmentMessage.compose('w' * 2001, tags),
          2000,
        ),
        isFalse,
      );
      expect(AttachmentMessage.fitsLine('w' * 2001, 2000), isFalse);
    });
  });
}
