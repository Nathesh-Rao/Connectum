// The four OCR calls over a scripted HTTP adapter.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:connectum/features/forms/ocr/document_mapper.dart';
import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/api/api_client.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_socket.dart';

class _Server implements HttpClientAdapter {
  int status = 200;
  String body = '{"ok":true,"data":{}}';
  bool isDown = false;
  Completer<void>? held;
  final calls = <RequestOptions>[];
  final sent = <List<int>>[];

  void say(Object data) => body = jsonEncode({'ok': true, 'data': data});

  void refuse(int code, String name, [String message = '']) {
    status = code;
    body = jsonEncode({
      'ok': false,
      'error': {'code': name, 'message': message},
    });
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    sent.add([
      if (requestStream != null)
        await for (final part in requestStream) ...part,
    ]);
    final wait = held;
    if (wait != null) {
      await Future.any([wait.future, ?cancelFuture]);
    }
    if (isDown) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'down',
      );
    }
    return ResponseBody.fromString(
      body,
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Store extends FakeStore {
  @override
  String? get token => 'tok';
}

class _Socket extends FakeSocket {
  final pushes = StreamController<Map<String, dynamic>>.broadcast();

  @override
  Stream<Map<String, dynamic>> get events => pushes.stream;
}

const _template = DocTemplate(
  id: '566202268082213',
  fp: [147722168260462],
  map: {'name': DocLocator(k: 'cell', l: 508214603349370, r: 1, c: 1)},
);

void main() {
  late _Server server;
  late _Store store;
  late _Socket socket;
  late DateTime now;
  late OcrRepository ocr;

  setUp(() {
    server = _Server();
    store = _Store();
    socket = _Socket();
    now = DateTime(2026, 1, 1);
    final dio = Dio(BaseOptions(baseUrl: 'https://host.test/api/sd'))
      ..httpClientAdapter = server;
    ocr = OcrRepository(ApiClient(store, dio: dio), store, socket, () => now);
  });

  Future<OcrException> failure([List<int> bytes = const [1]]) async {
    try {
      await ocr.read(Uint8List.fromList(bytes), 'image/jpeg');
    } on OcrException catch (e) {
      return e;
    }
    fail('read succeeded');
  }

  group('availability', () {
    test('on only for enabled true, asked with the session token', () async {
      server.say({'enabled': true});
      expect(await ocr.refresh(), isTrue);
      expect(ocr.isAvailable.value, isTrue);
      final call = server.calls.single;
      expect(call.method, 'GET');
      expect('${call.uri}', 'https://host.test/api/sd/ocr');
      expect(call.headers['Authorization'], 'Bearer tok');
    });

    test('false, plugin off and a network error are all no', () async {
      server.say({'enabled': false});
      expect(await ocr.refresh(), isFalse);
      server.refuse(403, 'plugin_off');
      expect(await ocr.refresh(isForced: true), isFalse);
      server
        ..status = 200
        ..isDown = true;
      expect(await ocr.refresh(isForced: true), isFalse);
    });

    test('an answer is kept for 30 s, a network failure is not', () async {
      server.say({'enabled': true});
      await ocr.refresh();
      now = now.add(const Duration(seconds: 29));
      await ocr.refresh();
      expect(server.calls, hasLength(1));
      now = now.add(const Duration(seconds: 2));
      await ocr.refresh();
      expect(server.calls, hasLength(2));
      server.isDown = true;
      await ocr.refresh(isForced: true);
      await ocr.refresh();
      expect(server.calls, hasLength(4));
    });

    test('asked again on plugins_changed and after a reconnect', () async {
      ocr.listen();
      server.say({'enabled': false});
      await ocr.refresh();
      server.say({'enabled': true});
      socket.pushes.add({'type': 'sd_event', 'event': 'plugins_changed'});
      await pumpEventQueue(times: 50);
      expect(ocr.isAvailable.value, isTrue);
      server.say({'enabled': false});
      socket.emitOnline();
      await pumpEventQueue(times: 50);
      expect(ocr.isAvailable.value, isFalse);
    });

    test('another person starts from no', () async {
      ocr.listen();
      server.say({'enabled': true});
      await ocr.refresh();
      store.switchTo('other');
      await pumpEventQueue();
      expect(ocr.isAvailable.value, isFalse);
    });
  });

  group('read', () {
    test('sends the raw bytes with the file type, trims the text', () async {
      server.say({'text': '  Name  Asha \n', 'pages': 1});
      final text = await ocr.read(Uint8List.fromList([9, 8, 7]), 'image/png');
      expect(text, 'Name  Asha');
      final call = server.calls.single;
      expect(call.method, 'POST');
      expect(call.path, '/ocr');
      expect(call.contentType, 'image/png');
      expect(call.receiveTimeout, const Duration(seconds: 120));
      expect(server.sent.single, [9, 8, 7]);
    });

    test('an unknown type goes as octet-stream', () async {
      server.say({'text': 'x'});
      await ocr.read(Uint8List.fromList([1]), '');
      expect(server.calls.single.contentType, 'application/octet-stream');
    });

    test('empty and too large are refused before sending', () async {
      expect((await failure(const [])).problem, OcrProblem.noFile);
      expect(
        (await failure(Uint8List(OcrRepository.maxBytes + 1))).problem,
        OcrProblem.tooLarge,
      );
      expect(server.calls, isEmpty);
    });

    test('no text found', () async {
      server.say({'text': '  \n '});
      expect((await failure()).problem, OcrProblem.noText);
    });

    for (final (status, code) in const [
      (401, 'unauthenticated'),
      (401, 'session_expired'),
      (403, 'plugin_off'),
      (429, 'rate_limited'),
      (413, 'too_large'),
      (400, 'invalid'),
      (400, 'bad_request'),
      (503, 'ocr_busy'),
      (503, 'ocr_unavailable'),
    ]) {
      test('$code keeps the server\'s code and words', () async {
        server.refuse(status, code, 'words of $code');
        final e = await failure();
        expect(e.problem, OcrProblem.refused);
        expect(e.code, code);
        expect(e.message, 'words of $code');
        expect(server.calls, hasLength(1));
      });
    }

    test('a failure with no body has no words of the HTTP client', () async {
      server
        ..status = 413
        ..body = '"<html>"';
      final e = await failure();
      expect((e.code, e.message), ('too_large', ''));
      server.isDown = true;
      expect((await failure()).message, '');
    });

    test('a cancelled read', () async {
      server.held = Completer<void>();
      final cancel = CancelToken();
      final read = ocr.read(Uint8List(1), 'image/png', cancel: cancel);
      await pumpEventQueue();
      cancel.cancel();
      await expectLater(
        read,
        throwsA(
          isA<OcrException>().having(
            (e) => e.problem,
            'problem',
            OcrProblem.cancelled,
          ),
        ),
      );
    });

    test('nothing of a scan is logged', () {
      for (final action in [
        'GET /ocr',
        'POST /ocr',
        'POST /ocr/maps/list',
        'POST /ocr/maps/save',
      ]) {
        expect(
          LogRedaction.body(action, {'ok': true, 'text': 'secret words'}),
          LogRedaction.redactedAction,
          reason: action,
        );
      }
    });
  });

  group('remembered mappings', () {
    test('list sends the form name and parses the templates', () async {
      server.say({
        'templates': [
          {..._template.toJson(), 'ts': 1},
          'rubbish',
        ],
      });
      final list = await ocr.templates('leave_request');
      expect(server.calls.single.path, '/ocr/maps/list');
      expect(server.calls.single.data, {'tstruct': 'leave_request'});
      expect(list.single.toJson(), _template.toJson());
    });

    test(
      'the server\'s order is kept: ids, times and repeats untouched',
      () async {
        Map<String, Object> t(String id, int ts) => {
          'id': id,
          'fp': [1, 2],
          'map': <String, Object>{},
          'ts': ts,
        };
        server.say({
          'templates': [t('9', 5), t('1', 900), t('5', 1), t('1', 2)],
        });
        final list = await ocr.templates('f');
        expect([for (final t in list) t.id], ['9', '1', '5', '1']);
        expect(bestTemplate(list, [1, 2]), same(list.last));
      },
    );

    test('the text is trimmed as the web trims it: U+0085 stays', () async {
      server.say({'text': '\uFEFF \u0085\nName  Asha \u00a0\n'});
      final text = await ocr.read(Uint8List.fromList([1]), 'image/png');
      expect(text, '\u0085\nName  Asha');
    });

    test('a list that fails is no templates', () async {
      server.refuse(403, 'plugin_off');
      expect(await ocr.templates('f'), isEmpty);
      server.isDown = true;
      expect(await ocr.templates('f'), isEmpty);
    });

    test('save sends integers as numbers', () async {
      server.say({'saved': true});
      expect(await ocr.save('f', _template), isTrue);
      final call = server.calls.single;
      expect(call.path, '/ocr/maps/save');
      expect(
        utf8.decode(server.sent.single),
        '{"tstruct":"f","template":{"id":"566202268082213",'
        '"fp":[147722168260462],'
        '"map":{"name":{"k":"cell","l":508214603349370,"r":1,"c":1}}}}',
      );
    });

    test('a failed save is silent', () async {
      server.refuse(429, 'rate_limited');
      expect(await ocr.save('f', _template), isFalse);
    });

    test('an empty map or a value out of range is never sent', () async {
      DocTemplate with_({
        String id = '1',
        List<int> fp = const [1],
        Map<String, DocLocator>? map,
      }) => DocTemplate(id: id, fp: fp, map: map ?? _template.map);
      const at = DocLocator(k: 'cell', l: 0, r: 0, c: 0);
      for (final bad in [
        with_(map: const {}),
        with_(id: ''),
        with_(id: '1' * 25),
        with_(id: 'a1'),
        with_(fp: List.filled(61, 1)),
        with_(fp: [-1]),
        with_(fp: [OcrRepository.maxHash + 1]),
        with_(map: {'x' * 101: at}),
        with_(map: {for (var i = 0; i < 201; i++) 'f$i': at}),
        with_(map: const {'a': DocLocator(k: 'x', l: 0, r: 0, c: 0)}),
        with_(map: const {'a': DocLocator(k: 'row', l: 0, r: 100001, c: 0)}),
      ]) {
        expect(await ocr.save('f', bad), isFalse);
      }
      for (final name in ['', 'two words', 'पत्र', 'x' * 121]) {
        expect(await ocr.save(name, _template), isFalse, reason: name);
        expect(await ocr.templates(name), isEmpty, reason: name);
      }
      expect(server.calls, isEmpty);
    });
  });
}
