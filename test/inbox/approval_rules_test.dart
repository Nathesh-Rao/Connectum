import 'package:connectum/data/models/approval.dart';
import 'package:connectum/data/socket/socket.dart';
import 'package:connectum/features/inbox/approval_answer_controller.dart';
import 'package:connectum/features/inbox/models/approval_rules.dart';
import 'package:flutter_test/flutter_test.dart';

Approval request({
  String type = 'submission',
  String status = Approval.pending,
  bool canRespond = true,
  String direction = Approval.incoming,
  bool? canReturnToPrevious,
  String previousApproverName = '',
  bool previousApproverActive = true,
}) => Approval(
  id: 1,
  type: type,
  status: status,
  canRespond: canRespond,
  direction: direction,
  canReturnToPrevious: canReturnToPrevious,
  previousApproverName: previousApproverName,
  previousApproverActive: previousApproverActive,
);

void main() {
  test('a form offers Approve, Return, Decline in that order, no Dismiss', () {
    expect(ApprovalRules.actionsFor(request()), [
      ApprovalAction.accept,
      ApprovalAction.returnIt,
      ApprovalAction.reject,
    ]);
    expect(ApprovalAction.values.map((a) => a.wire), [
      'accept',
      'return',
      'reject',
    ]);
  });

  test('only a form can be returned; the others get two', () {
    final actions = ApprovalRules.actionsFor(request(type: 'group_invite'));
    expect(actions, [ApprovalAction.accept, ApprovalAction.reject]);
  });

  test('nothing without canRespond or once settled', () {
    expect(ApprovalRules.actionsFor(request(canRespond: false)), isEmpty);
    expect(
      ApprovalRules.actionsFor(request(status: Approval.accepted)),
      isEmpty,
    );
  });

  test('a form decline and a return need a reason; approve never does', () {
    final form = request();
    expect(ApprovalRules.needsReason(form, ApprovalAction.reject), isTrue);
    expect(ApprovalRules.needsReason(form, ApprovalAction.returnIt), isTrue);
    expect(ApprovalRules.needsReason(form, ApprovalAction.accept), isFalse);
    for (final t in ['onboarding', 'associate', 'group_invite']) {
      final r = request(type: t);
      expect(ApprovalRules.needsReason(r, ApprovalAction.reject), isFalse);
      expect(ApprovalRules.canSend(r, ApprovalAction.reject, ''), isTrue);
    }
    expect(ApprovalRules.canSend(form, ApprovalAction.reject, '  '), isFalse);
    expect(ApprovalRules.canSend(form, ApprovalAction.returnIt, ''), isFalse);
    expect(ApprovalRules.canSend(form, ApprovalAction.accept, ''), isTrue);
  });

  test('"to the previous approver" only when the server said so', () {
    expect(
      ApprovalRules.offersPrevious(request(), ApprovalAction.returnIt),
      isFalse,
    );
    expect(
      ApprovalRules.offersPrevious(
        request(canReturnToPrevious: false),
        ApprovalAction.returnIt,
      ),
      isFalse,
    );
    final yes = request(canReturnToPrevious: true);
    expect(ApprovalRules.offersPrevious(yes, ApprovalAction.returnIt), isTrue);
    expect(ApprovalRules.offersPrevious(yes, ApprovalAction.reject), isFalse);
  });

  test('an inactive previous approver is told it falls back', () {
    expect(
      ApprovalRules.previousWillFallBack(
        request(canReturnToPrevious: true, previousApproverActive: false),
      ),
      isTrue,
    );
    expect(
      ApprovalRules.previousWillFallBack(request(canReturnToPrevious: true)),
      isFalse,
    );
  });

  group('the answer', () {
    test('approve carries only a trimmed comment', () {
      final a = ApprovalRules.answerFor(
        request(),
        ApprovalAction.accept,
        reason: 'ignored',
        comment: '  fine  ',
      )!;
      expect(a.reason, isNull);
      expect(a.comment, 'fine');
      expect(a.to, isNull);
    });

    test('a decline carries the reason and never a target', () {
      final a = ApprovalRules.answerFor(
        request(),
        ApprovalAction.reject,
        reason: ' Wrong ',
        to: ReturnTarget.previous,
      )!;
      expect(a.reason, 'Wrong');
      expect(a.to, isNull);
    });

    test('a return goes to the initiator unless previous is on offer', () {
      final plain = ApprovalRules.answerFor(
        request(),
        ApprovalAction.returnIt,
        reason: 'Fix it',
        to: ReturnTarget.previous,
      )!;
      expect(plain.to, ReturnTarget.initiator);
      final offered = ApprovalRules.answerFor(
        request(canReturnToPrevious: true),
        ApprovalAction.returnIt,
        reason: 'Fix it',
        to: ReturnTarget.previous,
      )!;
      expect(offered.to, ReturnTarget.previous);
    });

    test('nothing is built without a needed reason', () {
      expect(
        ApprovalRules.answerFor(request(), ApprovalAction.reject, reason: ' '),
        isNull,
      );
      expect(
        ApprovalRules.answerFor(request(), ApprovalAction.returnIt),
        isNull,
      );
    });

    test('reason and comment are cut at 500', () {
      final a = ApprovalRules.answerFor(
        request(),
        ApprovalAction.accept,
        comment: 'x' * 700,
      )!;
      expect(a.comment, hasLength(ApprovalRules.maxText));
      final b = ApprovalRules.answerFor(
        request(),
        ApprovalAction.reject,
        reason: 'y' * 700,
      )!;
      expect(b.reason, hasLength(ApprovalRules.maxText));
    });
  });

  group('how a refusal ends the sheet', () {
    CallProblem problem(String code, [String message = '']) =>
        CallProblem.of(SocketCallError(code, message));

    test('a gone request closes it, anything retryable keeps it', () {
      for (final c in ['forbidden', 'already_resolved', 'not_found']) {
        expect(
          ApprovalRules.resultOf(problem(c)),
          AnswerResult.gone,
          reason: c,
        );
      }
      for (final c in ['busy', 'invalid', 'rate_limited', 'oops']) {
        expect(
          ApprovalRules.resultOf(problem(c)),
          AnswerResult.failed,
          reason: c,
        );
      }
    });

    test('busy has words even when the server sent none; invalid keeps '
        "the server's", () {
      const busy = SocketCallError('busy');
      expect(
        ApprovalRules.problemText(busy, CallProblem.of(busy)),
        contains('Try again'),
      );
      const invalid = SocketCallError('invalid', 'to must be initiator');
      expect(
        ApprovalRules.problemText(invalid, CallProblem.of(invalid)),
        'to must be initiator',
      );
    });
  });

  group('the answer sheet controller', () {
    test('a form decline will not send an empty reason', () async {
      var sent = 0;
      String? reason;
      final form = ApprovalAnswerController(
        request: request(),
        action: ApprovalAction.reject,
        onSend: (r, c, to) async {
          sent++;
          reason = r;
          return AnswerResult.done;
        },
      );
      expect(form.canSend, isFalse);
      expect(await form.send(), AnswerResult.failed);
      form.text.text = '  Wrong amount ';
      form.onChanged(form.text.text);
      expect(form.canSend, isTrue);
      expect(await form.send(), AnswerResult.done);
      expect(sent, 1);
      expect(reason, 'Wrong amount');
      form.dispose();
    });

    test('approve sends the comment, not a reason, and may be empty', () async {
      String? reason;
      String? comment;
      final form = ApprovalAnswerController(
        request: request(),
        action: ApprovalAction.accept,
        onSend: (r, c, to) async {
          reason = r;
          comment = c;
          return AnswerResult.done;
        },
      );
      expect(form.canSend, isTrue);
      form.text.text = ' ok ';
      await form.send();
      expect(reason, '');
      expect(comment, 'ok');
      form.dispose();
    });

    test(
      'a return starts at the initiator and sends the picked target',
      () async {
        final seen = <ReturnTarget>[];
        final form = ApprovalAnswerController(
          request: request(
            canReturnToPrevious: true,
            previousApproverName: 'Lee',
          ),
          action: ApprovalAction.returnIt,
          onSend: (r, c, to) async {
            seen.add(to);
            return AnswerResult.done;
          },
        );
        expect(form.hasChoice, isTrue);
        expect(form.to.value, ReturnTarget.initiator);
        form.text.text = 'Fix';
        form.onChanged('Fix');
        await form.send();
        form.pick(ReturnTarget.previous);
        await form.send();
        expect(seen, [ReturnTarget.initiator, ReturnTarget.previous]);
        form.dispose();
      },
    );

    test('a return with no choice always goes to the initiator', () async {
      ReturnTarget? seen;
      final form = ApprovalAnswerController(
        request: request(canReturnToPrevious: false),
        action: ApprovalAction.returnIt,
        onSend: (r, c, to) async {
          seen = to;
          return AnswerResult.done;
        },
      );
      expect(form.hasChoice, isFalse);
      form.pick(ReturnTarget.previous);
      form.text.text = 'Fix';
      form.onChanged('Fix');
      await form.send();
      expect(seen, ReturnTarget.initiator);
      form.dispose();
    });
  });
}
