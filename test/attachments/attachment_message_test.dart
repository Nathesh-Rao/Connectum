import 'dart:convert';

import 'package:connectum/core/utils/attachment_tag.dart';
import 'package:connectum/features/chats/models/chat_filter.dart';
import 'package:connectum/data/models/conversation.dart';
import 'package:connectum/features/notifications/models/feed_item.dart';
import 'package:flutter_test/flutter_test.dart';

String tag(
  String name, {
  String kind = 'file',
  String url = '',
  Map<String, String>? e2e,
}) =>
    '[ATTACHMENT:${jsonEncode({'kind': kind, 'name': name, 'size': '1 KB', 'url': url.isEmpty ? '/uploads/$name' : url, 'type': 'x', 'e2e': ?e2e})}]';

void main() {
  group('parser', () {
    test('plain text has no files', () {
      final m = AttachmentMessage.parse('  hello  ');
      expect(m.hasFiles, isFalse);
      expect(m.words, 'hello');
    });

    test('old single tag, no words', () {
      final m = AttachmentMessage.parse(tag('a.png', kind: 'image'));
      expect(m.files.single.kind, 'image');
      expect(m.files.single.name, 'a.png');
      expect(m.words, '');
      expect(m.isMany, isFalse);
    });

    test('no words, many tags, in order', () {
      final m = AttachmentMessage.parse(
        '${tag('a.png', kind: 'image')}${tag('b.pdf')}${tag('c.mp4', kind: 'video')}',
      );
      expect(m.files.map((f) => f.name), ['a.png', 'b.pdf', 'c.mp4']);
      expect(m.files.map((f) => f.kind), ['image', 'file', 'video']);
      expect(m.words, '');
      expect(m.tags.length, 3);
    });

    test('words then tags', () {
      final m = AttachmentMessage.parse('look ${tag('a.png', kind: 'image')}');
      expect(m.words, 'look');
      expect(m.files.length, 1);
    });

    test('tags in the middle of words leave single spaces', () {
      final m = AttachmentMessage.parse(
        'one ${tag('a')} two ${tag('b')} three',
      );
      expect(m.words, 'one two three');
      expect(m.files.map((f) => f.name), ['a', 'b']);
    });

    test('a bad tag stays in the words, the good ones are read', () {
      const bad = '[ATTACHMENT:{"kind":"image","name":"x",]';
      final m = AttachmentMessage.parse('hi $bad ${tag('a')}');
      expect(m.files.single.name, 'a');
      expect(m.words, 'hi $bad');
    });

    test('a tag without an address stays in the words', () {
      const t = '[ATTACHMENT:{"kind":"image","name":"a"}]';
      final m = AttachmentMessage.parse(t);
      expect(m.hasFiles, isFalse);
      expect(m.words, t);
    });

    test('unknown or missing kind is a file', () {
      expect(
        AttachmentMessage.parse(
          '[ATTACHMENT:{"kind":"zip","url":"/uploads/a"}]',
        ).files.single.kind,
        'file',
      );
      expect(
        AttachmentMessage.parse(
          '[ATTACHMENT:{"url":"/uploads/a"}]',
        ).files.single.kind,
        'file',
      );
    });

    test('a tag over 2000 characters is still read', () {
      final long = tag('n' * 2500);
      expect(long.length, greaterThan(2000));
      final m = AttachmentMessage.parse('w $long');
      expect(m.files.single.name.length, 2500);
      expect(m.words, 'w');
    });

    test('more than 10 tags: all that parse are shown', () {
      final text = [for (var i = 0; i < 13; i++) tag('f$i')].join();
      expect(AttachmentMessage.parse(text).files.length, 13);
    });

    test('keys are read per tag', () {
      final m = AttachmentMessage.parse(
        '${tag('a', url: '/uploads/a.e2e', e2e: {'key': 'K1', 'iv': 'I1'})}'
        '${tag('b', url: '/uploads/b.e2e', e2e: {'key': 'K2', 'iv': 'I2'})}'
        '${tag('c', url: '/uploads/c.e2e', e2e: {'key': 'K3'})}',
      );
      expect(m.files[0].e2eKey, 'K1');
      expect(m.files[1].e2eIv, 'I2');
      expect(m.files[2].isEncrypted, isFalse);
      expect(m.files[2].isUnreadable, isTrue);
      expect(m.hasUnreadable, isTrue);
    });
  });

  group('counts and short text', () {
    final two = '${tag('a', kind: 'image')}${tag('b')}';

    test('countLabel', () {
      expect(AttachmentMessage.countLabel(1), '1 attachment');
      expect(AttachmentMessage.countLabel(3), '3 attachments');
    });

    test('preview: several files and no words say N attachments', () {
      expect(AttachmentMessage.previewOf(two), '2 attachments');
    });

    test('preview: words win', () {
      expect(AttachmentMessage.previewOf('hello $two'), 'hello');
    });

    test('preview: one file keeps the old labels', () {
      expect(AttachmentMessage.previewOf(tag('a', kind: 'image')), 'Photo');
      expect(AttachmentMessage.previewOf(tag('r.pdf')), 'r.pdf');
      expect(
        AttachmentMessage.previewOf(tag('a', kind: 'audio')),
        'Voice note',
      );
    });

    test('preview: plain text is null; shortOf returns it', () {
      expect(AttachmentMessage.previewOf('hi'), isNull);
      expect(AttachmentMessage.shortOf('hi'), 'hi');
    });

    test('the chat list matches words and names, never tags or keys', () {
      final c = Conversation(
        convId: 'dm:bob',
        kind: 'dm',
        title: 'Bob',
        lastText:
            'trip ${tag('plan.pdf', url: '/uploads/zz.e2e', e2e: {'key': 'SECRETKEY', 'iv': 'IVIV'})}',
      );
      expect(ChatFilter.matchesQuery('trip', c), isTrue);
      expect(ChatFilter.matchesQuery('plan', c), isTrue);
      expect(ChatFilter.matchesQuery('secretkey', c), isFalse);
      expect(ChatFilter.matchesQuery('attachment', c), isFalse);
      expect(ChatFilter.matchesQuery('uploads', c), isFalse);
    });

    test('searchText has the words and file names only', () {
      final s = AttachmentMessage.searchText('hi $two');
      expect(s, 'hi a b');
    });

    test('a feed item says N attachments', () {
      final item = FeedItem.tryParse({'id': '1', 'message': two});
      expect(item?.message, '2 attachments');
      final words = FeedItem.tryParse({'id': '2', 'message': 'see $two'});
      expect(words?.message, 'see');
    });
  });

  group('copy, edit, length', () {
    final text = 'hello ${tag('a')}${tag('b')}';

    test('copy gives the words only', () {
      expect(AttachmentMessage.copyText(text), 'hello');
      expect(AttachmentMessage.copyText('${tag('a')}${tag('b')}'), '');
      expect(AttachmentMessage.copyText('plain'), 'plain');
    });

    test('an edit changes the words and sends the same tags in order', () {
      final m = AttachmentMessage.parse(text);
      final edited = m.withWords('  new words ');
      expect(edited, 'new words ${tag('a')}${tag('b')}');
      final back = AttachmentMessage.parse(edited);
      expect(back.words, 'new words');
      expect(back.tags, m.tags);
    });

    test('emptying the words keeps the files', () {
      final m = AttachmentMessage.parse(text);
      expect(m.withWords(''), '${tag('a')}${tag('b')}');
    });

    test('the line may pass 2000 only with valid tags', () {
      final tags = [for (var i = 0; i < 10; i++) tag('f$i' * 30)].join();
      expect(tags.length, greaterThan(2000));
      expect(AttachmentMessage.fitsLine('hi $tags', 2000), isTrue);
      expect(AttachmentMessage.fitsLine('${'w' * 2001} $tags', 2000), isFalse);
      expect(AttachmentMessage.fitsLine('x' * 2001, 2000), isFalse);
    });
  });
}
