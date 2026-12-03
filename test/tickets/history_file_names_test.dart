// Bug 9: a history line names a file by its name, never by its stored id. The
// reply (`files`) names only the files that came with an action; a replaced
// file's name is in it nowhere.
import 'dart:convert';
import 'dart:io';

import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/tickets/tickets_texts.dart';
import 'package:connectum/features/tickets/widgets/ticket_history_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final history = RecordHistory.parse(
    (jsonDecode(
              File('test/fixtures/history_file_change.json').readAsStringSync(),
            )
            as Map)
        .cast<String, dynamic>(),
  );

  // `submission.get` names the files the record holds now.
  const ticket = Ticket(
    id: 24,
    by: 'ana',
    ts: 1,
    tstruct: 'help_ticket',
    files: {
      'b00000000000000000000002': SavedFile(
        id: 'b00000000000000000000002',
        name: 'receipt-new.jpg',
      ),
    },
  );

  HistoryFeed feed([Map<String, String> known = const {}]) => HistoryFeed(
    history: history,
    nameOf: (u) => u,
    ticket: ticket,
    knownFiles: known,
  );

  RecordEvent event(int id) => history.events.firstWhere((e) => e.id == id);

  test('a changed file shows the old and the new name', () {
    final seen = feed({'a00000000000000000000001': 'receipt-old.jpg'});
    final changes = [for (final c in event(3).changes) seen.changeOf(c)];
    expect(changes.first, ('Attachment', 'receipt-old.jpg', 'receipt-new.jpg'));
    expect(changes.last, ('Title', 'Printer', 'Printer 2'));
  });

  test('a name the server never sent is said so, never the id', () {
    final changes = [for (final c in event(3).changes) feed().changeOf(c)];
    expect(changes.first, (
      'Attachment',
      TicketsTexts.fileUnnamed,
      'receipt-new.jpg',
    ));
    expect(
      feed().fileName('d00000000000000000000004'),
      TicketsTexts.fileUnnamed,
    );
  });

  test('a first file, several at once, and a list cut by the server', () {
    expect(feed().changeOf(event(5).changes.single), (
      'Attachment',
      TicketsTexts.noFile,
      'receipt-new.jpg, handover note.pdf',
    ));
    final cut = feed().changeOf(
      const RecordChange(
        field: 'attachment',
        from: 'b00000000000000000000002, c000000000000…',
        to: '',
      ),
    );
    expect(cut.$2, 'receipt-new.jpg, …');
    expect(cut.$3, TicketsTexts.noFile);
  });

  testWidgets('the timeline shows names and no id', (tester) async {
    tester.view.physicalSize = const Size(420, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TicketHistoryTimeline(feed: feed()),
          ),
        ),
      ),
    );
    expect(find.textContaining('handover note.pdf'), findsWidgets);
    expect(find.textContaining('receipt-new.jpg'), findsWidgets);
    expect(
      find.textContaining(RegExp('[a-d]0000000000000000000000')),
      findsNothing,
    );
  });
}
