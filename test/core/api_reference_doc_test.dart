import 'dart:convert';
import 'dart:io';

import 'package:connectum/core/network/api_endpoints.dart';
import 'package:connectum/core/network/google_endpoints.dart';
import 'package:connectum/core/network/ws_actions.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import 'package:connectum/features/forms/form_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_socket.dart';

/// Keeps `docs/api-events-and-endpoints.md` and `docs/form-samples/` honest.

const _samples = 'docs/form-samples';

final _doc = File('docs/api-events-and-endpoints.md').readAsStringSync();

bool _hasCard(String name) =>
    RegExp('^### `${RegExp.escape(name)}`\$', multiLine: true).hasMatch(_doc);

/// The string constants of one class of [path].
List<String> _constants(String path, String className) {
  final text = File(path).readAsStringSync();
  final start = text.indexOf('class $className ');
  expect(start, isNonNegative, reason: '$className in $path');
  final end = text.indexOf('\n}', start);
  return [
    for (final m in RegExp(
      r"static const \w+ =\s*'([^']+)';",
    ).allMatches(text.substring(start, end)))
      m[1]!,
  ];
}

Map<String, dynamic> _read(String file) =>
    (jsonDecode(File('$_samples/$file').readAsStringSync()) as Map)
        .cast<String, dynamic>();

FormDefinition _definition(String file) {
  final tstruct = (_read(file)['data'] as Map)['tstruct'] as Map;
  return FormDefinition.fromMap('${tstruct['name']}', 'admin', tstruct);
}

