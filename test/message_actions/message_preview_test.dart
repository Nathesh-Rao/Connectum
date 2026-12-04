import 'dart:convert';

import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/chats/models/chat_preview.dart';
import 'package:flutter_test/flutter_test.dart';

String _tag(String kind, String name, {String size = '1.2 MB', int? dur}) =>
    '[ATTACHMENT:${jsonEncode({'kind': kind, 'name': name, 'size': size, 'url': '/uploads/x', 'type': 't', 'dur': ?dur})}]';

Message _message(
  String text, {
  String kind = 'chat',
  String? formJson,
  String? previewJson,
  bool isEncrypted = false,
  String? decryptState,
  bool isDeleted = false,
}) => Message(
  msgId: '1',
  convId: 'dm:ann',
  sender: 'ann',
  isMine: false,
  text: text,
  ts: 1,
  status: MessageStatus.sent,
  kind: kind,
  formJson: formJson,
  previewJson: previewJson,
  isEncrypted: isEncrypted,
  decryptState: decryptState,
  isDeleted: isDeleted,
);

void main() {
  final table = <String, (Message, PreviewType, String, String?)>{
    'text on one line without marks': (
      _message('**Hello**\n> _there_ 👋🏽 [color=red]now[/color]'),
      PreviewType.text,
      'Hello there 👋🏽 now',
      null,
    ),
    'a snake_case word is left alone': (
      _message('set max_file_size to 2*3*4'),
      PreviewType.text,
      'set max_file_size to 2*3*4',
      null,
    ),
    'a photo': (
      _message(_tag('image', 'a.jpg')),
      PreviewType.photo,
      'Photo',
      null,
    ),
    'a photo with a caption': (
      _message('Site today ${_tag('image', 'a.jpg')}'),
      PreviewType.photo,
      'Site today',
      null,
    ),
    'a video': (
      _message(_tag('video', 'a.mp4')),
      PreviewType.video,
      'Video',
      '1.2 MB',
    ),
    'a voice message': (
      _message(_tag('audio', 'Voice note (0:05)', dur: 5)),
      PreviewType.voice,
      'Voice message',
      '0:05',
    ),
    'another audio file keeps its name': (
      _message(_tag('audio', 'song.mp3')),
      PreviewType.voice,
      'song.mp3',
      '1.2 MB',
    ),
    'a file': (
      _message(_tag('file', 'report.pdf')),
      PreviewType.file,
      'report.pdf',
      '1.2 MB',
    ),
    'several files': (
      _message('${_tag('image', 'a.jpg')}${_tag('file', 'b.pdf')}'),
      PreviewType.files,
      '2 attachments',
      null,
    ),
    'a sealed file without a key': (
      _message(
        '[ATTACHMENT:{"kind":"file","name":"x","url":"/uploads/x.e2e"}]',
      ),
      PreviewType.unreadable,
      "Message can't be read",
      null,
    ),
    'a link with its title': (
      _message(
        'https://example.org/a',
        previewJson: const LinkPreview(
          url: 'https://example.org/a',
          title: 'Example page',
        ).toColumn(),
      ),
      PreviewType.link,
      'Example page',
      null,
    ),
    'a form card': (
      _message(
        'Leave request #4',
        kind: 'form',
        formJson: jsonEncode({
          'structure': 'leave',
          'caption': 'Leave request',
          'submissionId': 4,
          'record': {'status': 'returned'},
        }),
      ),
      PreviewType.form,
      'Leave request',
      'returned',
    ),
    'a form with no card data': (
      _message('Leave request #4', kind: 'form'),
      PreviewType.form,
      'Leave request #4',
      null,
    ),
    'deleted': (
      _message('gone', isDeleted: true),
      PreviewType.deleted,
      'This message was deleted',
      null,
    ),
    'undecryptable': (
      _message('e2e1:{}', isEncrypted: true, decryptState: 'cant_decrypt'),
      PreviewType.unreadable,
      "Message can't be read",
      null,
    ),
    'decrypting': (
      _message('e2e1:{}', isEncrypted: true, decryptState: 'pending'),
      PreviewType.decrypting,
      'Decrypting…',
      null,
    ),
    'a kind the app does not know': (
      _message('', kind: 'poll'),
      PreviewType.unknown,
      'Message',
      null,
    ),
    'an empty message is never blank': (
      _message(''),
      PreviewType.text,
      'Message',
      null,
    ),
  };

  for (final MapEntry(:key, :value) in table.entries) {
    test(key, () {
      final (message, type, title, detail) = value;
      final preview = MessagePreview.ofMessage(message);
      expect(preview.type, type);
      expect(preview.title, title);
      expect(preview.detail, detail);
      expect(preview.title, isNot(contains('ATTACHMENT')));
      expect(preview.title, isNot(contains('/uploads')));
    });
  }

  test('a forward carries its mark, not its header line', () {
    final p = MessagePreview.ofMessage(
      _message('↪ [Forwarded by Bo • from Ann]: hello'),
    );
    expect(p.isForwarded, isTrue);
    expect(p.title, 'hello');
    final file = MessagePreview.ofMessage(
      _message('↪ [Forwarded by Bo]: a.pdf ${_tag('file', 'a.pdf')}'),
    );
    expect(file.type, PreviewType.file);
    expect(file.title, 'a.pdf');
  });

  test('a marked message the phone does not hold: what the server gave', () {
    MessagePreview of(String preview, String body) => MessagePreview.ofMark(
      MessageMark(convId: 'dm:ann', msgId: '1', preview: preview, body: body),
    );
    expect(of('plain', 'plain').title, 'plain');
    expect(of('opened', 'e2e1:x').title, 'opened');
    expect(of('', 'e2e1:x').type, PreviewType.unreadable);
    expect(of('', '').type, PreviewType.unknown);
    expect(of('', '').title, 'Message');
  });

  test('the reply quote and the chat list read the same builder', () {
    final voice = _message(_tag('audio', 'Voice note (0:05)', dur: 5));
    expect(MessagePreview.quoteLine(voice), 'Voice message (0:05)');
    final row = ChatPreview.of(
      Conversation(
        convId: 'dm:ann',
        kind: 'dm',
        title: 'ann',
        lastText: '**bold** news',
      ),
    );
    expect(row.text, 'bold news');
  });

  test('what Copy takes: the words only, never a tag or a forward line', () {
    String copy(String text) =>
        AttachmentMessage.copyText(ForwardedText.parse(text).text);
    expect(copy('hello **you**'), 'hello **you**');
    expect(copy('caption ${_tag('image', 'a.jpg')}'), 'caption');
    expect(copy(_tag('file', 'secret.pdf')), '');
    expect(copy('↪ [Forwarded by Bo]: hi'), 'hi');
  });

  test('a file name is cut before its ending', () {
    expect(PreviewLine.splitName('a-very-long-name.pdf').$2, 'ame.pdf');
    expect(PreviewLine.splitName('noext').$2, '');
    expect(PreviewLine.splitName('.hidden').$2, '');
    final (start, end) = PreviewLine.splitName('ab.pdf');
    expect('$start$end', 'ab.pdf');
  });

  group('which pin the bar shows', () {
    test('starts at the newest and walks to older ones, around', () {
      final cycle = PinCycle();
      const ids = ['3', '2', '1'];
      expect(cycle.indexIn(ids), 0);
      expect(cycle.advance(ids), '3');
      expect(cycle.advance(ids), '2');
      expect(cycle.advance(ids), '1');
      expect(cycle.advance(ids), '3');
    });

    test('a new pin takes the bar; an unpinned current one its neighbour', () {
      final cycle = PinCycle();
      cycle.advance(const ['3', '2', '1']);
      expect(cycle.indexIn(const ['3', '2', '1']), 1);
      expect(cycle.indexIn(const ['4', '3', '2', '1']), 0);
      cycle.advance(const ['4', '3', '2', '1']);
      expect(cycle.indexIn(const ['4', '2', '1']), 1);
      expect(cycle.indexIn(const []), 0);
      expect(cycle.advance(const []), isNull);
      expect(cycle.advance(const ['9']), '9');
    });
  });
}
