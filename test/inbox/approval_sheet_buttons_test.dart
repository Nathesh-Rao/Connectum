import 'dart:async';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/approval.dart';
import 'package:connectum/features/inbox/models/approval_rules.dart';
import 'package:connectum/features/inbox/widgets/approval_action_bar.dart';
import 'package:connectum/features/inbox/widgets/approval_answer_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _request = Approval(
  id: 1,
  type: 'submission',
  canRespond: true,
  direction: Approval.incoming,
);

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  Completer<AnswerResult>? pending;

  Future<void> open(
    WidgetTester tester,
    ApprovalAction action, {
    double width = 390,
    double scale = 1,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
              onPressed: () => ApprovalAnswerSheet.showFor(
                context,
                _request,
                action,
                (reason, comment, to) {
                  pending = Completer<AnswerResult>();
                  return pending!.future;
                },
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder confirmFill(String label) => find.descendant(
    of: find.widgetWithText(AppButton, label),
    matching: find.byType(DecoratedBox),
  );

  Color fillOf(WidgetTester tester, String label) {
    final box = tester.widget<DecoratedBox>(confirmFill(label).first);
    return (box.decoration as BoxDecoration).color!;
  }

  const labels = {
    ApprovalAction.accept: ('Approve', AppTones.approve),
    ApprovalAction.returnIt: ('Return', AppTones.sendBack),
    ApprovalAction.reject: ('Decline', AppTones.decline),
  };

  Future<void> typeReason(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), 'a reason');
    await tester.pump();
  }

  group('the confirm button takes the tone of the answer', () {
    for (final entry in labels.entries) {
      final (label, tone) = entry.value;
      testWidgets('$label uses the same tone as its round button', (
        tester,
      ) async {
        expect(ApprovalButton.toneOf(entry.key), same(tone));
        expect(
          tone.solidOnWhite.toARGB32() == tone.solid.toARGB32(),
          label != 'Return',
        );
        await open(tester, entry.key);
        await typeReason(tester);
        expect(fillOf(tester, label), tone.solidOnWhite);
        final text = tester.widget<Text>(
          find.descendant(
            of: find.widgetWithText(AppButton, label),
            matching: find.text(label),
          ),
        );
        expect(text.style!.color, AppColors.white);
        expect(
          _contrast(AppColors.white, tone.solidOnWhite),
          greaterThanOrEqualTo(4.5),
        );
      });
    }

    testWidgets('disabled is a faded version of the same tone', (tester) async {
      await open(tester, ApprovalAction.reject);
      final faded = fillOf(tester, 'Decline');
      expect(faded, isNot(AppTones.decline.solidOnWhite));
      expect(
        faded,
        Color.alphaBlend(
          AppTones.decline.solid.withValues(
            alpha: AppDistances.tonedDisabledOpacity,
          ),
          AppColors.white,
        ),
      );
      expect(
        tester
            .widget<AppButton>(find.widgetWithText(AppButton, 'Decline'))
            .onPressed,
        isNull,
      );
    });

    testWidgets('busy keeps the tone with a white progress ring', (
      tester,
    ) async {
      await open(tester, ApprovalAction.reject);
      await typeReason(tester);
      await tester.tap(find.widgetWithText(AppButton, 'Decline'));
      await tester.pump();
      final button = find.byWidgetPredicate(
        (w) => w is AppButton && w.isLoading,
      );
      expect(button, findsOneWidget);
      final fill = tester.widget<DecoratedBox>(
        find.descendant(of: button, matching: find.byType(DecoratedBox)).first,
      );
      expect(
        (fill.decoration as BoxDecoration).color,
        AppTones.decline.solidOnWhite,
      );
      final spinner = tester.widget<AppSpinner>(
        find.descendant(of: button, matching: find.byType(AppSpinner)),
      );
      expect(spinner.color, AppColors.white);
      pending!.complete(AnswerResult.done);
      await tester.pumpAndSettle();
    });
  });

  group('Cancel', () {
    testWidgets('is neutral, outlined, and as tall and wide as the confirm', (
      tester,
    ) async {
      await open(tester, ApprovalAction.accept);
      final cancel = find.widgetWithText(AppButton, 'Cancel');
      final confirm = find.widgetWithText(AppButton, 'Approve');
      expect(tester.getSize(cancel).height, tester.getSize(confirm).height);
      expect(tester.getSize(cancel).width, tester.getSize(confirm).width);
      expect(tester.getSize(cancel).height, AppSpacing.controlHeight);
      final box = tester.widget<DecoratedBox>(
        find.descendant(of: cancel, matching: find.byType(DecoratedBox)).first,
      );
      final decoration = box.decoration as BoxDecoration;
      expect(decoration.borderRadius, AppRadius.controlAll);
      expect((decoration.border as Border).top.color, AppColors.inputBorder);
      final text = tester.widget<Text>(
        find.descendant(of: cancel, matching: find.text('Cancel')),
      );
      expect(text.style!.color, AppColors.ink);
      for (final tone in [
        AppTones.approve,
        AppTones.sendBack,
        AppTones.decline,
      ]) {
        expect(decoration.color, isNot(tone.solidOnWhite));
      }
    });

    testWidgets('has a tooltip and a button label', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, ApprovalAction.accept);
      expect(find.byTooltip('Cancel'), findsOneWidget);
      expect(find.bySemanticsLabel('Cancel'), findsWidgets);
      handle.dispose();
    });

    testWidgets('shows a pressed state', (tester) async {
      await open(tester, ApprovalAction.accept);
      final cancel = find.widgetWithText(AppButton, 'Cancel');
      final gesture = await tester.startGesture(tester.getCenter(cancel));
      await tester.pump();
      final box = tester.widget<DecoratedBox>(
        find.descendant(of: cancel, matching: find.byType(DecoratedBox)).first,
      );
      expect((box.decoration as BoxDecoration).color, AppColors.fill);
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('is off while the answer is on its way', (tester) async {
      await open(tester, ApprovalAction.reject);
      await typeReason(tester);
      await tester.tap(find.widgetWithText(AppButton, 'Decline'));
      await tester.pump();
      expect(
        tester
            .widget<AppButton>(find.widgetWithText(AppButton, 'Cancel'))
            .onPressed,
        isNull,
      );
      pending!.complete(AnswerResult.done);
      await tester.pumpAndSettle();
    });

    testWidgets('fits 320 dp at text scale 1.3', (tester) async {
      await open(tester, ApprovalAction.returnIt, width: 320, scale: 1.3);
      expect(tester.takeException(), isNull);
      expect(find.text('Cancel'), findsOneWidget);
    });
  });
}
