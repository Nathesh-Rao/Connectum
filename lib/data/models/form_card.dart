import 'dart:convert';

import 'form_definition.dart';
import 'form_entry.dart';
import 'form_submission.dart';
import 'ids.dart';
import 'message.dart';
import 'record_live.dart';
import 'ticket.dart';

/// A submission as one card or one detail page: where it came from (a form
/// message or a cached submission) does not matter to the widgets.
class FormCardData {
  const FormCardData({
    required this.id,
    required this.caption,
    required this.structure,
    required this.scope,
    required this.by,
    required this.ts,
    required this.entries,
    this.grids = const [],
    this.forwardedBy,
    this.hasResult = false,
    this.status,
    this.canResubmit = false,
    this.isReadOnly = false,
    this.isServerEditable = false,
    this.record,
  });

  final String id;
  final String caption;
  final String structure;

  /// The form's scope as the data gave it (`user`, `global`, ...); empty when
  /// unknown.
  final String scope;
  final String by;
  final int ts;
  final List<FormEntry> entries;
  final List<FormGrid> grids;
  final String? forwardedBy;
  final bool hasResult;
  final String? status;

  /// A declined submission the approver allowed to be fixed and sent again.
  final bool canResubmit;

  /// `form.readonly`: a record's history row, never a record itself.
  final bool isReadOnly;

  /// The server's `canEdit` of the stored submission said yes. Never set for
  /// a `records.mine` row.
  final bool isServerEditable;

  /// `form.record`: where the record stands, added per person who may read it.
  /// Null when the card had none: the record is unknown.
  final RecordSummary? record;

  bool get isPending => id.startsWith('temp-');

  /// Saved, but not a record yet: it waits for someone to approve it.
  bool get isAwaitingApproval => (status ?? '').toLowerCase() == 'pending';

  /// Sent back to its author (status `returned`, or an old decline that
  /// allowed a resend): the only unsettled card that is fixed and resent.
  bool get isReturned =>
      (status ?? '').toLowerCase() == 'returned' || canResubmit;
  bool get isForwarded => forwardedBy != null;

  /// "Submission #25", or a plain note while it is still waiting to be sent.
  String get label => isPending ? 'Waiting to send' : 'Submission #$id';

  /// The fields a card shows: the grid sections come last as one value each.
  List<FormEntry> get cardEntries => [
    ...entries,
    for (final g in grids)
      if (g.asEntry != null) g.asEntry!,
  ];

  /// Edit is offered only when the server said so ([isServerEditable]), on a
  /// card that is mine, not forwarded and without a result, and never while
  /// it waits for approval, is approved or was declined (a returned one is
  /// resubmitted instead). When the form (if known) stopped the
  /// author's Edit (`creatorCanEdit: false`) nobody is offered it on their own
  /// card, the form's owner included; the server decides again.
  bool canEdit(String me, {FormDefinition? form}) =>
      isServerEditable &&
      (form?.mayEditOwn ?? true) &&
      by.toLowerCase() == me.toLowerCase() &&
      !isForwarded &&
      !hasResult &&
      !isPending &&
      !isAwaitingApproval &&
      !isReturned &&
      (status ?? '').toLowerCase() != 'rejected' &&
      (status ?? '').toLowerCase() != 'approved';

  /// The web's Delete: not waiting for approval or approved (a declined one
  /// may always be deleted) and either mine, while the form (if known) has not
  /// switched off the author's Delete (`creatorCanDelete: false`), or any
  /// record of a form I own. A form with no owner offers nobody a Delete once
  /// the author's is off.
  bool canDelete(String me, {FormDefinition? form}) =>
      (by.toLowerCase() == me.toLowerCase()
          ? (form?.mayDeleteOwn(me) ?? true)
          : (form?.isOwner(me) ?? false)) &&
      !isForwarded &&
      !isPending &&
      !isAwaitingApproval &&
      (status ?? '').toLowerCase() != 'approved';

  /// The pencil of a declined card: fix it and send it again.
  bool canFix(String me) =>
      isReturned && by.toLowerCase() == me.toLowerCase() && !isForwarded;

  /// From a form message: the fields it carries, with a fallback to the stored
  /// submission and the form's captions when it carries none. Null when the
  /// message holds no readable form at all. Grid sections are not in form
  /// messages, so this has none.
  static FormCardData? fromMessage(
    Message m, {
    FormSubmission? submission,
    FormDefinition? definition,
    String? status,
    bool canResubmit = false,
    bool isServerEditable = false,
  }) {
    final json = m.formJson;
    if (json == null) return null;
    final Object? form;
    try {
      form = jsonDecode(json);
    } on FormatException {
      return null;
    }
    if (form is! Map) return null;
    final structure = idText(form['structure']);
    final id = idText(form['submissionId']);
    final caption = idText(form['caption']).isNotEmpty
        ? idText(form['caption'])
        : (definition?.caption.isNotEmpty ?? false)
        ? definition!.caption
        : structure.isNotEmpty
        ? structure
        : 'Form';
    final entries = <FormEntry>[];
    final fields = form['fields'];
    final hidden = definition?.recordHidden ?? const <String>{};
    if (fields is List) {
      for (final f in fields) {
        if (f is! Map) continue;
        final name = idText(f['name']);
        if (hidden.contains(name) || f['hidden'] == true) continue;
        final label = f['label'];
        final fieldCaption = idText(f['caption']).isNotEmpty
            ? idText(f['caption'])
            : definition?.captionOf(name) ?? FormEntry.humanize(name);
        final entry = FormEntry.parse(
          name,
          fieldCaption,
          label is String && label.trim().isNotEmpty ? label : f['value'],
          type: definition?.fieldOf(name)?.type ?? '',
        );
        if (entry != null) entries.add(entry);
      }
    }
    if (entries.isEmpty && submission != null) {
      entries.addAll(
        _fromValues(
          submission.valuesJson,
          definition,
          submission.labelsJson,
        ).$1,
      );
    }
    return FormCardData(
      id: id,
      caption: caption,
      structure: structure,
      scope: idText(form['scope']),
      by: idText(form['by']).isNotEmpty ? idText(form['by']) : m.sender,
      ts: m.ts,
      entries: entries,
      forwardedBy: idText(form['forwardedBy']).isEmpty
          ? null
          : idText(form['forwardedBy']),
      hasResult: form['result'] != null,
      status: status,
      canResubmit: canResubmit,
      isReadOnly: form['readonly'] == true,
      isServerEditable: isServerEditable,
      record: RecordSummary.tryParse(form['record']),
    );
  }

