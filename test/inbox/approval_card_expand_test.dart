import 'dart:ui' show Tristate;

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/data/models/approval.dart';
import 'package:connectum/features/inbox/models/approval_entries.dart';
import 'package:connectum/features/inbox/models/approval_rules.dart';
import 'package:connectum/features/inbox/widgets/approval_action_bar.dart';
import 'package:connectum/features/inbox/widgets/approval_card.dart';
import 'package:connectum/features/inbox/widgets/inbox_card_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'inbox_screen_support.dart';

Approval ap(
  int id, {
  bool canRespond = true,
  String status = Approval.pending,
  int lineCount = 1,
}) => Approval(
  id: id,
  type: 'submission',
  status: status,
  canRespond: canRespond,
  direction: Approval.incoming,
  from: 'rhea',
  fromName: 'Rhea Rao',
  createdTs: DateTime(2026, 11, 20, 9, 30).millisecondsSinceEpoch,
  caption: 'Expense claim',
  message: 'Rhea wants in',
  lines: [for (var i = 1; i <= lineCount; i++) ApprovalLine('Item $i', 'v$i')],
  stage: 1,
  stages: 2,
  approvers: const ['ana'],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InboxRig rig;
  setUp(() => rig = InboxRig());
  tearDown(() => rig.dispose());

  Future<void> pump(
    WidgetTester tester,
    Approval a, {
    double width = 390,
    double scale = 1,
    bool isReduced = false,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, c) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: isReduced,
          ),
          child: c!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ApprovalCard(
              controller: rig.controller.approvals,
              request: a,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder slot(String wire) => find.byKey(ValueKey('approval-$wire'));
  double width(WidgetTester t, String wire) => t.getSize(slot(wire)).width;
  double chipOpacity(WidgetTester t) => t
      .widget<FadeTransition>(
        find
            .ancestor(
              of: find.byKey(const ValueKey('approval-status-chip')),
              matching: find.byType(FadeTransition),
            )
            .first,
      )
      .opacity
      .value;
  Future<void> tapCard(WidgetTester t) =>
      t.tapAt(t.getTopLeft(find.text('Expense claim')) + const Offset(4, 4));
  bool open() => rig.controller.approvals.isExpanded('a1');

  testWidgets(
    'a card with hidden rows: tap opens rows and pills, again closes',
    (tester) async {
      await pump(tester, ap(1, lineCount: 8));
      expect(find.text('v8'), findsNothing);
      expect(width(tester, 'accept'), AppSpacing.approvalCircle);
      expect(chipOpacity(tester), 1);
      await tapCard(tester);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(open(), isTrue);
      expect(find.text('v8'), findsOneWidget);
      expect(find.text('Show less'), findsOneWidget);
      expect(width(tester, 'accept'), greaterThan(AppSpacing.approvalCircle));
      expect(width(tester, 'accept'), width(tester, 'return'));
      expect(width(tester, 'return'), width(tester, 'reject'));
      expect(chipOpacity(tester), 0);
      await tapCard(tester);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(open(), isFalse);
      expect(find.text('v8'), findsNothing);
      expect(find.textContaining('Show more'), findsOneWidget);
      expect(width(tester, 'accept'), AppSpacing.approvalCircle);
      expect(chipOpacity(tester), 1);
    },
  );

  testWidgets('a card without hidden rows only morphs the buttons', (
    tester,
  ) async {
    await pump(tester, ap(1));
    expect(find.textContaining('Show'), findsNothing);
    await tapCard(tester);
    await tester.pumpAndSettle();
    expect(open(), isTrue);
    expect(width(tester, 'accept'), greaterThan(AppSpacing.approvalCircle));
    expect(find.text('Approve'), findsWidgets);
    expect(chipOpacity(tester), 0);
    await tapCard(tester);
    await tester.pumpAndSettle();
    expect(width(tester, 'accept'), AppSpacing.approvalCircle);
    expect(chipOpacity(tester), 1);
  });

  testWidgets('"Show more" is the same switch', (tester) async {
    await pump(tester, ap(1, lineCount: 8));
    await tester.tap(find.textContaining('Show more'));
    await tester.pumpAndSettle();
    expect(open(), isTrue);
    expect(width(tester, 'accept'), greaterThan(AppSpacing.approvalCircle));
    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();
    expect(open(), isFalse);
    expect(find.textContaining('Show more'), findsOneWidget);
  });

  testWidgets('a button tap never toggles the card', (tester) async {
    await pump(tester, ap(1, lineCount: 8));
    await tester.tap(find.byTooltip('Approve'));
    await tester.pumpAndSettle();
    expect(open(), isFalse);
    expect(find.byType(BottomSheet), findsOneWidget);
    Navigator.of(tester.element(find.byType(BottomSheet))).pop();
    await tester.pumpAndSettle();
    await tapCard(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Decline'));
    await tester.pumpAndSettle();
    expect(open(), isTrue);
  });

  testWidgets('no buttons: a tap opens only the rows; nothing to open: no-op', (
    tester,
  ) async {
    await pump(tester, ap(1, canRespond: false, lineCount: 8));
    await tapCard(tester);
    await tester.pumpAndSettle();
    expect(find.text('v8'), findsOneWidget);
    await tapCard(tester);
    await tester.pumpAndSettle();
    expect(find.text('v8'), findsNothing);
    await pump(tester, ap(1, canRespond: false));
    await tapCard(tester);
    await tester.pumpAndSettle();
    expect(open(), isFalse);
  });

  testWidgets('the state survives a rebuild with the same id', (tester) async {
    await pump(tester, ap(1));
    await tapCard(tester);
    await tester.pumpAndSettle();
    await pump(tester, ap(1));
    expect(width(tester, 'accept'), greaterThan(AppSpacing.approvalCircle));
    expect(chipOpacity(tester), 0);
  });

  testWidgets('the tab or a filter change closes every card', (tester) async {
    await pump(tester, ap(1));
    await tapCard(tester);
    await tester.pumpAndSettle();
    rig.controller.approvals.pickPrimary(ApprovalPrimary.all);
    expect(open(), isFalse);
  });

  testWidgets('reduced motion jumps to the end state', (tester) async {
    await pump(tester, ap(1, lineCount: 8), isReduced: true);
    await tapCard(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('v8'), findsOneWidget);
    expect(width(tester, 'accept'), greaterThan(AppSpacing.approvalCircle));
    expect(chipOpacity(tester), 0);
  });

  testWidgets('t=0, mid and end: 44, between, equal pills', (tester) async {
    await pump(tester, ap(1));
    await tapCard(tester);
    await tester.pump();
    expect(width(tester, 'accept'), AppSpacing.approvalCircle);
    await tester.pump(const Duration(milliseconds: 200));
    final mid = width(tester, 'accept');
    expect(mid, greaterThan(AppSpacing.approvalCircle));
    await tester.pumpAndSettle();
    final end = width(tester, 'accept');
    expect(end, greaterThan(mid));
    expect(width(tester, 'return'), end);
    expect(width(tester, 'reject'), end);
    final bar = tester.getRect(
      find.byKey(const ValueKey('approval-action-bar')),
    );
    final first = tester.getRect(slot('accept'));
    final last = tester.getRect(slot('reject'));
    expect(
      first.left - bar.left,
      closeTo(AppSpacing.approvalFooterInset, 0.01),
    );
    expect(
      bar.right - last.right,
      closeTo(AppSpacing.approvalFooterInset, 0.01),
    );
    expect(tester.getSize(slot('accept')).height, AppSpacing.approvalHit);
  });

  testWidgets(
    'a tap mid-way reverses from the current width, keeping its speed',
    (tester) async {
      await pump(tester, ap(1, lineCount: 6));
      await tapCard(tester);
      await tester.pump();
      final seen = <double>[];
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        seen.add(width(tester, 'accept'));
      }
      final before = seen.last;
      expect(before, greaterThan(AppSpacing.approvalCircle));
      await tapCard(tester);
      await tester.pump();
      final after = width(tester, 'accept');
      expect((after - before).abs(), lessThan(8), reason: 'continues, no jump');
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final now = width(tester, 'accept');
        expect(
          now,
          lessThan(before + 10),
          reason: 'carries its speed, no jump',
        );
        expect(now, greaterThanOrEqualTo(AppSpacing.approvalCircle - 0.01));
      }
      await tester.pumpAndSettle();
      expect(width(tester, 'accept'), AppSpacing.approvalCircle);
      expect(open(), isFalse);
    },
  );

  testWidgets('opening never overshoots the pill width', (tester) async {
    await pump(tester, ap(1, lineCount: 6));
    await tapCard(tester);
    await tester.pumpAndSettle();
    final end = width(tester, 'accept');
    await tapCard(tester);
    await tester.pumpAndSettle();
    await tapCard(tester);
    await tester.pump();
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(width(tester, 'accept'), lessThanOrEqualTo(end + 0.01));
    }
  });

  for (final (w, s) in [(320.0, 1.3), (280.0, 1.3), (320.0, 1.0)]) {
    testWidgets('expanded fits $w px at text scale $s', (tester) async {
      await pump(tester, ap(1, lineCount: 6), width: w, scale: s);
      await tapCard(tester);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final bar = tester.getRect(
        find.byKey(const ValueKey('approval-action-bar')),
      );
      for (final k in ['accept', 'return', 'reject']) {
        final r = tester.getRect(slot(k));
        expect(r.left, greaterThanOrEqualTo(bar.left));
        expect(r.right, lessThanOrEqualTo(bar.right));
      }
    });
  }

  testWidgets('semantics: expanded state and button labels', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, ap(1));
    SemanticsNode node() => tester.getSemantics(find.byType(InboxCardFrame));
    expect(
      node().getSemanticsData().flagsCollection.isExpanded,
      Tristate.isFalse,
    );
    await tapCard(tester);
    await tester.pumpAndSettle();
    expect(
      node().getSemanticsData().flagsCollection.isExpanded,
      Tristate.isTrue,
    );
    for (final l in ['Approve', 'Return', 'Decline']) {
      expect(find.bySemanticsLabel(l), findsOneWidget);
    }
    handle.dispose();
  });

  testWidgets('the record screen form: pills by default, no morph', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: ApprovalActionBar(
              actions: const [
                ApprovalAction.accept,
                ApprovalAction.returnIt,
                ApprovalAction.reject,
              ],
              onTap: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(width(tester, 'accept'), greaterThan(AppSpacing.approvalCircle));
    expect(width(tester, 'accept'), width(tester, 'reject'));
    expect(find.text('Approve'), findsOneWidget);
    expect(find.text('Decline'), findsOneWidget);
  });
}
