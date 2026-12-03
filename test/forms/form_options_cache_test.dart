import 'package:connectum/data/db/app_database.dart';
import 'package:connectum/data/repositories/form_options_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_socket.dart';

class _Db extends Fake implements AppDatabase {
  final kept = <List<Object?>>[];

  @override
  Future<int> insert(String sql, [List<Object?> args = const []]) async {
    if (sql.contains('INTO form_choice_cache')) kept.add(args);
    return 1;
  }

  @override
  Future<int> update(String sql, [List<Object?> args = const []]) async {
    if (sql.startsWith('DELETE FROM form_choice_cache')) {
      kept.removeWhere((r) => r[0] == args[0] && r[1] == args[1]);
    }
    return 1;
  }

  @override
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> args = const [],
  ]) async => [
    for (final r in kept)
      if (r[0] == args[0] &&
          r[1] == args[1] &&
          r[2] == args[2] &&
          r[3] == args[3] &&
          r[4] == args[4])
        {
          'reply_json': r[5],
          'etag': r[6],
          'cache_sec': r[7],
          'fetched_ts': r[8],
          'rev': r[9],
        },
  ];
}

void main() {
  late _Db db;
  late FakeSocket socket;
  late FormOptionsRepository repo;

  Future<void> keep(int cacheSec) => repo.keepChoices(
    'org',
    'me',
    'leave',
    'manager',
    FormOptionsRepository.cacheKey({}),
    {
      'options': [
        {'value': 'a', 'label': 'A'},
      ],
    },
    cacheSec: cacheSec,
  );

  setUp(() {
    db = _Db();
    socket = FakeSocket()..goOnline();
    socket.answers['form.options'] = {
      'options': [
        {'value': 'a', 'label': 'A'},
      ],
      'cacheSec': 0,
    };
    repo = FormOptionsRepository(db, FakeStore(), socket);
  });

  Future<void> read() => repo.fieldRows(
    form: 'leave',
    scope: 'user',
    field: 'manager',
    values: {},
  );

  test('cacheSec 0 always asks the server', () async {
    await keep(0);
    await read();
    await read();
    expect(socket.count('form.options'), 2);
  });

  test('a positive cacheSec still reuses the kept list', () async {
    await keep(60);
    await read();
    await read();
    expect(socket.count('form.options'), 0);
  });

  test('a save clears the kept lists of this person', () async {
    await keep(60);
    await repo.dropAfterSave();
    await read();
    expect(socket.count('form.options'), 1);
  });
}