void main() {
  test('every WebSocket action and line constant has a card', () {
    final names = [
      ..._constants('lib/core/network/ws_actions.dart', 'WsActions'),
      ..._constants('lib/core/network/ws_actions.dart', 'WsCommands'),
      ..._constants('lib/data/records/record_commands.dart', 'RecordCmd'),
      ..._constants('lib/data/records/record_commands.dart', 'TaskCmd'),
      ..._constants('lib/data/marks/mark_commands.dart', 'MarkCmd'),
      ..._constants('lib/data/smart_view/smart_view_commands.dart', 'SvCmd'),
    ];
    expect(names.length, greaterThan(100));
    expect([
      for (final n in names)
        if (!_hasCard(n)) n,
    ], isEmpty);
  });

  test('no action or line is written as a literal at a call site', () {
    final literal = RegExp(
      r'''(sdCall\(\s*['"]|sendCommand\(\s*['"][/#])[^'"]*''',
    );
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (RegExp(
        r'^lib/(debug|demo|core/debug|features/debug_)',
      ).hasMatch(f.path)) {
        continue;
      }
      for (final m in literal.allMatches(f.readAsStringSync())) {
        hits.add('${f.path}: ${m[0]}');
      }
    }
    expect(hits, isEmpty);
  });

  test('every API endpoint has a card', () {
    const p = ApiEndpoints.prefix;
    final paths = <String, String>{
      'loginStart': '$p${ApiEndpoints.loginStart}',
      'loginVerify': '$p${ApiEndpoints.loginVerify}',
      'loginPassword': '$p${ApiEndpoints.loginPassword}',
      'enter': '$p${ApiEndpoints.enter}',
      'session': '$p${ApiEndpoints.session}',
      'logout': '$p${ApiEndpoints.logout}',
      'me': '$p${ApiEndpoints.me}',
      'version': '$p${ApiEndpoints.version}',
      'accountPasswordStart': '$p${ApiEndpoints.accountPasswordStart}',
      'accountPasswordSet': '$p${ApiEndpoints.accountPasswordSet}',
      'accountPasswordRemove': '$p${ApiEndpoints.accountPasswordRemove}',
      'passwordCheck': '$p${ApiEndpoints.passwordCheck}',
      'passwordForgot': '$p${ApiEndpoints.passwordForgot}',
      'passwordReset': '$p${ApiEndpoints.passwordReset}',
      'registerStart': '$p${ApiEndpoints.registerStart}',
      'registerVerify': '$p${ApiEndpoints.registerVerify}',
      'setupStart': '$p${ApiEndpoints.setupStart}',
      'setupVerify': '$p${ApiEndpoints.setupVerify}',
      'geoCountries': '$p${ApiEndpoints.geoCountries}',
      'geoCities': '$p${ApiEndpoints.geoCities}',
      'enterprises': '$p${ApiEndpoints.enterprises}',
      'enterprise': '$p${ApiEndpoints.enterprise('ID')}'.replaceAll(
        'ID',
        '{id}',
      ),
      'connectLookup': '$p${ApiEndpoints.connectLookup('ID')}'.replaceAll(
        'ID',
        '{code}',
      ),
      'connectClaim': '$p${ApiEndpoints.connectClaim('ID')}'.replaceAll(
        'ID',
        '{token}',
      ),
      'join': '$p${ApiEndpoints.join}',
      'joinCheck': '$p${ApiEndpoints.joinCheck}',
      'ocrStatus': '$p${ApiEndpoints.ocrStatus}',
      'ocrRead': '$p${ApiEndpoints.ocrRead}',
      'ocrMapsList': '$p${ApiEndpoints.ocrMapsList}',
      'ocrMapsSave': '$p${ApiEndpoints.ocrMapsSave}',
      'uploadFromOrigin': ApiEndpoints.uploadFromOrigin,
      'formFilesFromOrigin': ApiEndpoints.formFilesFromOrigin,
      'fileFromOrigin': ApiEndpoints.fileFromOrigin(
        'ID',
      ).replaceAll('ID', '{id}'),
      'fileLinkFromOrigin': ApiEndpoints.fileLinkFromOrigin(
        'ID',
      ).replaceAll('ID', '{id}'),
      'uploadsPrefix': '${ApiEndpoints.uploadsPrefix}{name}',
    };
    final declared = {
      for (final m
          in RegExp(r'static (?:const (\w+) =|String (\w+)\()').allMatches(
            File('lib/core/network/api_endpoints.dart').readAsStringSync(),
          ))
        (m[1] ?? m[2])!,
    }..removeAll(['prefix', 'sensitivePrefixes', '_e']);
    expect(declared, paths.keys.toSet(), reason: 'add it here and to the doc');
    expect([
      for (final path in paths.values)
        if (!_hasCard('GET $path') && !_hasCard('POST $path')) path,
    ], isEmpty);
    expect(_doc, contains(GoogleEndpoints.placesAutocomplete));
    expect(_doc, contains(GoogleEndpoints.reverseGeocode));
    expect(
      _doc,
      contains(
        GoogleEndpoints.placeDetails('ID').replaceAll('ID', '{placeId}'),
      ),
    );
  });

  test('every form sample parses with the app\'s parsers', () async {
    final files = [
      for (final f in Directory(_samples).listSync())
        if (f.path.endsWith('.json')) f.uri.pathSegments.last,
    ]..sort();
    expect(files, isNotEmpty);
    for (final file in files) {
      final form = file.split('.').first;
      final json = _read(file);
      if (file == '$form.json' || file.endsWith('.response.get.json')) {
        expect(_definition(file).isFull, isTrue, reason: file);
        expect(json, _read('$form.json'), reason: file);
      } else if (file.endsWith('.request.get.json') ||
          file.endsWith('.request.submit.json')) {
        final action = json['action'] as String;
        final args = (json['args'] as Map).cast<String, dynamic>();
        expect(
          json['frame'],
          '${WsCommands.sd} $action ${jsonEncode(args)}',
          reason: file,
        );
        if (file.endsWith('.request.get.json')) {
          expect(action, WsActions.tstructGet, reason: file);
          expect(args['name'], _definition('$form.json').name, reason: file);
          continue;
        }
        expect(action, SubmissionRepository.submitCommand('admin'));
        expect(
          {...args}..remove('reqId'),
          SubmissionRepository.submitArgs(args, args['cid'] as String),
          reason: file,
        );
        _checkValues(_definition('$form.json'), args['values'] as Map, file);
      } else if (file.endsWith('.response.submit.ok.json')) {
        final data = json['data'] as Map;
        expect(json['ok'], isTrue, reason: file);
        expect(Ticket.tryParse(data['submission'], const {}), isNotNull);
        expect(data['recordStatus'], 'saved', reason: file);
      } else if (file.endsWith('.response.submit.invalid.json')) {
        final error = json['error'] as Map;
        final socket = FakeSocket()
          ..goOnline()
          ..answers[json['action'] as String] = SocketCallError(
            error['code'] as String,
            error['message'] as String,
            error['details'],
          );
        final outcome = await FormSubmitter(
          socket,
        ).send(json['action'] as String, const {});
        expect(outcome.status, SubmitStatus.invalid, reason: file);
        final fields = FormRules.serverErrors(outcome.details);
        expect(fields, isNotEmpty, reason: file);
        final def = _definition('$form.json');
        for (final key in fields.keys) {
          expect(
            def.fieldOf(key.split('.').last),
            isNotNull,
            reason: '$file $key',
          );
        }
      } else {
        // The older submit sample, checked in form_samples_test.
        expect(file, 'all_field_types.values.json');
      }
    }
  });

  test('a captured frame keeps the keys and none of the values', () {
    FrameCapture.clear();
    addTearDown(FrameCapture.clear);
    FrameCapture.sent(
      '${WsCommands.sd} x.y {"token":"s3cret","on":"2026-01-02",'
      '"users":{"someone":1},"reqId":"m-9"}',
    );
    FrameCapture.received({
      'type': 'sd',
      'reqId': 'm-9',
      'ok': false,
      'error': {'code': 'invalid', 'message': 'private words'},
    });
    FrameCapture.sent('${WsCommands.cid} m-1 ${WsCommands.msg} someone hello');
    final text = [for (final f in FrameCapture.frames.values) f.text].join();
    for (final secret in ['s3cret', '2026-01-02', 'someone', 'hello', 'priv']) {
      expect(text, isNot(contains(secret)), reason: secret);
    }
    expect(text, contains('"token":"<string>"'));
    expect(text, contains('<string:yyyy-mm-dd>'));
    expect(text, contains('"code": "invalid"'));
    expect(text, contains('${WsCommands.cid} <cid> ${WsCommands.msg} <args>'));
  });
}

void _checkValues(FormDefinition def, Map values, String file) {
  void check(String name, Object? sent) {
    final f = def.fieldOf(name);
    expect(f, isNotNull, reason: '$file $name');
    expect(FormRules.isSent(f!), isTrue, reason: '$file $name');
    expect(
      FormRules.toSent(f, FormRules.fromSaved(f, sent)),
      sent,
      reason: '$file $name',
    );
  }

  for (final e in values.entries) {
    if (def.isGridSection('${e.key}')) {
      for (final row in e.value as List) {
        (row as Map).forEach((k, v) => check('$k', v));
      }
    } else {
      check('${e.key}', e.value);
    }
  }
}