  /// A record that came from `records.mine`, drawn like a submission card.
  /// The status field and its hidden companions are not shown as values.
  static FormCardData fromTicket(Ticket t) {
    final hidden = {...?t.table?.headerFields, ...?t.form?.hiddenFields};
    final order = [
      ...?t.form?.fields.keys,
      for (final k in t.values.keys)
        if (!(t.form?.fields.containsKey(k) ?? false)) k,
    ];
    final entries = <FormEntry>[];
    for (final key in order) {
      if (hidden.contains(key) || !t.values.containsKey(key)) continue;
      final entry = FormEntry.parse(
        key,
        t.form?.labelOf(key) ?? FormEntry.humanize(key),
        t.labels[key] ?? t.values[key],
      );
      if (entry != null) entries.add(entry);
    }
    return FormCardData(
      id: '${t.id}',
      caption: t.caption,
      structure: t.tstruct,
      scope: t.scope,
      by: t.by,
      ts: t.editedTs > 0 ? t.editedTs : t.ts,
      entries: entries,
      status: t.recordStatus.isEmpty ? null : t.recordStatus,
      canResubmit: t.isReturned,
    );
  }

  /// From a stored submission, with its grid sections.
  static FormCardData fromSubmission(
    FormSubmission s, {
    FormDefinition? definition,
  }) {
    final (entries, grids) = _fromValues(
      s.valuesJson,
      definition,
      s.labelsJson,
    );
    final caption = (definition?.caption.isNotEmpty ?? false)
        ? definition!.caption
        : FormEntry.humanize(s.tstruct);
    return FormCardData(
      id: s.submissionId,
      caption: caption,
      structure: s.tstruct,
      scope: definition?.scope ?? '',
      by: s.byUser,
      ts: s.ts,
      entries: entries,
      grids: grids,
      status: (s.status ?? '').isEmpty ? null : s.status,
      canResubmit: s.canResubmit,
      isServerEditable: s.canEdit == true,
    );
  }

  static Map _decodedMap(String? json) {
    if (json == null || json.isEmpty) return const {};
    try {
      final decoded = jsonDecode(json);
      return decoded is Map ? decoded : const {};
    } on FormatException {
      return const {};
    }
  }

  /// Fields in the order the form defines them, then any value the definition
  /// does not know, in the order they came. A list of row objects is a grid.
  /// What a record never lists is left out; a choice reads by its label.
  static (List<FormEntry>, List<FormGrid>) _fromValues(
    String valuesJson,
    FormDefinition? definition,
    String? labelsJson,
  ) {
    final values = _decodedMap(valuesJson);
    final labels = _decodedMap(labelsJson);
    final hidden = definition?.recordHidden ?? const <String>{};
    final keys = <String>[
      if (definition != null)
        for (final f in definition.fields)
          if (!definition.isGridSection(f.section) &&
              values.containsKey(f.name))
            f.name,
    ];
    for (final k in values.keys) {
      final key = idText(k);
      if (!keys.contains(key)) keys.add(key);
    }
    final entries = <FormEntry>[];
    final grids = <FormGrid>[];
    for (final key in keys) {
      if (hidden.contains(key)) continue;
      final raw = values[key];
      if (_isGridValue(raw)) {
        final grid = _grid(key, raw as List, definition);
        if (grid != null) grids.add(grid);
        continue;
      }
      if (definition?.fieldOf(key)?.section case final section?
          when definition!.isGridSection(section)) {
        continue;
      }
      final entry = FormEntry.parse(
        key,
        definition?.captionOf(key) ?? FormEntry.humanize(key),
        labels[key] ?? raw,
        type: definition?.fieldOf(key)?.type ?? '',
      );
      if (entry != null) entries.add(entry);
    }
    return (entries, grids);
  }

  static bool _isGridValue(Object? v) =>
      v is List && v.isNotEmpty && v.every((e) => e is Map);

  static FormGrid? _grid(String name, List rows, FormDefinition? definition) {
    final defined = definition?.columnsOf(name) ?? const [];
    final hidden = definition?.recordHidden ?? const <String>{};
    final names = <String>[
      for (final c in defined) c.name,
      for (final row in rows)
        for (final k in (row as Map).keys)
          if (!defined.any((c) => c.name == idText(k))) idText(k),
    ];
    final columns = names.toSet().difference(hidden).toList();
    if (columns.isEmpty) return null;
    final types = {for (final c in defined) c.name: c.type};
    return FormGrid(
      name: name,
      caption: definition?.sectionOf(name)?.caption ?? FormEntry.humanize(name),
      columns: [
        for (final c in columns)
          definition?.captionOf(c) ?? FormEntry.humanize(c),
      ],
      rows: [
        for (final row in rows)
          [
            for (final c in columns)
              FormEntry.parse(
                    c,
                    c,
                    (row as Map)[c],
                    type: types[c] ?? '',
                  )?.text ??
                  '',
          ],
      ],
    );
  }
}
