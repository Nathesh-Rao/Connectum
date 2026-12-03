import 'package:connectum/core/widgets/app_state_view.dart';
import 'package:connectum/data/models/approval.dart';
import 'package:connectum/data/socket/connectivity_service.dart';
import 'package:connectum/data/socket/socket_service.dart';
import 'package:connectum/features/inbox/inbox_controller.dart';
import 'package:connectum/features/inbox/models/approval_entries.dart';
import 'package:connectum/features/inbox/models/approval_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'inbox_screen_support.dart';
import 'inbox_support.dart';

Map<String, dynamic> raw(
  int id, {
  String type = 'submission',
  String status = 'pending',
  bool canRespond = true,
  String direction = 'incoming',
  int? createdTs,
  String? resolvedBy,
  bool returned = false,
  String from = 'rhea',
  Map<String, dynamic> extra = const {},
}) => {
  'id': id,
  'type': type,
  'status': status,
  'from': from,
  'fromUser': from,
  'fromName': 'Rhea',
  'resolvedBy': ?resolvedBy,
  if (returned) 'returned': true,
  'approvers': ['ana'],
  'direction': direction,
  'canRespond': canRespond,
  'createdTs': createdTs ?? 1000 + id,
  'data': {'caption': 'Expense $id'},
  ...extra,
};

