import 'package:connectum/data/db/app_database.dart';
import 'package:connectum/data/models/form_card.dart';
import 'package:connectum/data/models/session_info.dart';
import 'package:connectum/data/repositories/form_options_repository.dart';
import 'package:connectum/data/repositories/form_submitter.dart';
import 'package:connectum/data/repositories/message_repository.dart';
import 'package:connectum/data/repositories/submission_repository.dart';
import 'package:connectum/data/session_store.dart';
import 'package:connectum/data/socket/socket_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Session extends Fake implements SessionStore {
  @override
  final current = Rxn<SessionInfo>(
    const SessionInfo(orgId: 'org', userId: 'me', expiresTs: 1 << 50),
  );
  @override
  String? get orgId => 'org';
  @override
  String? get userId => 'me';
  @override
  bool get hasSession => true;
}

class _Socket extends Fake implements SocketService {
  final calls = <({String action, Map<String, dynamic> args})>[];
  Object? saveAnswer;
  List<Map<String, dynamic>> list = const [];

  @override
  final connection = SocketState.online.obs;
  @override
  bool get isOnline => true;

  @override
  Future<Map<String, dynamic>> sdCall(
    String action,
    Map<String, dynamic> args, {
    Duration timeout = const Duration(seconds: 12),
  }) async {
    calls.add((action: action, args: args));
    if (action == 'submissions.list') {
      return {'submissions': list, 'hasMore': false};
    }
    final a = saveAnswer;
    if (a is SocketCallError) throw a;
    return (a as Map<String, dynamic>?) ??
        {
          'submission': {'id': 7, 'tstruct': 'f', 'by': 'me', 'values': {}},
          'recordStatus': 'saved',
        };
  }
}

class _Options extends Fake implements FormOptionsRepository {
  @override
  Future<void> dropAfterSave() async {}
}

class _Messages extends Fake implements MessageRepository {
  @override
  Future<void> reloadAfterLocalChange() async {}
}

Map<String, dynamic> _row({bool? canEdit, String? status}) => {
  'id': 7,
  'tstruct': 'f',
  'by': 'me',
  'ts': 1,
  'values': {'x': 'saved'},
  'status': ?status,
  'canEdit': ?canEdit,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late AppDatabase db;
  late _Socket socket;
  late SubmissionRepository repo;

  Future<Database> open(int version) => databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      singleInstance: false,
      version: version,
      onCreate: (d, v) => AppDatabase.migrate(d, 0, v),
    ),
  );

  setUp(() async {
    db = AppDatabase.withDatabase(await open(AppDatabase.schemaVersion));
    socket = _Socket();
    repo = SubmissionRepository(db, _Session(), socket, _Messages(), _Options())
      ..pageGap = Duration.zero;
  });

  test('version 19 adds can_edit; a row from before has none', () async {
    final old = await open(18);
    await old.rawInsert(
      'INSERT INTO form_submissions(org_id, user_id, submission_id) '
      "VALUES('org','me','1')",
    );
    await AppDatabase.migrate(old, 18, 19);
    final rows = await old.rawQuery('SELECT can_edit FROM form_submissions');
    expect(rows.single['can_edit'], isNull);
    expect(AppDatabase.schemaVersion, greaterThanOrEqualTo(19));
    await old.close();
  });

  // (canEdit on the row, status, Edit offered)
  for (final (canEdit, status, offered) in <(bool?, String?, bool)>[
    (true, null, true),
    (false, null, false),
    (null, null, false),
    (true, 'pending', false),
    (true, 'approved', false),
    (true, 'rejected', false),
    // Returned is fixed and resent, not edited.
    (true, 'returned', false),
  ]) {
    test('canEdit $canEdit, status $status: Edit $offered', () async {
      socket.list = [_row(canEdit: canEdit, status: status)];
      await repo.syncFromServer();
      expect(socket.calls.single.args['withDetails'], isTrue);
      final card = FormCardData.fromSubmission(repo.submissionById('7')!);
      expect(card.canEdit('me'), offered);
      expect(card.canFix('me'), status == 'returned');
    });
  }

  test('the answer of a save keeps what the list said', () async {
    socket.list = [_row(canEdit: true)];
    await repo.syncFromServer();
    final out = await repo.send(
      const FormSave(
        kind: FormSaveKind.edit,
        name: 'f',
        values: {'x': 'new'},
        cid: 'c1',
        submissionId: '7',
      ),
    );
    expect(out.isSaved, isTrue);
    expect(repo.submissionById('7')!.canEdit, isTrue);
  });
}
