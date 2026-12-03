import 'package:connectum/core/routes/deep_link_service.dart';
import 'package:connectum/core/utils/link_launcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DeepLinkService.describe', () {
    test('https connect link: shape only, never the code', () {
      final line = DeepLinkService.describe(
        'https://connectum.app/connect/KVZDHDQD?org=Y2NHGHP6&branch=Madurai',
      );
      expect(
        line,
        'scheme=https host=connectum.app connect=yes codeLen=8 org=yes branch=yes',
      );
      expect(line, isNot(contains('KVZD')));
      expect(line, isNot(contains('Madurai')));
    });

    test('plain organisation link', () {
      expect(
        DeepLinkService.describe('https://connectum.app/connect/Y2NHGHP6'),
        'scheme=https host=connectum.app connect=yes codeLen=8 org=no branch=no',
      );
    });

    test('other path and text', () {
      expect(
        DeepLinkService.describe('https://connectum.app/privacy'),
        contains('connect=no'),
      );
      expect(DeepLinkService.describe('hello'), contains('scheme=none'));
    });
  });

  group('LinkLauncher', () {
    test('never opens a Connectum invite link externally', () async {
      var calls = 0;
      final launcher = LinkLauncher(
        launch: (uri) async {
          calls++;
          return true;
        },
      );
      expect(
        await launcher.openExternal(
          'https://connectum.app/connect/Y2NHGHP6?branch=A',
        ),
        isFalse,
      );
      expect(
        await launcher.openExternal('connectum://connect/Y2NHGHP6'),
        isFalse,
      );
      expect(calls, 0);
    });

    test('other addresses still open', () async {
      var calls = 0;
      final launcher = LinkLauncher(
        launch: (uri) async {
          calls++;
          return true;
        },
      );
      expect(await launcher.openExternal('https://example.com/a'), isTrue);
      expect(
        await launcher.openExternal('https://connectum.app/about'),
        isTrue,
      );
      expect(calls, 2);
    });
  });
}
