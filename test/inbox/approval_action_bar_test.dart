import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/features/inbox/models/approval_rules.dart';
import 'package:connectum/features/inbox/widgets/approval_action_bar.dart';
import 'package:connectum/features/inbox/widgets/inbox_card_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<List<ApprovalAction>> pump(
    WidgetTester tester,
    List<ApprovalAction> actions, {
    double width = 390,
    double scale = 1,
    bool isBusy = false,
    ApprovalAction? busyAction,
    bool hasStatus = true,
    List<ApprovalAction>? taps,
    Animation<double>? expansion = const AlwaysStoppedAnimation<double>(0),
  }) async {
    final tapped = taps ?? <ApprovalAction>[];
    tester.view.physicalSize = Size(width, 800);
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
          body: Align(
            alignment: Alignment.topCenter,
            child: ApprovalActionBar(
              actions: actions,
              isBusy: isBusy,
              busyAction: busyAction,
              status: hasStatus ? InboxCardStatus.pending : null,
              text: hasStatus ? 'Waiting for you' : '',
              onTap: tapped.add,
              expansion: expansion,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return tapped;
  }

  const all = [
    ApprovalAction.accept,
    ApprovalAction.returnIt,
    ApprovalAction.reject,
  ];

  testWidgets('three, two, one and none', (tester) async {
    await pump(tester, all);
    expect(find.byType(ApprovalButton), findsNWidgets(3));
    await pump(tester, [ApprovalAction.accept, ApprovalAction.reject]);
    expect(find.byType(ApprovalButton), findsNWidgets(2));
    expect(find.byTooltip('Return'), findsNothing);
    await pump(tester, [ApprovalAction.reject]);
    expect(find.byType(ApprovalButton), findsOneWidget);
    await pump(tester, const []);
    expect(find.byType(ApprovalButton), findsNothing);
    expect(find.byKey(const ValueKey('approval-action-bar')), findsNothing);
  });

  testWidgets('order, right alignment, size and gaps', (tester) async {
    await pump(tester, all);
    final a = tester.getRect(find.byKey(const ValueKey('approval-accept')));
    final r = tester.getRect(find.byKey(const ValueKey('approval-return')));
    final d = tester.getRect(find.byKey(const ValueKey('approval-reject')));
    expect(a.left, lessThan(r.left));
    expect(r.left, lessThan(d.left));
    expect(a.width, AppSpacing.approvalCircle);
    final circle = tester.getSize(
      find.descendant(
        of: find.byKey(const ValueKey('approval-accept')),
        matching: find.byType(InkWell),
      ),
    );
    expect(circle, const Size(44, 44));
    expect(r.left - a.right, AppSpacing.approvalFooterInset);
    final bar = tester.getRect(
      find.byKey(const ValueKey('approval-action-bar')),
    );
    expect(bar.right - d.right, AppSpacing.approvalFooterInset);
    final words = tester.getRect(find.text('Waiting for you'));
    expect(words.right, lessThan(a.left));
  });

  testWidgets('a lone button is still at the right with no status', (
    tester,
  ) async {
    await pump(tester, [ApprovalAction.reject], hasStatus: false);
    final bar = tester.getRect(
      find.byKey(const ValueKey('approval-action-bar')),
    );
    final d = tester.getRect(find.byKey(const ValueKey('approval-reject')));
    expect(bar.right - d.right, AppSpacing.approvalFooterInset);
  });

  testWidgets('tone, icon, tooltip and semantic label of each', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, all);
    final want = {
      'Approve': (AppTones.approve, Icons.check_rounded),
      'Return': (AppTones.sendBack, Icons.undo_rounded),
      'Decline': (AppTones.decline, Icons.close_rounded),
    };
    for (final e in want.entries) {
      expect(find.byTooltip(e.key), findsOneWidget);
      expect(find.bySemanticsLabel(e.key), findsOneWidget);
      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byTooltip(e.key),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.color, e.value.$1.solid);
      final icon = tester.widget<Icon>(
        find.descendant(of: find.byTooltip(e.key), matching: find.byType(Icon)),
      );
      expect(icon.icon, e.value.$2);
      expect(icon.size, AppSpacing.approvalIcon);
      expect(icon.color, AppColors.white);
    }
    handle.dispose();
  });

  testWidgets('a tap reports the action', (tester) async {
    final taps = <ApprovalAction>[];
    await pump(tester, all, taps: taps);
    await tester.tap(find.byTooltip('Return'));
    await tester.tap(find.byTooltip('Approve'));
    expect(taps, [ApprovalAction.returnIt, ApprovalAction.accept]);
  });

  testWidgets(
    'while busy the tapped one shows a ring and none can be pressed',
    (tester) async {
      final taps = <ApprovalAction>[];
      await pump(
        tester,
        all,
        isBusy: true,
        busyAction: ApprovalAction.reject,
        taps: taps,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('approval-reject')),
          matching: find.byType(Icon),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('approval-accept')),
          matching: find.byType(Icon),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Approve'), warnIfMissed: false);
      await tester.tap(find.byTooltip('Decline'), warnIfMissed: false);
      expect(taps, isEmpty);
    },
  );

  for (final (w, s) in [
    (320.0, 1.0),
    (320.0, 1.3),
    (360.0, 1.3),
    (280.0, 1.3),
  ]) {
    testWidgets('fits $w px at text scale $s', (tester) async {
      await pump(tester, all, width: w, scale: s);
      expect(tester.takeException(), isNull);
      final bar = tester.getRect(
        find.byKey(const ValueKey('approval-action-bar')),
      );
      for (final k in ['accept', 'return', 'reject']) {
        final r = tester.getRect(find.byKey(ValueKey('approval-$k')));
        expect(r.left, greaterThanOrEqualTo(bar.left));
        expect(r.right, lessThanOrEqualTo(bar.right));
      }
    });
  }

  testWidgets('a narrow row shrinks to 40', (tester) async {
    await pump(tester, all, width: 280);
    final a = tester.getRect(find.byKey(const ValueKey('approval-accept')));
    final r = tester.getRect(find.byKey(const ValueKey('approval-return')));
    expect(a.width, AppSpacing.approvalCircleSmall);
    expect(r.left - a.right, AppSpacing.approvalFooterInset);
  });

  group('the one footer inset', () {
    Rect circleOf(WidgetTester t, String wire) => t.getRect(
      find.descendant(
        of: find.byKey(ValueKey('approval-$wire')),
        matching: find.byType(InkWell),
      ),
    );

    for (final width in [360.0, 320.0]) {
      for (final isPill in [false, true]) {
        testWidgets('right inset == gaps == bottom inset at $width, '
            '${isPill ? 'pills' : 'circles'}', (tester) async {
          await pump(
            tester,
            all,
            width: width,
            expansion: AlwaysStoppedAnimation<double>(isPill ? 1 : 0),
          );
          final bar = tester.getRect(
            find.byKey(const ValueKey('approval-action-bar')),
          );
          final a = circleOf(tester, 'accept');
          final r = circleOf(tester, 'return');
          final d = circleOf(tester, 'reject');
          final right = bar.right - d.right;
          final gap1 = r.left - a.right;
          final gap2 = d.left - r.right;
          final bottom = bar.bottom - d.bottom;
          const inset = AppSpacing.approvalFooterInset;
          expect(right, closeTo(inset, 0.5));
          expect(gap1, closeTo(right, 0.5));
          expect(gap2, closeTo(right, 0.5));
          expect(bottom, closeTo(right, 0.5));
          expect(circleOf(tester, 'accept').left, greaterThanOrEqualTo(0));
          if (isPill) return;
          final chip = find.byKey(const ValueKey('approval-status-chip'));
          expect(
            tester.getRect(chip).left - bar.left,
            closeTo(inset, 0.5),
            reason: 'the chip sits one inset from the left edge',
          );
        });
      }
    }
  });

  group('the pending violet', () {
    double contrast(Color a, Color b) {
      final la = a.computeLuminance() + 0.05;
      final lb = b.computeLuminance() + 0.05;
      return la > lb ? la / lb : lb / la;
    }

    test('the card circle and the chip share one tone and the hourglass', () {
      expect(InboxCardStatus.pending.tone, same(AppTones.violet));
      expect(InboxCardStatus.pending.icon, Icons.hourglass_top_rounded);
    });

    test('text on the chip reads at least 4.5:1; the circle 3:1', () {
      const t = AppTones.violet;
      expect(contrast(t.strong, t.tint), greaterThanOrEqualTo(4.5));
      expect(contrast(t.strong, t.tintStrong), greaterThanOrEqualTo(4.5));
      expect(contrast(AppColors.white, t.solid), greaterThanOrEqualTo(3));
    });

    test('approve, return, decline and pending are four clear hues', () {
      final tones = [
        AppTones.approve,
        AppTones.sendBack,
        AppTones.decline,
        AppTones.violet,
      ];
      for (var i = 0; i < tones.length; i++) {
        for (var j = i + 1; j < tones.length; j++) {
          final a = HSLColor.fromColor(tones[i].solid).hue;
          final b = HSLColor.fromColor(tones[j].solid).hue;
          final d = (a - b).abs();
          expect(d > 180 ? 360 - d : d, greaterThan(30), reason: '$i vs $j');
        }
      }
    });
  });
}
