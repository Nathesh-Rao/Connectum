import 'package:connectum/data/repositories/form_submitter.dart';
import 'package:connectum/data/db/app_database.dart';
import 'package:connectum/data/models/approval.dart';
import 'package:connectum/data/models/form_card.dart';
import 'package:connectum/data/models/form_submission.dart';
import 'package:connectum/data/models/submission_verdict.dart';
import 'package:connectum/data/models/ticket.dart';
import 'package:connectum/data/records/record_commands.dart';
import 'package:connectum/data/repositories/form_options_repository.dart';
import 'package:connectum/data/repositories/message_repository.dart';
import 'package:connectum/data/repositories/submission_repository.dart';
import 'package:connectum/data/repositories/ticket_repository.dart';
import 'package:connectum/data/socket/socket_service.dart';
import 'package:connectum/features/inbox/models/approval_pane.dart';
import 'package:connectum/features/inbox/models/inbox_record_tone.dart';
import 'package:connectum/features/inbox/widgets/approval_card.dart';
import 'package:connectum/features/inbox/widgets/inbox_card_frame.dart';
import 'package:connectum/features/tickets/models/ticket_rows.dart';
import 'package:connectum/features/tickets/ticket_detail_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_socket.dart';
import 'ticket_fixtures.dart';

Future<void> _settle() async {
  for (var i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class _Db extends Fake implements AppDatabase {
  final updates = <(String, List<Object?>)>[];

  @override
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> args = const [],
  ]) async => [];

  @override
  Future<int> update(String sql, [List<Object?> args = const []]) async {
    updates.add((sql, args));
    return 1;
  }
}

class _Messages extends Fake implements MessageRepository {}

class _Options extends Fake implements FormOptionsRepository {}

Map<String, dynamic> _row(
  String by, {
  String? status,
  Map<String, dynamic>? rejection,
  bool? canEdit,
}) => {
  'id': 24,
  'tstruct': 'punch',
  'by': by,
  'holder': by,
  'ts': 5,
  'values': {'title': 'Punch in', 'stage': 'Open', 'secret': 'x'},
  'status': ?status,
  'rejection': ?rejection,
  'canEdit': ?canEdit,
};

