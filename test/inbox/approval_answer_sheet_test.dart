import 'package:connectum/core/widgets/app_button.dart';
import 'package:connectum/data/models/approval.dart';
import 'package:connectum/features/inbox/models/approval_rules.dart';
import 'package:connectum/features/inbox/widgets/approval_answer_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Approval req({
  String type = 'submission',
  bool? canReturnToPrevious,
  String previousApproverName = '',
  bool previousApproverActive = true,
}) => Approval(
  id: 1,
  type: type,
  canRespond: true,
  direction: Approval.incoming,
  canReturnToPrevious: canReturnToPrevious,
  previousApproverName: previousApproverName,
  previousApproverActive: previousApproverActive,
);

void main() {
  late List<(String, String, ReturnTarget)> sent;

  Future<void> open(
    WidgetTester tester,
    Approval r,
    ApprovalAction a, {
    double width = 390,
    double scale = 1,
    AnswerResult result = AnswerResult.done,
  }) async {
    sent = [];
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, c) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: c!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => ApprovalAnswerSheet.showFor(context, r, a, (
                reason,
                comment,
                to,
              ) async {
                sent.add((reason, comment, to));
                return result;
              }),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  AppButton button(WidgetTester tester, String label) =>
      tester.widget<AppButton>(find.widgetWithText(AppButton, label));

  group('Approve', () {
    testWidgets('asks, takes an optional comment, sends Approve / Cancel', (
      tester,
    ) async {
      await open(tester, req(), ApprovalAction.accept);
      expect(find.text('Approve this record?'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(button(tester, 'Approve').onPressed, isNotNull);
      await tester.enterText(find.byType(TextField), ' ok ');
      await tester.tap(find.widgetWithText(AppButton, 'Approve'));
      await tester.pumpAndSettle();
      expect(sent.single.$1, '');
      expect(sent.single.$2, 'ok');
      expect(find.text('Approve this record?'), findsNothing);
    });

    testWidgets('a request that is not a form asks about the request', (
      tester,
    ) async {
      await open(tester, req(type: 'associate'), ApprovalAction.accept);
      expect(find.text('Approve this request?'), findsOneWidget);
    });

    testWidgets('Cancel sends nothing', (tester) async {
      await open(tester, req(), ApprovalAction.accept);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(sent, isEmpty);
      expect(find.text('Approve this record?'), findsNothing);
    });
  });

  group('Decline', () {
    testWidgets('says it is final and needs a reason', (tester) async {
      await open(tester, req(), ApprovalAction.reject);
      expect(find.textContaining('A decline is final'), findsOneWidget);
      expect(find.textContaining('cannot fix it'), findsOneWidget);
      expect(button(tester, 'Decline').onPressed, isNull);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(button(tester, 'Decline').onPressed, isNull);
      await tester.enterText(find.byType(TextField), '  Wrong amount ');
      await tester.pump();
      expect(button(tester, 'Decline').onPressed, isNotNull);
      await tester.tap(find.widgetWithText(AppButton, 'Decline'));
      await tester.pumpAndSettle();
      expect(sent.single.$1, 'Wrong amount');
    });

    testWidgets('a sign-up decline needs no reason and says no "final" for '
        'authors', (tester) async {
      await open(tester, req(type: 'onboarding'), ApprovalAction.reject);
      expect(find.text('Decline this request?'), findsOneWidget);
      expect(find.textContaining('author'), findsNothing);
      expect(button(tester, 'Decline').onPressed, isNotNull);
    });

    testWidgets('stops at 500 characters and counts them', (tester) async {
      await open(tester, req(), ApprovalAction.reject);
      await tester.enterText(find.byType(TextField), 'x' * 600);
      await tester.pump();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text.length, 500);
      expect(find.text('500/500'), findsOneWidget);
    });

    testWidgets('a retryable failure keeps the sheet open', (tester) async {
      await open(
        tester,
        req(),
        ApprovalAction.reject,
        result: AnswerResult.failed,
      );
      await tester.enterText(find.byType(TextField), 'No');
      await tester.pump();
      await tester.tap(find.widgetWithText(AppButton, 'Decline'));
      await tester.pumpAndSettle();
      expect(find.text('Decline this record?'), findsOneWidget);
      expect(button(tester, 'Decline').onPressed, isNotNull);
    });

    testWidgets('a gone request closes it', (tester) async {
      await open(
        tester,
        req(),
        ApprovalAction.reject,
        result: AnswerResult.gone,
      );
      await tester.enterText(find.byType(TextField), 'No');
      await tester.pump();
      await tester.tap(find.widgetWithText(AppButton, 'Decline'));
      await tester.pumpAndSettle();
      expect(find.text('Decline this record?'), findsNothing);
    });
  });

  group('Return', () {
    testWidgets('needs a reason; no choice without canReturnToPrevious', (
      tester,
    ) async {
      await open(tester, req(), ApprovalAction.returnIt);
      expect(find.text('To the initiator'), findsNothing);
      expect(find.textContaining('previous approver'), findsNothing);
      expect(button(tester, 'Return').onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'Fix it');
      await tester.pump();
      await tester.tap(find.widgetWithText(AppButton, 'Return'));
      await tester.pumpAndSettle();
      expect(sent.single, ('Fix it', '', ReturnTarget.initiator));
    });

    testWidgets('canReturnToPrevious false offers no choice', (tester) async {
      await open(
        tester,
        req(canReturnToPrevious: false, previousApproverName: 'Lee'),
        ApprovalAction.returnIt,
      );
      expect(find.text('To the initiator'), findsNothing);
    });

    testWidgets('the choice names the previous approver; initiator is the '
        'default', (tester) async {
      await open(
        tester,
        req(canReturnToPrevious: true, previousApproverName: 'Lee'),
        ApprovalAction.returnIt,
      );
      expect(find.text('To the initiator'), findsOneWidget);
      expect(find.text('To the previous approver (Lee)'), findsOneWidget);
      expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Recheck');
      await tester.pump();
      await tester.tap(find.text('To the previous approver (Lee)'));
      await tester.pump();
      await tester.tap(find.widgetWithText(AppButton, 'Return'));
      await tester.pumpAndSettle();
      expect(sent.single, ('Recheck', '', ReturnTarget.previous));
    });

    testWidgets('an inactive previous approver is said to fall back', (
      tester,
    ) async {
      await open(
        tester,
        req(
          canReturnToPrevious: true,
          previousApproverName: 'Lee',
          previousApproverActive: false,
        ),
        ApprovalAction.returnIt,
      );
      expect(find.byKey(const ValueKey('approval-fallback')), findsNothing);
      await tester.tap(find.text('To the previous approver (Lee)'));
      await tester.pump();
      expect(find.byKey(const ValueKey('approval-fallback')), findsOneWidget);
      expect(find.textContaining('initiator instead'), findsOneWidget);
    });

    testWidgets('fits 320 px at text scale 1.5', (tester) async {
      await open(
        tester,
        req(canReturnToPrevious: true, previousApproverName: 'Lee Anderson'),
        ApprovalAction.returnIt,
        width: 320,
        scale: 1.5,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
