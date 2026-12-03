import 'package:connectum/data/socket/socket_service.dart';
import 'package:connectum/data/records/record_commands.dart';
import 'package:connectum/data/repositories/ticket_repository.dart';
import 'package:connectum/features/tickets/ticket_detail_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_socket.dart';
import 'ticket_fixtures.dart';

Future<void> _settle() async {
  for (var i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Map<String, dynamic> _row(String by, {bool? canEdit, String? status}) => {
  'id': 24,
  'tstruct': 'punch',
  'by': by,
  'holder': by,
  'ts': 5,
  'values': {'title': 'Punch in', 'stage': 'Open'},
  'status': ?status,
  'canEdit': ?canEdit,
};

Map<String, dynamic> _mine(Map<String, dynamic> row, {bool? canEdit}) => {
  'submissions': [row],
  'structures': {
    'punch': {
      'caption': 'Punch in',
      'fields': {'title': 'Title', 'stage': 'Stage'},
      'status': {
        'field': 'stage',
        'statuses': ['Open', 'Done'],
        'final': ['Done'],
      },
      if (canEdit == false) 'creatorCanEdit': false,
    },
  },
  'total': 1,
  'hasMore': false,
  'next': null,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSocket socket;
  late TicketRepository repo;
  late TicketDetailController c;

  setUp(() {
    socket = FakeSocket()..goOnline();
    repo = TicketRepository(socket, FakeStore(user: 'ana'), FakeConversations())
      ..onInit();
  });

  tearDown(() {
    c.onClose();
    repo.onClose();
  });

  /// The record screen after the list said [list] and `submission.get` said
  /// [get].
  Future<void> open({
    required Map<String, dynamic> list,
    required Map<String, dynamic> get,
  }) async {
    socket.answers[RecordCmd.mine] = list;
    await repo.mine(as: 'with');
    socket.answers[RecordCmd.get] = {'submission': get};
    socket.answers[RecordCmd.actions] = const SocketCallError('not_found');
    socket.answers[RecordCmd.history] = fixtureData('submission_history');
    c = TicketDetailController(
      ticketId: 24,
      tickets: repo,
      files: FakeFiles(),
      connectivity: FakeConnectivity(),
    )..onInit();
    await _settle();
  }

  test(
    'my own record, form on, no canEdit sent (a records.mine row): no Edit',
    () async {
      await open(list: _mine(_row('ana')), get: _row('ana'));
      expect(c.canEdit, isFalse);
      expect(c.canFix, isFalse);
    },
  );

  test('my own record with canEdit true: Edit', () async {
    await open(list: _mine(_row('ana')), get: _row('ana', canEdit: true));
    expect(c.canEdit, isTrue);
  });

  test('an approved record: no Edit, whatever canEdit says', () async {
    await open(
      list: _mine(_row('ana', status: 'approved')),
      get: _row('ana', canEdit: true, status: 'approved'),
    );
    expect(c.canEdit, isFalse);
  });

  test('my own record of a form that stopped it: no Edit', () async {
    await open(list: _mine(_row('ana'), canEdit: false), get: _row('ana'));
    expect(c.canEdit, isFalse);
  });

  test(
    'submission.get says canEdit false for my own record: no Edit',
    () async {
      await open(list: _mine(_row('ana')), get: _row('ana', canEdit: false));
      expect(c.canEdit, isFalse);
    },
  );

  test('the switch wins over a canEdit true on my own record', () async {
    await open(
      list: _mine(_row('ana'), canEdit: false),
      get: _row('ana', canEdit: true),
    );
    expect(c.canEdit, isFalse);
  });

  test(
    "someone else's record: only when the server said canEdit true",
    () async {
      await open(list: _mine(_row('rhea')), get: _row('rhea', canEdit: true));
      expect(c.canEdit, isTrue);
    },
  );

  test("someone else's record with no canEdit or false: no Edit", () async {
    await open(list: _mine(_row('rhea')), get: _row('rhea'));
    expect(c.canEdit, isFalse);
  });

  test('a record waiting for approval: the lock wins', () async {
    await open(
      list: _mine(_row('ana', status: 'pending')),
      get: _row('ana', canEdit: true, status: 'pending'),
    );
    expect(c.canEdit, isFalse);
  });
}
