import 'dart:convert';

import 'package:connectum/data/models/form_card.dart';
import 'package:connectum/data/models/form_definition.dart';
import 'package:connectum/data/models/form_submission.dart';
import 'package:connectum/data/models/message.dart';
import 'package:connectum/data/models/struct_records.dart';
import 'package:connectum/data/models/ticket.dart';
import 'package:connectum/data/repositories/submission_repository.dart';
import 'package:connectum/data/smart_view/models/sv_source.dart';
import 'package:connectum/features/inbox/models/inbox_card_rows.dart';
import 'package:connectum/features/inbox/models/inbox_row.dart';
import 'package:connectum/features/tickets/models/ticket_rows.dart';
import 'package:flutter_test/flutter_test.dart';

const _fields = [
  {'name': 'title', 'caption': 'Title', 'type': 'text'},
  {'name': 'who', 'caption': 'Who', 'type': 'selection'},
  {'name': 'secret', 'caption': 'Secret', 'type': 'text', 'hidden': true},
  {'name': 'named', 'caption': 'Named', 'type': 'text'},
  {'name': 'done', 'caption': 'Done', 'type': 'text', 'statusLocked': true},
  {'name': 'send_to', 'caption': 'Sent to', 'type': 'text', 'hidden': true},
  {'name': 'no', 'caption': 'No', 'type': 'autogenerate'},
  {'name': 'fixed', 'caption': 'Fixed', 'type': 'text', 'readOnly': true},
  {'name': 'cell', 'caption': 'Cell', 'type': 'text', 'section': 'g'},
  {
    'name': 'under',
    'caption': 'Under',
    'type': 'text',
    'section': 'g',
    'hidden': true,
  },
];

final _def = FormDefinition.fromMap('f', 'user', {
  'caption': 'F',
  'hiddenFields': ['named'],
  'sections': [
    {'name': 'g', 'caption': 'Rows', 'grid': true},
  ],
  'fields': _fields,
});

final _values = {
  'title': 'Hello',
  'who': 'u1',
  'secret': 'S',
  'named': 'N',
  'done': '100',
  'send_to': 'ravi',
  'no': 'INV-1',
  'fixed': 'Standard',
  'g': [
    {'cell': 'c', 'under': 'u'},
  ],
};

const _shown = ['title', 'who', 'send_to', 'no', 'fixed'];

void main() {
  test('a stored submission lists no hidden or locked field, keeps the Send '
      'fields, and reads a choice by its label', () {
    final card = FormCardData.fromSubmission(
      FormSubmission(
        submissionId: '1',
        tstruct: 'f',
        byUser: 'me',
        ts: 0,
        valuesJson: jsonEncode(_values),
        labelsJson: jsonEncode({'who': 'Asha Rao'}),
        syncState: 'synced',
      ),
      definition: _def,
    );
    expect(card.entries.map((e) => e.name), _shown);
    expect(card.entries[1].text, 'Asha Rao');
    expect(card.grids.single.columns, ['Cell']);
  });

  test('a form message and a pending card list the same', () {
    final pending = SubmissionRepository.pendingFormJson(
      'temp-1',
      'f',
      'F',
      _values,
      _def,
      'me',
    );
    final card = FormCardData.fromMessage(
      Message(
        msgId: 'm',
        convId: 'c',
        sender: 'me',
        isMine: true,
        kind: 'form',
        text: '',
        ts: 0,
        status: MessageStatus.sent,
        formJson: pending,
      ),
      definition: _def,
    )!;
    expect(card.entries.map((e) => e.name), _shown);
  });

  Map<String, Object> structures() => {
    'f': {
      'caption': 'F',
      'fields': {
        'title': 'Title',
        'who': 'Who',
        'secret': 'Secret',
        'send_to': 'Sent to',
      },
      'hiddenFields': ['secret', 'send_to'],
    },
  };

  test('record rows: hiddenFields but the Send fields; labels', () {
    final ticket = Ticket.tryParse({
      'id': 1,
      'tstruct': 'f',
      'by': 'me',
      'values': {
        'title': 'Hello',
        'who': 'u1',
        'secret': 'S',
        'send_to': 'ravi',
      },
      'labels': {'who': 'Asha Rao'},
    }, TicketForm.parseAll(structures()))!;
    expect(
      [for (final r in ticketValueRows(ticket)) r.label],
      ['Title', 'Who', 'Sent to'],
    );
    expect(FormCardData.fromTicket(ticket).entries.map((e) => e.text), [
      'Hello',
      'Asha Rao',
      'ravi',
    ]);
    expect(FormCardData.fromTicket(ticket).isServerEditable, isFalse);
  });

  test('the Inbox card does the same', () {
    final row = InboxRow.tryParse({
      'id': 1,
      'tstruct': 'f',
      'by': 'me',
      'values': {
        'title': 'Hello',
        'who': 'u1',
        'secret': 'S',
        'send_to': 'ravi',
      },
      'labels': {'who': 'Asha Rao'},
    }, InboxForm.parseAll(structures()))!;
    expect(
      [for (final r in inboxCardRows(row)) r.value],
      ['Hello', 'Asha Rao', 'ravi'],
    );
  });

  test('a Smart View source leaves hidden fields out', () {
    final source = SvSource.tryParse({
      'name': 'f',
      'hiddenFields': ['named'],
      'fields': _fields,
    })!;
    expect(source.fieldOf('secret'), isNull);
    expect(source.fieldOf('named'), isNull);
    expect(source.fieldOf('title'), isNotNull);
  });

  test('the records screen shows hidden fields to the creator only', () {
    for (final isCreator in [true, false]) {
      final view = StructRecordsSchema.of(
        _def,
        isCreator: isCreator,
        isAdmin: false,
      );
      expect(view.source.fieldOf('secret') != null, isCreator);
    }
  });

  test('captions kept from a list remember hiddenFields', () {
    final def = FormDefinition.parse(
      'f',
      'user',
      FormDefinition.captionsJson(structures()['f']! as Map),
    );
    expect(def.recordHidden, {'secret'});
  });
}
