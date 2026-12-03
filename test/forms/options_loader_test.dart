import 'dart:async';

import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/form_options_repository.dart';
import 'package:connectum/data/repositories/options_loader.dart';
import 'package:connectum/data/socket/read_gate.dart';
import 'package:connectum/data/socket/socket_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_socket.dart';
import '../support/options_fakes.dart';

void main() {
  late FakeSocket socket;
  late FakeStore store;
  late FormOptionsRepository repo;
  late OptionsLoader loader;
  late List<Duration> waited;

  setUp(() {
    socket = FakeSocket()..goOnline();
    store = FakeStore();
    repo = FormOptionsRepository(OptionsDb(), store, socket);
    waited = [];
    loader = OptionsLoader(repo, store, delay: (d) async => waited.add(d));
    socket.answers['form.options'] = {
      'options': [
        {'value': 'a', 'label': 'A'},
      ],
    };
  });

  OptionsRequest ask({
    String field = 'shop',
    Map<String, dynamic> values = const {'city': 'Goa'},
    String rev = '1',
    bool isQuery = false,
  }) => OptionsRequest(
    form: 'f',
    scope: 'user',
    field: field,
    values: values,
    rev: rev,
    isQuery: isQuery,
  );

  Matcher code(String c) =>
      throwsA(isA<SocketCallError>().having((e) => e.code, 'code', c));

  test('the same ask in flight is one call; its answer is reused', () async {
    final gate = Completer<void>();
    socket.held['form.options'] = gate.future;
    final first = loader.load(ask());
    final second = loader.load(ask());
    gate.complete();
    await Future.wait([first, second]);
    await loader.load(ask());
    expect(socket.count('form.options'), 1);
  });

  test('other parents, another rev: asked again', () async {
    await loader.load(ask());
    await loader.load(ask(values: {'city': 'Pune'}));
    await loader.load(ask(rev: '2'));
    expect(socket.count('form.options'), 3);
    expect(loader.peek(ask()), isNull, reason: 'the old rev is gone');
  });

  test(
    'sign-out, another organisation and a save drop what was kept',
    () async {
      await loader.load(ask());
      store.switchTo(null);
      expect(loader.peek(ask()), isNull);
      store.switchTo('me');
      await loader.load(ask());
      store.switchTo('me', org: 'other');
      expect(loader.peek(ask()), isNull);
      await loader.load(ask());
      await repo.dropAfterSave();
      expect(loader.peek(ask()), isNull);
    },
  );

  test('busy and rate_limited are retried with growing waits', () async {
    var n = 0;
    socket.answers['form.options'] = (Map<String, dynamic> _) {
      n++;
      if (n == 1) throw const SocketCallError('busy');
      if (n == 2) throw const SocketCallError('rate_limited');
      return {
        'options': ['x'],
      };
    };
    final rows = await loader.load(ask());
    expect(rows.choices.single.value, 'x');
    expect(waited, hasLength(2));
    expect(waited[0].inMilliseconds, inInclusiveRange(320, 480));
    expect(waited[1].inMilliseconds, inInclusiveRange(800, 1200));
  });

  test('a timeout that never ends is an error after three retries', () async {
    socket.answers['form.options'] = const SocketCallError('timeout');
    await expectLater(loader.load(ask()), code('timeout'));
    expect(socket.count('form.options'), 4);
    expect(loader.peek(ask()), isNull);
  });

  test(
    'a refusal is not retried, and an unreadable reply is an error',
    () async {
      socket.answers['form.options'] = const SocketCallError(
        'forbidden',
        'No.',
      );
      await expectLater(loader.load(ask()), code('forbidden'));
      expect(socket.count('form.options'), 1);
      socket.answers['form.options'] = <String, dynamic>{};
      await expectLater(loader.load(ask()), code('bad_reply'));
    },
  );

  test('waiting is neither kept nor polled', () async {
    socket.answers['form.options'] = {'waiting': true, 'options': []};
    final rows = await loader.load(ask());
    expect(rows.isWaiting, isTrue);
    expect(waited, isEmpty);
    expect(socket.count('form.options'), 1);
    expect(loader.peek(ask()), isNull);
  });

  for (final (isQuery, limit) in [(false, 3), (true, 8)]) {
    test(
      '${isQuery ? 'query' : 'data source'}: at most $limit at once',
      () async {
        final gate = Completer<void>();
        socket.held['form.options'] = gate.future;
        final all = [
          for (var i = 0; i < 20; i++)
            loader.load(ask(values: {'city': '$i'}, isQuery: isQuery)),
        ];
        await pumpEventQueue();
        expect(socket.count('form.options'), limit);
        gate.complete();
        await Future.wait(all);
        expect(socket.count('form.options'), 20);
      },
    );
  }

  test('an ask nobody wants any more is never sent', () async {
    final gate = Completer<void>();
    socket.held['form.options'] = gate.future;
    final running = [
      for (var i = 0; i < 3; i++) loader.load(ask(values: {'city': '$i'})),
    ];
    var isWanted = true;
    final queued = loader.load(
      ask(values: {'city': 'late'}),
      isWanted: () => isWanted,
    );
    final dropped = expectLater(queued, throwsA(isA<OptionsDropped>()));
    await pumpEventQueue();
    isWanted = false;
    gate.complete();
    await Future.wait(running);
    await dropped;
    expect(socket.count('form.options'), 3);
  });

  test('the shared read budget holds the loader back', () async {
    var now = DateTime(2026);
    final gate = ReadGate(now: () => now);
    for (var i = 0; i < ReadGate.budget; i++) {
      gate.markStart();
    }
    final held = OptionsLoader(
      repo,
      store,
      gate: gate,
      delay: (d) async => now = now.add(d),
    );
    await held.load(ask());
    expect(now, DateTime(2026).add(ReadGate.window));
  });

  group('the reply', () {
    test('a data source: values from options, columns from the rows', () {
      final rows = FieldRows.fromReply({
        'options': [
          {'value': 'P1', 'label': 'Alpha'},
        ],
        'columns': ['id', 'name'],
        'rows': [
          {'id': 'P1', 'name': 'Alpha'},
        ],
      });
      expect(rows.choices.single.label, 'Alpha');
      expect(rows.choices.single.raw, {'id': 'P1', 'name': 'Alpha'});
    });

    test('a column called value does not replace the value column', () {
      final rows = FieldRows.fromReply({
        'options': [
          {'value': 'P1', 'label': 'Alpha'},
        ],
        'columns': ['id', 'value'],
        'rows': [
          {'id': 'P1', 'value': '9'},
        ],
      }, valueColumn: 'id');
      expect(rows.choices.single.raw?['value'], '9');
    });
  });
}
