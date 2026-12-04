import 'package:connectum/core/utils/utils.dart';
import 'package:flutter_test/flutter_test.dart';

const _origin = 'https://connectum.app';

void main() {
  test('the web\'s format, per chat', () {
    String? build(String conv) => MessageLink.build(_origin, conv, '42');
    expect(build('dm:ann'), '$_origin/?chat=user-ann&msg=42');
    expect(build('group:care-bob'), '$_origin/?chat=room-care-bob&msg=42');
    expect(build('global'), '$_origin/?chat=room-general&msg=42');
    expect(build('host:sales'), '$_origin/?chat=host-sales&msg=42');
    expect(build('group:Site A&B'), '$_origin/?chat=room-Site%20A%26B&msg=42');
    expect(MessageLink.build('$_origin/', 'dm:ann', '1'), isNotNull);
  });

  test('what cannot be named has no link', () {
    expect(MessageLink.build(_origin, 'self', '1'), isNull);
    expect(MessageLink.build(_origin, 'dm:ann', 'temp-1'), isNull);
    expect(MessageLink.build(_origin, 'dm:', '1'), isNull);
    expect(MessageLink.build('', 'dm:ann', '1'), isNull);
    expect(MessageLink.build(_origin, 'group:${'x' * 81}', '1'), isNull);
  });

  test('a link reads back', () {
    for (final conv in ['dm:ann', 'group:Site A&B', 'global', 'host:sales']) {
      final link = MessageLink.build(_origin, conv, '7')!;
      expect(MessageLink.parse(link, _origin), (convId: conv, msgId: '7'));
    }
  });

  test('anything else is not a message link', () {
    for (final link in [
      'https://evil.example/?chat=user-ann&msg=1',
      '$_origin/connect/ABCD1234',
      '$_origin/other?chat=user-ann&msg=1',
      '$_origin/?chat=workspace&msg=1',
      '$_origin/?chat=user-ann',
      '$_origin/?chat=user-ann&msg=abc',
      '$_origin/?chat=user-ann&msg=${'9' * 19}',
      '$_origin/?chat=user-a%01b&msg=1',
      '$_origin/?chat=%E0%A4%A&msg=1',
      'connectum:ABCD1234',
      'not a link',
    ]) {
      expect(MessageLink.parse(link, _origin), isNull, reason: link);
    }
  });
}