Map<String, dynamic> _mine(Map<String, dynamic> row) => {
  'submissions': [row],
  'structures': {
    'punch': {
      'caption': 'Punch in',
      'fields': {'title': 'Title', 'stage': 'Stage', 'secret': 'Secret'},
      'hiddenFields': ['secret'],
      'status': {
        'field': 'stage',
        'statuses': ['Open', 'Done'],
        'final': ['Done'],
      },
    },
  },
  'total': 1,
  'hasMore': false,
  'next': null,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('which unsettled status can be edited and sent again', () {
    Ticket t(String status, {Map<String, dynamic>? rejection}) =>
        Ticket.tryParse(_row('ana', status: status, rejection: rejection), {})!;

    test('returned can; rejected never; pending no', () {
      expect(t('returned').isReturned, isTrue);
      expect(t('returned').isDeclined, isFalse);
      expect(t('rejected').isReturned, isFalse);
      expect(t('rejected').isDeclined, isTrue);
      expect(t('pending').isReturned, isFalse);
      expect(t('pending').isDeclined, isFalse);
      expect(t('approved').isDeclined, isFalse);
    });

    test(
      'old data: rejected with rejection.allowResubmit is read as returned',
      () {
        final old = t('rejected', rejection: {'allowResubmit': true});
        expect(old.isReturned, isTrue);
        expect(old.isDeclined, isFalse);
        expect(
          t('rejected', rejection: {'allowResubmit': false}).isDeclined,
          isTrue,
        );
      },
    );

    test('a stored submission: the same rule', () {
      FormSubmission s(String? status, String? rejection) => FormSubmission(
        submissionId: '1',
        tstruct: 'f',
        byUser: 'me',
        ts: 0,
        valuesJson: '{}',
        syncState: 'synced',
        status: status,
        rejectionJson: rejection,
      );
      expect(s('returned', null).canResubmit, isTrue);
      expect(s('rejected', null).canResubmit, isFalse);
      expect(s('rejected', '{"allowResubmit":false}').canResubmit, isFalse);
      expect(s('rejected', '{"allowResubmit":true}').canResubmit, isTrue);
      expect(s('rejected', '{"returned":true}').canResubmit, isTrue);
      expect(s('rejected', 'not json').canResubmit, isFalse);
      expect(s('pending', '{"allowResubmit":true}').canResubmit, isFalse);
    });

    test('a card: returned is fixed and resent, rejected is neither', () {
      FormCardData card(String status, {bool canResubmit = false}) =>
          FormCardData(
            id: '1',
            caption: 'F',
            structure: 'f',
            scope: 'user',
            by: 'me',
            ts: 0,
            entries: const [],
            status: status,
            canResubmit: canResubmit,
          );
      expect(card('returned').canFix('me'), isTrue);
      expect(card('returned').canEdit('me'), isFalse);
      expect(card('rejected').canFix('me'), isFalse);
      expect(card('rejected').canEdit('me'), isFalse);
      expect(card('rejected', canResubmit: true).canFix('me'), isTrue);
      expect(card('pending').canEdit('me'), isFalse);
    });
  });

  group('the record screen', () {
    late FakeSocket socket;
    late TicketRepository repo;
    late TicketDetailController c;

    setUp(() {
      socket = FakeSocket()..goOnline();
      repo = TicketRepository(
        socket,
        FakeStore(user: 'ana'),
        FakeConversations(),
      )..onInit();
    });
    tearDown(() {
      c.onClose();
      repo.onClose();
    });

    Future<void> open(Map<String, dynamic> row) async {
      socket.answers[RecordCmd.mine] = _mine(row);
      await repo.mine(as: 'with');
      socket.answers[RecordCmd.get] = {'submission': row};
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
      'returned: the author may fix and resend, and it says Returned',
      () async {
        await open(_row('ana', status: 'returned'));
        expect(c.canFix, isTrue);
        expect(c.canEdit, isTrue);
        expect(c.cardStatus, InboxCardStatus.returned);
      },
    );

    test('rejected: final, no Edit and no Fix and send again', () async {
      await open(_row('ana', status: 'rejected'));
      expect(c.canFix, isFalse);
      expect(c.canEdit, isFalse);
      expect(c.cardStatus, InboxCardStatus.rejected);
    });

    test('rejected with canEdit true is still final', () async {
      await open(_row('ana', status: 'rejected', canEdit: true));
      expect(c.canEdit, isFalse);
    });

    test('an old decline that allowed a resend is read as returned', () async {
      await open(
        _row('ana', status: 'rejected', rejection: {'allowResubmit': true}),
      );
      expect(c.canFix, isTrue);
      expect(c.canEdit, isTrue);
      expect(c.cardStatus, InboxCardStatus.returned);
    });

    test(
      'hiddenFields are not drawn but the record still holds them',
      () async {
        await open(_row('ana', status: 'returned'));
        final ticket = c.ticket.value!;
        expect(ticket.values.containsKey('secret'), isTrue);
        expect(ticket.form!.hiddenFields, {'secret'});
        final shown = [
          for (final r in ticketValueRows(ticket)) '${r.label}=${r.value}',
        ];
        expect(shown.any((r) => r.contains('Secret')), isFalse);
        expect(shown.any((r) => r.contains('Punch in')), isTrue);
      },
    );
  });

  group('status words and tones', () {
    Approval req(String status, {bool returned = false}) =>
        Approval(id: 1, type: 'submission', status: status, returned: returned);

    test('a returned request keeps status rejected; returned or returnTo '
        'tells it apart', () {
      expect(ApprovalPane.tagOf(req('rejected')), 'Declined');
      expect(ApprovalPane.tagOf(req('rejected', returned: true)), 'Returned');
      expect(ApprovalPane.tagOf(req('returned')), 'Returned');
      expect(approvalStatusOf(req('rejected')), InboxCardStatus.rejected);
      expect(
        approvalStatusOf(req('rejected', returned: true)),
        InboxCardStatus.returned,
      );
      expect(approvalStatusOf(req('returned')), InboxCardStatus.returned);
      expect(
        InboxCardStatus.returned.tone,
        isNot(InboxCardStatus.rejected.tone),
      );
    });

    test('a returned request is still listed with the declined', () {
      expect(
        ApprovalPane.stateOf(req('rejected', returned: true)).name,
        'rejected',
      );
      expect(ApprovalPane.isListed(req('rejected', returned: true)), isTrue);
    });

    test('a record state: returned is its own, declined stays red', () {
      expect(recordStateOf(isReturned: true), InboxState.returned);
      expect(recordStateOf(isDeclined: true), InboxState.rejected);
      expect(recordStateOf(statusText: 'Returned'), InboxState.returned);
      expect(inboxStateWords[InboxState.returned], 'Returned');
    });
  });

  group('submission_rejected', () {
    test('data.status and data.allowResubmit tell a decline from a return', () {
      SubmissionVerdict? v(Map<String, dynamic> d) =>
          SubmissionVerdict.tryParse(d);
      expect(v({'submissionId': 5, 'status': 'rejected'})!.status, 'rejected');
      expect(v({'submissionId': 5, 'status': 'returned'})!.status, 'returned');
      expect(
        v({
          'submissionId': 5,
          'status': 'returned',
          'allowResubmit': true,
        })!.isReturned,
        isTrue,
      );
      expect(
        v({
          'submissionId': 5,
          'status': 'rejected',
          'allowResubmit': false,
        })!.isReturned,
        isFalse,
      );
      expect(
        v({'submissionId': '5'})!.isReturned,
        isFalse,
        reason: 'old server',
      );
      expect(v({'submissionId': 5, 'allowResubmit': true})!.isReturned, isTrue);
      expect(v({'id': 6, 'status': 'returned'})!.id, 6);
      expect(v({'status': 'returned'}), isNull);
      expect(SubmissionVerdict.tryParse('x'), isNull);
    });

    test('the ticket repository updates the record it knows', () async {
      final socket = FakeSocket()..goOnline();
      final repo = TicketRepository(
        socket,
        FakeStore(user: 'ana'),
        FakeConversations(),
      )..onInit();
      addTearDown(repo.onClose);
      socket.answers[RecordCmd.mine] = _mine(_row('ana', status: 'pending'));
      await repo.mine(as: 'with');
      expect(repo.known(24)!.recordStatus, 'pending');

      repo.onEvent({
        'type': 'sd_event',
        'event': 'submission_rejected',
        'data': {
          'submissionId': 24,
          'status': 'returned',
          'allowResubmit': true,
        },
      });
      expect(repo.known(24)!.recordStatus, 'returned');
      expect(repo.known(24)!.isReturned, isTrue);

      repo.onEvent({
        'type': 'sd_event',
        'event': 'submission_rejected',
        'data': {
          'submissionId': 24,
          'status': 'rejected',
          'allowResubmit': false,
        },
      });
      expect(repo.known(24)!.recordStatus, 'rejected');
      expect(repo.known(24)!.isDeclined, isTrue);
    });

    test(
      'resync (and an event with no tstruct) refreshes every list',
      () async {
        final repo = TicketRepository(
          FakeSocket()..goOnline(),
          FakeStore(user: 'ana'),
          FakeConversations(),
        )..onInit();
        addTearDown(repo.onClose);
        var refreshed = 0;
        final sub = repo.refreshes.listen((_) => refreshed++);
        addTearDown(sub.cancel);
        repo.onEvent({'type': 'sd_event', 'event': 'resync', 'data': {}});
        await Future<void>.delayed(
          TicketRepository.burst + const Duration(milliseconds: 100),
        );
        expect(refreshed, 1);
      },
    );

    test(
      'the submission repository writes the status and the resend flag',
      () async {
        final socket = FakeSocket()..goOnline();
        socket.answers['submissions.list'] = const SocketCallError(
          'rate_limited',
        );
        final db = _Db();
        final repo = SubmissionRepository(
          db,
          FakeStore(user: 'ana'),
          socket,
          _Messages(),
          _Options(),
        );
        await repo.onEvent({
          'type': 'sd_event',
          'event': 'submission_rejected',
          'data': {
            'submissionId': 24,
            'status': 'returned',
            'allowResubmit': true,
          },
        });
        final sql = db.updates.firstWhere((u) => u.$1.contains('SET status'));
        expect(sql.$2[0], 'returned');
        expect(sql.$2[1], contains('"allowResubmit":true'));
        expect(sql.$2.last, '24');

        await repo.onEvent({
          'type': 'sd_event',
          'event': 'submission_rejected',
          'data': {'submissionId': 24, 'status': 'rejected'},
        });
        final decline = db.updates.lastWhere(
          (u) => u.$1.contains('SET status'),
        );
        expect(decline.$2[0], 'rejected');
        expect(decline.$2[1], contains('"allowResubmit":false'));

        await repo.onEvent({'type': 'sd_event', 'event': 'other', 'data': {}});
        expect(
          db.updates.where((u) => u.$1.contains('SET status')),
          hasLength(2),
        );
      },
    );

    test('the refusals of a resend and an edit are told in words', () {
      for (final code in ['not_resubmittable', 'submission_locked']) {
        expect(
          FormSubmitter.wordsOf(SocketCallError(code, 'As said.')),
          'As said.',
        );
      }
      expect(
        FormSubmitter.wordsOf(const SocketCallError('not_resubmittable')),
        contains('decline is final'),
      );
      expect(
        FormSubmitter.wordsOf(const SocketCallError('submission_locked')),
        contains('approved'),
      );
    });
  });

  group('submission.get files', () {
    test('names every file by id, also those of a repeating section', () {
      final files = SavedFile.parseAll({
        'photo': [
          {'id': 'f1', 'name': 'front.jpg', 'mime': 'image/jpeg', 'size': 10},
        ],
        'lines.0.scan': [
          {'id': 'f2', 'name': 'bill.pdf', 'size': 20},
        ],
        'bad': 'x',
      });
      expect(files['f1']!.name, 'front.jpg');
      expect(files['f1']!.size, 10);
      expect(files['f2']!.name, 'bill.pdf');
      expect(files, hasLength(2));
      expect(SavedFile.parseAll(null), isEmpty);
    });
  });
}
