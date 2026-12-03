import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Fails when an API path is written as a literal outside
/// `lib/core/network/api_endpoints.dart`. Add the path to `ApiEndpoints`.
///
/// What counts as an endpoint literal:
///  * a string starting with `/api/` or `/ws`;
///  * a server-origin path built as `$origin/...` / `$_origin/...`;
///  * a literal path (starting with `/`) passed as the first argument of an
///    HTTP call: `get(`, `post(`, `put(`, `patch(`, `delete(`, `request(`
///    on a client named `api`, `_api`, `dio`, `_dio`, `client`.
///
/// Allowlist (file path -> reason). Keep it tiny.
const _allowlist = <String, String>{};

const _endpointsFile = 'lib/core/network/api_endpoints.dart';

final _patterns = <String, RegExp>{
  'starts with /api/ or /ws': RegExp(r'''['"]/(api/|ws(?![a-zA-Z]))'''),
  'origin-relative path': RegExp(r'''['"]\$\{?_?origin\}?/[a-z]'''),
  'path passed to an HTTP call': RegExp(
    r'''\b_?(api|dio|client)\s*\.\s*(get|post|put|patch|delete|request)(<[^>(]*>)?\(\s*['"]/''',
  ),
};

void main() {
  test('no API endpoint literal outside ApiEndpoints', () {
    final problems = <String>[];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    for (final file in files) {
      final path = file.path.replaceAll('\\', '/');
      if (path == _endpointsFile || _allowlist.containsKey(path)) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        for (final e in _patterns.entries) {
          if (e.value.hasMatch(line)) {
            problems.add('$path:${i + 1} (${e.key}): ${line.trim()}');
          }
        }
      }
    }
    expect(
      problems,
      isEmpty,
      reason: 'Use ApiEndpoints:\n${problems.join('\n')}',
    );
  });

  test('the scanner flags a literal (self check)', () {
    expect(_patterns.values.any((p) => p.hasMatch("_api.get('/me')")), isTrue);
    expect(
      _patterns.values.any((p) => p.hasMatch("post('\$origin/upload')")),
      isTrue,
    );
    expect(_patterns.values.any((p) => p.hasMatch("'/api/sd/x'")), isTrue);
    expect(
      _patterns.values.any((p) => p.hasMatch("_api.get(ApiEndpoints.me)")),
      isFalse,
    );
  });
}
