// Bug 8: a completed record or task shows the green check in a circle,
// wherever its status is drawn, and never a warning.
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/inbox/models/inbox_record_tone.dart';
import 'package:connectum/features/inbox/widgets/inbox_card_frame.dart';
import 'package:connectum/features/tasks/widgets/task_tile.dart';
import 'package:connectum/features/tickets/widgets/history_parts.dart';
import 'package:connectum/features/tickets/widgets/record_status_block.dart';
import 'package:connectum/features/tickets/widgets/ticket_status_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('which statuses count as done', () {
    const table = [
      // status, completion, isFinal, done
      ('Completed', null, false, true),
      ('completed', 40, false, true),
      ('Done', null, false, true),
      ('In progress', 100, false, true),
      ('Closed', null, true, true),
      ('In progress', 99, false, false),
      ('Open', null, false, false),
      ('Incomplete', null, false, false),
      ('Dropped', 100, true, false),
      ('Rejected', 100, true, false),
      ('Cancelled', null, true, false),
      ('Returned', 100, false, false),
    ];
    for (final (status, completion, isFinal, done) in table) {
      expect(
        RecordCompletionRule.isDone(
          status: status,
          completion: completion,
          isFinal: isFinal,
        ),
        done,
        reason: '$status $completion $isFinal',
      );
    }
  });

  test('the inbox card and the record strip: check circle in green', () {
    for (final state in [
      recordStateOf(statusText: 'Completed'),
      recordStateOf(statusText: 'In progress', completion: 100),
      recordStateOf(isFinal: true),
    ]) {
      final status = InboxCardStatus.of(state);
      expect(status.icon, Icons.check_circle_rounded);
      expect(status.tone, AppTones.green);
    }
    expect(
      recordStateOf(statusText: 'Completed', isWaiting: true),
      InboxState.waiting,
    );
    expect(
      recordStateOf(completion: 100, isReturned: true),
      InboxState.returned,
    );
  });

  Widget host(Widget child) => MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );

  void expectDone(WidgetTester tester) {
    expect(find.byIcon(AppDoneMark.icon), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
    expect(
      tester.widget<Icon>(find.byIcon(AppDoneMark.icon)).color,
      anyOf(AppTones.green.strong, AppColors.yesText),
    );
  }

  testWidgets('task card', (tester) async {
    await tester.pumpWidget(
      host(
        TaskTile(
          task: const Task(id: 1, title: 'Fix', status: Task.done),
          user: 'me',
          isAssignedTab: false,
          onTap: () {},
        ),
      ),
    );
    expect(find.byIcon(AppDoneMark.icon), findsNWidgets(2));
  });

  testWidgets('ticket status pill, card status block and history', (
    tester,
  ) async {
    const ticket = Ticket(
      id: 1,
      by: 'ana',
      ts: 0,
      tstruct: 'f',
      completion: 100,
    );
    await tester.pumpWidget(
      host(const TicketStatusPill(ticket: ticket, status: 'In progress')),
    );
    expectDone(tester);
    await tester.pumpWidget(
      host(
        const RecordStatusBlock(
          live: RecordLive(status: 'Completed', isKnown: true),
        ),
      ),
    );
    expectDone(tester);
    await tester.pumpWidget(host(const HistoryCompletion(percent: 100)));
    expectDone(tester);
    await tester.pumpWidget(
      host(
        const HistoryStatus(
          label: 'Completed',
          tone: AppTones.violet,
          isDone: true,
        ),
      ),
    );
    expectDone(tester);
    await tester.pumpWidget(host(const HistoryCompletion(percent: 99)));
    expect(find.byIcon(AppDoneMark.icon), findsNothing);
  });
}