Map<String, dynamic> page(List<Map<String, dynamic>> rows) => {
  'requests': rows,
  'total': rows.length,
  'hasMore': false,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InboxRig rig;

  InboxController start(InboxRig r, {List<Map<String, dynamic>>? rows}) {
    rig = r;
    addTearDown(r.dispose);
    r.routes['records.query'] = (_) => queryReply([record(1)]);
    r.routes['req.list'] = (_) => page(
      rows ??
          [
            raw(1),
            raw(2, type: 'associate'),
            raw(3, canRespond: false, direction: 'outgoing'),
            raw(4, status: 'accepted', canRespond: false),
          ],
    );
    r.controller.onInit();
    return r.controller;
  }

  group('the button and the count', () {
    test(
      'the Inbox tab reads req.list once; the count is waiting for me',
      () async {
        final c = start(InboxRig());
        await settle();
        expect(rig.asked.where((a) => a == 'req.list'), hasLength(1));
        expect(c.approvals.count, 2);
      },
    );

    test('a tab shows the pane and back, saving nothing', () async {
      final c = start(InboxRig());
      await settle();
      expect(c.isApprovalsOpen, isFalse);
      c.selectTab(1);
      expect(c.isApprovalsOpen, isTrue);
      c.selectTab(0);
      expect(c.isApprovalsOpen, isFalse);
      expect(rig.asked.where((a) => a == 'req.list'), hasLength(1));
    });

    test('a request from the shell opens the pane, once', () async {
      final r = InboxRig();
      r.shell.approvalsRequest.value = true;
      final c = start(r);
      await settle();
      expect(c.isApprovalsOpen, isTrue);
      expect(r.shell.approvalsRequest.value, isFalse);
      c.selectTab(0);
      r.shell.approvalsRequest.value = true;
      await settle();
      expect(c.isApprovalsOpen, isTrue);
    });

    test('Apply and Clear close the pane', () async {
      final c = start(InboxRig());
      await settle();
      c.openApprovals();
      c.applyFilter(c.filter.value.copyWith(wheres: const []));
      expect(c.isApprovalsOpen, isFalse);
      c.openApprovals();
      c.clearFilter();
      expect(c.isApprovalsOpen, isFalse);
    });

    test('a new session closes the pane and forgets the list', () async {
      final c = start(InboxRig());
      await settle();
      c.openApprovals();
      rig.store.switchTo('zed');
      await settle();
      expect(c.isApprovalsOpen, isFalse);
    });
  });

  group('the pane', () {
    test(
      'rows: every listed state (a settled sign-up is not), newest first, with the chip counts',
      () async {
        final c = start(
          InboxRig(),
          rows: [
            raw(1, createdTs: 10),
            raw(
              2,
              status: 'rejected',
              canRespond: false,
              createdTs: 30,
              resolvedBy: 'ana',
            ),
            raw(
              3,
              status: 'accepted',
              canRespond: false,
              createdTs: 20,
              resolvedBy: 'ana',
            ),
            raw(
              4,
              type: 'onboarding',
              status: 'accepted',
              canRespond: false,
              createdTs: 40,
            ),
            raw(5, status: 'ignored', canRespond: false, createdTs: 50),
          ],
        );
        await settle();
        final a = c.approvals;
        expect([for (final r in a.rows) r.id], [2, 3, 1]);
        expect(
          {for (final e in a.primaryCounts.entries) e.key.name: e.value},
          {'all': 3, 'pending': 1, 'approved': 1, 'requests': 3, 'rejected': 1},
        );
        a.pickPrimary(ApprovalPrimary.rejected);
        expect([for (final r in a.rows) r.id], [2]);
      },
    );

    test('the Inbox search narrows the approvals', () async {
      final c = start(InboxRig());
      await settle();
      c.selectTab(1);
      c.onQueryChanged('Expense 2');
      await settle();
      expect(c.approvals.rows, isEmpty);
      c.onQueryChanged('Expense 1');
      expect([for (final r in c.approvals.rows) r.id], [1]);
      c.onQueryChanged('zzz');
      expect(c.approvals.viewState, AppViewState.noResults);
    });

    test('nothing read yet is loading; no approvals is empty', () async {
      final r = InboxRig();
      final c = start(r, rows: const []);
      expect(c.approvals.viewState, AppViewState.loading);
      await settle();
      expect(c.approvals.viewState, AppViewState.empty);
    });

    test('a failed read keeps the list; with none it is the error', () async {
      final c = start(InboxRig());
      await settle();
      rig.routes['req.list'] = (_) => throw const SocketCallError('server');
      await c.approvals.reload();
      expect(c.approvals.hasError, isTrue);
      expect(c.approvals.rows, isNotEmpty);
      expect(c.approvals.viewState, AppViewState.content);

      final r2 = InboxRig();
      r2.routes['req.list'] = (_) => throw const SocketCallError('server');
      r2.routes['records.query'] = (_) => queryReply([]);
      addTearDown(r2.dispose);
      r2.controller.onInit();
      await settle();
      expect(r2.controller.approvals.viewState, AppViewState.error);
    });

    test('offline with nothing read shows the offline state', () async {
      final r = InboxRig(isOnline: false);
      final c = start(r);
      await settle();
      expect(c.approvals.viewState, AppViewState.offline);
      r.connectivity.set(AppConnectivity.offline);
    });
  });

  group('answers', () {
    Future<InboxController> ready([List<Map<String, dynamic>>? rows]) async {
      final c = start(InboxRig(), rows: rows);
      await settle();
      rig.routes['req.respond'] = (args) => {
        'request': {
          ...raw(args['id'] as int),
          'status': args['action'] == 'accept' ? 'accepted' : 'rejected',
          'canRespond': false,
        },
      };
      return c;
    }

    /// The server speaks the new Return: it sent `canReturnToPrevious`.
    final modern = [
      raw(
        1,
        extra: {'canReturnToPrevious': true, 'previousApproverName': 'Lee'},
      ),
      raw(2, type: 'associate'),
    ];

    Map<String, dynamic> sent() => rig.argsOf('req.respond').last;

    test(
      'approve is one call: id and action only, then the list is read again',
      () async {
        final c = await ready();
        final reads = rig.asked.where((a) => a == 'req.list').length;
        final form = c.approvals.rows.firstWhere((r) => r.id == 1);
        expect(
          await c.approvals.respond(form, ApprovalAction.accept),
          AnswerResult.done,
        );
        expect(sent(), {'id': 1, 'action': 'accept'});
        expect(c.approvals.leaving, contains(1));
        await Future<void>.delayed(const Duration(milliseconds: 60));
        await settle();
        expect(rig.asked.where((a) => a == 'req.list').length, reads + 1);
        expect(c.approvals.leaving, isEmpty);
      },
    );

    test('approve may carry a comment', () async {
      final c = await ready();
      final form = c.approvals.rows.firstWhere((r) => r.id == 1);
      await c.approvals.respond(
        form,
        ApprovalAction.accept,
        comment: ' Looks fine ',
      );
      expect(sent(), {'id': 1, 'action': 'accept', 'comment': 'Looks fine'});
    });

    test('a form decline without a reason sends nothing', () async {
      final c = await ready();
      final form = c.approvals.rows.firstWhere((r) => r.id == 1);
      expect(
        await c.approvals.respond(form, ApprovalAction.reject, reason: ' '),
        AnswerResult.failed,
      );
      expect(rig.argsOf('req.respond'), isEmpty);
    });

    for (final (name, rows) in [
      ('older server', null),
      ('new server', modern),
    ]) {
      test('a decline sends reason and comment, never allowResubmit '
          '($name)', () async {
        final c = await ready(rows);
        final form = c.approvals.rows.firstWhere((r) => r.id == 1);
        await c.approvals.respond(
          form,
          ApprovalAction.reject,
          reason: 'No receipt',
          comment: 'Attach it',
        );
        expect(sent(), {
          'id': 1,
          'action': 'reject',
          'reason': 'No receipt',
          'comment': 'Attach it',
        });
      });
    }

    test(
      'a return needs a reason and goes to the initiator by default',
      () async {
        final c = await ready(modern);
        final form = c.approvals.rows.firstWhere((r) => r.id == 1);
        expect(
          await c.approvals.respond(form, ApprovalAction.returnIt),
          AnswerResult.failed,
        );
        expect(rig.argsOf('req.respond'), isEmpty);
        await c.approvals.respond(
          form,
          ApprovalAction.returnIt,
          reason: 'Missing',
        );
        expect(sent(), {
          'id': 1,
          'action': 'return',
          'reason': 'Missing',
          'to': 'initiator',
        });
      },
    );

    test('a return to the previous approver sends to: previous', () async {
      final c = await ready(modern);
      final form = c.approvals.rows.firstWhere((r) => r.id == 1);
      await c.approvals.respond(
        form,
        ApprovalAction.returnIt,
        reason: 'Check stage 1',
        comment: 'See note',
        to: ReturnTarget.previous,
      );
      expect(sent(), {
        'id': 1,
        'action': 'return',
        'reason': 'Check stage 1',
        'comment': 'See note',
        'to': 'previous',
      });
    });

    test('previous is not sent when the server did not offer it', () async {
      final c = await ready([
        raw(1, extra: {'canReturnToPrevious': false}),
      ]);
      final form = c.approvals.rows.firstWhere((r) => r.id == 1);
      await c.approvals.respond(
        form,
        ApprovalAction.returnIt,
        reason: 'Fix',
        to: ReturnTarget.previous,
      );
      expect(sent()['to'], 'initiator');
    });

    test('an older server (no canReturnToPrevious anywhere) gets a return as '
        'reject with allowResubmit', () async {
      final c = await ready();
      final form = c.approvals.rows.firstWhere((r) => r.id == 1);
      await c.approvals.respond(
        form,
        ApprovalAction.returnIt,
        reason: 'Missing',
        comment: 'Please',
      );
      expect(sent(), {
        'id': 1,
        'action': 'reject',
        'reason': 'Missing',
        'comment': 'Please',
        'allowResubmit': true,
      });
    });

    test('the answered request reads as returned, not declined', () async {
      final c = await ready(modern);
      rig.routes['req.respond'] = (args) => {
        'request': {
          ...raw(1),
          'status': 'rejected',
          'canRespond': false,
          'returned': true,
          'returnTo': 'initiator',
          'reason': 'Missing',
          'comment': 'Please',
          'resolvedByName': 'Ana',
        },
      };
      final form = c.approvals.rows.firstWhere((r) => r.id == 1);
      final done = await c.approvals.approvals.respond(
        1,
        'return',
        reason: 'Missing',
      );
      expect(done.isReturned, isTrue);
      expect(done.returnTo, 'initiator');
      expect(done.reason, 'Missing');
      expect(done.comment, 'Please');
      expect(form.status, 'pending');
      final shown = c.approvals.approvals.all.firstWhere((r) => r.id == 1);
      expect(shown.isReturned, isTrue);
      expect(shown.status, 'rejected');
    });

    test('fellBack is kept and told', () async {
      final c = await ready(modern);
      rig.routes['req.respond'] = (args) => {
        'request': {
          ...raw(1),
          'status': 'rejected',
          'canRespond': false,
          'returned': true,
          'returnTo': 'initiator',
          'fellBack': true,
        },
      };
      final form = c.approvals.rows.firstWhere((r) => r.id == 1);
      final result = await c.approvals.respond(
        form,
        ApprovalAction.returnIt,
        reason: 'Back',
        to: ReturnTarget.previous,
      );
      expect(result, AnswerResult.done);
      final shown = c.approvals.approvals.all.firstWhere((r) => r.id == 1);
      expect(shown.fellBack, isTrue);
    });

    test('a connection decline goes with no reason', () async {
      final c = await ready();
      final conn = c.approvals.rows.firstWhere((r) => r.id == 2);
      expect(
        await c.approvals.respond(conn, ApprovalAction.reject),
        AnswerResult.done,
      );
      expect(sent(), {'id': 2, 'action': 'reject'});
    });

    test('busy keeps the sheet open and can be sent again', () async {
      final c = await ready();
      var calls = 0;
      rig.routes['req.respond'] = (args) {
        calls++;
        if (calls == 1) throw const SocketCallError('busy');
        return {
          'request': {...raw(1), 'status': 'accepted', 'canRespond': false},
        };
      };
      final reads = rig.asked.where((a) => a == 'req.list').length;
      final form = c.approvals.rows.firstWhere((r) => r.id == 1);
      expect(
        await c.approvals.respond(form, ApprovalAction.accept),
        AnswerResult.failed,
      );
      await settle();
      expect(rig.asked.where((a) => a == 'req.list').length, reads);
      expect(c.approvals.busy, isEmpty);
      expect(
        await c.approvals.respond(form, ApprovalAction.accept),
        AnswerResult.done,
      );
      expect(rig.argsOf('req.respond'), hasLength(2));
    });

    test('invalid shows the server words and keeps the sheet open', () async {
      final c = await ready(modern);
      rig.routes['req.respond'] = (_) => throw const SocketCallError(
        'invalid',
        'There is no previous approver for this record: return it to the '
            'initiator.',
      );
      final form = c.approvals.rows.firstWhere((r) => r.id == 1);
      expect(
        await c.approvals.respond(
          form,
          ApprovalAction.returnIt,
          reason: 'x',
          to: ReturnTarget.previous,
        ),
        AnswerResult.failed,
      );
    });

    test('already_resolved is not replayed; the list is read again', () async {
      final c = await ready();
      rig.routes['req.respond'] = (_) => throw const SocketCallError(
        'already_resolved',
        'That request has already been answered.',
      );
      final reads = rig.asked.where((a) => a == 'req.list').length;
      final form = c.approvals.rows.firstWhere((r) => r.id == 1);
      expect(
        await c.approvals.respond(form, ApprovalAction.accept),
        AnswerResult.gone,
      );
      await settle();
      expect(rig.argsOf('req.respond'), hasLength(1));
      expect(rig.asked.where((a) => a == 'req.list').length, reads + 1);
      expect(c.approvals.leaving, isEmpty);
      expect(c.approvals.busy, isEmpty);
    });

    for (final code in ['forbidden', 'not_found']) {
      test('$code also ends the sheet', () async {
        final c = await ready();
        rig.routes['req.respond'] = (_) => throw SocketCallError(code, 'no');
        final form = c.approvals.rows.firstWhere((r) => r.id == 1);
        expect(
          await c.approvals.respond(form, ApprovalAction.accept),
          AnswerResult.gone,
        );
      });
    }

    test(
      'only the server decides: a request I cannot answer has no buttons',
      () async {
        final c = await ready();
        final waiting = c.approvals.rows.firstWhere((r) => r.id == 3);
        expect(ApprovalRules.actionsFor(waiting), isEmpty);
      },
    );
  });

  group('the request fields of the Return', () {
    test('canReturnToPrevious, names, reason, comment and the note', () {
      final a = Approval.tryParse({
        'id': 5,
        'type': 'submission',
        'status': 'rejected',
        'canReturnToPrevious': true,
        'previousApproverName': 'Lee',
        'previousApproverActive': false,
        'reason': 'Missing receipt',
        'comment': 'Please add it',
        'resolvedBy': 'ana',
        'resolvedByName': 'Ana',
        'returned': true,
        'returnTo': 'previous',
        'fellBack': true,
        'data': {
          'returned': {
            'by': 'bo',
            'byName': 'Bo',
            'reason': 'Check totals',
            'ts': 5,
            'fromStage': 2,
          },
        },
      })!;
      expect(a.knowsReturnTo, isTrue);
      expect(a.mayReturnToPrevious, isTrue);
      expect(a.previousApproverName, 'Lee');
      expect(a.previousApproverActive, isFalse);
      expect(a.reason, 'Missing receipt');
      expect(a.comment, 'Please add it');
      expect(a.resolvedByLabel, 'Ana');
      expect(a.isReturned, isTrue);
      expect(a.returnTo, 'previous');
      expect(a.fellBack, isTrue);
      expect(a.cameBack?.label, 'Bo');
      expect(a.cameBack?.reason, 'Check totals');
      expect(a.cameBack?.fromStage, 2);
    });

    test('a row without the keys is the old server; a rejected request is '
        'declined unless it says it was returned', () {
      final a = Approval.tryParse({'id': 6, 'status': 'rejected'})!;
      expect(a.knowsReturnTo, isFalse);
      expect(a.mayReturnToPrevious, isFalse);
      expect(a.previousApproverActive, isTrue);
      expect(a.isReturned, isFalse);
      expect(a.cameBack, isNull);
      expect(
        Approval.tryParse({'id': 7, 'status': 'returned'})!.isReturned,
        isTrue,
      );
    });
  });
}
