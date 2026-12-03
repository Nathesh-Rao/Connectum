import 'package:connectum/core/crash/crash_sanitizer.dart';
import 'package:connectum/core/log/log_redaction.dart';
import 'package:connectum/data/redact.dart';
import 'package:flutter_test/flutter_test.dart';

const _trust = 'TRUSTSECRETvalue0123456789abcdefghij';

void main() {
  group('the remembered-device token never reaches a log', () {
    test('sign-in calls are hidden whole, request and response', () {
      for (final action in [
        'POST /login/start',
        'POST /login/verify',
        'POST /login/password',
      ]) {
        final text = LogRedaction.body(action, {
          'email': 'a@b.co',
          'trust': _trust,
        });
        expect(text, isNot(contains(_trust)));
        expect(text, LogRedaction.redactedAction);
      }
    });

    test('a trust key is masked at any depth in any other body', () {
      final text = LogRedaction.body('POST /something', {
        'ok': true,
        'data': {
          'trust': _trust,
          'list': [
            {'Trust': _trust},
          ],
        },
      });
      expect(text, isNot(contains(_trust)));
      expect(text, contains(LogRedaction.mask));
    });

    test('a trust header is never kept', () {
      final kept = LogRedaction.headers({
        'trust': _trust,
        'Authorization': 'Bearer abc',
        'content-type': 'application/json',
      });
      expect(kept.keys, ['content-type']);
    });

    test('the socket and shape redaction masks it too', () {
      expect('${Redact.value({'trust': _trust})}', isNot(contains(_trust)));
    });

    test('the crash reporter\'s sanitiser masks it in an error text', () {
      for (final text in [
        'failed trust=$_trust now',
        'bad trust: $_trust',
        'Bearer $_trust and trust=$_trust',
      ]) {
        expect(CrashSanitizer.clean(text), isNot(contains(_trust)));
      }
    });
  });
}
