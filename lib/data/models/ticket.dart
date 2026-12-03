import 'form_definition.dart';
import 'ids.dart';
import 'record_state.dart';

List<String> _strings(Object? raw) => [
  if (raw is List)
    for (final s in raw)
      if (idText(s).isNotEmpty) idText(s),
];

String _plain(Object? v) {
  if (v is List) return v.map(_plain).where((x) => x.isNotEmpty).join(', ');
  if (v is Map || v is bool) return '';
  return idText(v).trim();
}

/// One status of a form's table.
class TicketStatus {
  const TicketStatus(this.name, {this.isFinal = false});

  final String name;
  final bool isFinal;
}

/// `structures[form].status`: only the field and the statuses. The first
/// status is where a record starts; any status can move to any other.
class TicketTable {
  const TicketTable({required this.field, this.statuses = const []});

  final String field;
  final List<TicketStatus> statuses;

  /// The status a new record starts at.
  String get firstStatus => statuses.isEmpty ? '' : statuses.first.name;

  bool isFinal(String status) {
    for (final s in statuses) {
      if (s.name == status) return s.isFinal;
    }
    return false;
  }

  /// Fields shown in the header, not as record values: the status and the four
  /// hidden fields the server keeps beside it.
  Set<String> get headerFields => {
    field,
    '${field}_completion',
    '${field}_comments',
    '${field}_files',
    '${field}_hours',
  };

  static TicketTable? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final field = idText(raw['field']);
    if (field.isEmpty) return null;
    final statuses = _strings(raw['statuses']);
    final finals = _strings(raw['final']).toSet();
    return TicketTable(
      field: field,
      statuses: [
        for (final s in statuses) TicketStatus(s, isFinal: finals.contains(s)),
      ],
    );
  }
}

/// `structures[form]`.
class TicketForm {
  const TicketForm({
    required this.key,
    required this.caption,
    this.fields = const {},
    this.hasThread = false,
    this.table,
    this.creatorCanEdit = true,
    this.hiddenFields = const {},
  });

  final String key;
  final String caption;

  /// Field name -> label.
  final Map<String, String> fields;
  final bool hasThread;
  final TicketTable? table;

  /// False when the form turned off the author's Edit.
  final bool creatorCanEdit;

  /// `hiddenFields`: names the form hides. A record still holds them;
  /// drawing it skips them.
  final Set<String> hiddenFields;

  String labelOf(String name) => fields[name] ?? name;

  static TicketForm? tryParse(String key, Object? raw) {
    if (raw is! Map) return null;
    final fields = raw['fields'];
    final caption = idText(raw['caption']);
    return TicketForm(
      key: key,
      caption: caption.isEmpty ? key : caption,
      fields: {
        if (fields is Map)
          for (final e in fields.entries) idText(e.key): idText(e.value),
      },
      hasThread: raw['recordThread'] == true,
      table: TicketTable.tryParse(raw['status']),
      creatorCanEdit: raw['creatorCanEdit'] != false,
      // The Send fields a form hides still show on a record, as on the web.
      hiddenFields: FormDefinition.nameSet(
        raw['hiddenFields'],
      ).difference(FormDefinition.keptNames('')),
    );
  }

  static Map<String, TicketForm> parseAll(Object? raw) {
    final forms = <String, TicketForm>{};
    if (raw is Map) {
      for (final e in raw.entries) {
        final form = TicketForm.tryParse(idText(e.key), e.value);
        if (form != null) forms[form.key] = form;
      }
    }
    return forms;
  }
}

/// One file a record holds, as `submission.get` names it (`files`).
class SavedFile {
  const SavedFile({
    required this.id,
    required this.name,
    this.mime = '',
    this.size = 0,
  });

  final String id;
  final String name;
  final String mime;
  final int size;

  /// `files` of `submission.get`: `{ field: [{id, name, mime, size}] }` (and
  /// `"section.row.field"` for a repeating section), by file id. Anything
  /// else is none.
  static Map<String, SavedFile> parseAll(Object? raw) {
    final out = <String, SavedFile>{};
    if (raw is! Map) return out;
    for (final list in raw.values) {
      if (list is! List) continue;
      for (final f in list) {
        if (f is! Map) continue;
        final id = idText(f['id']);
        final name = idText(f['name']);
        if (id.isEmpty || name.isEmpty) continue;
        out[id] = SavedFile(
          id: id,
          name: name,
          mime: idText(f['mime']),
          size: intOf(f['size']),
        );
      }
    }
    return out;
  }
}

/// One record with a status: the submission and, when the reply carried it,
/// its form. `holder`, `assignor` and `completion` come with the submission
/// in `records.mine`; `record.actions` is the full, current state.
class Ticket {
  const Ticket({
    required this.id,
    required this.by,
    required this.ts,
    required this.tstruct,
    this.values = const {},
    this.labels = const {},
    this.branch = '',
    this.host,
    this.scope = '',
    this.recordStatus = '',
    this.holder = '',
    this.assignor = '',
    this.completion = 0,
    this.participants = const [],
    this.editedTs = 0,
    this.form,
    this.canEdit,
    this.isResendable = false,
    this.files = const {},
  });

  final int id;
  final String by;
  final int ts;
  final String tstruct;
  final Map<String, dynamic> values;

  /// What the person saw for sourced choices, by field (when the reply
  /// carried it).
  final Map<String, dynamic> labels;
  final String branch;
  final String? host;
  final String scope;

  /// The record's own `status` (`pending` while it waits for approval).
  final String recordStatus;

  /// Who it is with now; empty until the server says.
  final String holder;
  final String assignor;

  /// 0 to 100.
  final int completion;
  final List<String> participants;
  final int editedTs;
  final TicketForm? form;

  /// `submission.get`'s own `canEdit` (false for the author of a record of a
  /// form that stopped it); null when the reply did not say.
  final bool? canEdit;

  /// `rejection.allowResubmit` (or `returned`) of the record: an old decline
  /// that allowed a resend, read as a return.
  final bool isResendable;

  /// The files of the record by id, named by `submission.get` (the person's
  /// own uploads list only theirs).
  final Map<String, SavedFile> files;

  TicketTable? get table => form?.table;

  /// The form has a status field.
  bool get hasStatus => table != null;

  String get caption => form?.caption ?? tstruct;

  /// Saved, but not a record yet: it waits for someone to approve it.
  bool get isAwaitingApproval => recordStatus.toLowerCase() == 'pending';

  /// Sent back to be fixed and sent again: status `returned`, or an old
  /// `rejected` that carries `rejection.allowResubmit` (read as returned, no
  /// rewrite). The only unsettled status that may be edited and resent.
  bool get isReturned {
    final s = recordStatus.toLowerCase();
    return s == 'returned' || (s == 'rejected' && isResendable);
  }

  /// Declined for good: `rejected` and not a return. Never edited or resent.
  bool get isDeclined =>
      recordStatus.toLowerCase() == 'rejected' && !isReturned;

  String get ref => '$caption #$id';

  /// The first filled value of the form, or `<caption> #<id>` when empty.
  String get title {
    final t = table;
    final order = form?.fields.keys ?? values.keys;
    for (final key in order) {
      if (t != null && t.headerFields.contains(key)) continue;
      if (form?.hiddenFields.contains(key) ?? false) continue;
      final text = _plain(values[key]);
      if (text.isNotEmpty && text.length <= 80) return text;
    }
    return ref;
  }

  /// The status; the first of the table when the record has none.
  String get status {
    final t = table;
    if (t == null) return '';
    final text = idText(values[t.field]).trim();
    return text.isEmpty ? t.firstStatus : text;
  }

  bool get isFinal => table?.isFinal(status) ?? false;

  /// Who it is with (a username); the person who raised it when no one is
  /// named.
  String get withWhom => holder.isNotEmpty ? holder : by;

  bool isRaisedBy(String user) => by.toLowerCase() == user.toLowerCase();
  bool isWith(String user) => withWhom.toLowerCase() == user.toLowerCase();

  /// The ticket after `record.status` / `record.send` answered with a patch.
  Ticket applying(RecordPatch r) {
    final t = table;
    return Ticket(
      id: id,
      by: by,
      ts: ts,
      tstruct: tstruct,
      values: {
        ...values,
        if (t != null && r.status.isNotEmpty) t.field: r.status,
      },
      labels: labels,
      branch: branch,
      host: host,
      scope: scope,
      recordStatus: '',
      holder: r.holder.isEmpty ? holder : r.holder,
      assignor: r.assignor ?? assignor,
      completion: r.completion ?? completion,
      participants: participants,
      editedTs: editedTs,
      form: form,
      canEdit: canEdit,
      isResendable: isResendable,
      files: files,
    );
  }

  Ticket copyWith({
    Map<String, dynamic>? values,
    String? recordStatus,
    String? holder,
    String? assignor,
    int? completion,
    TicketForm? form,
    bool? isResendable,
  }) => Ticket(
    id: id,
    by: by,
    ts: ts,
    tstruct: tstruct,
    values: values ?? this.values,
    labels: labels,
    branch: branch,
    host: host,
    scope: scope,
    recordStatus: recordStatus ?? this.recordStatus,
    holder: holder ?? this.holder,
    assignor: assignor ?? this.assignor,
    completion: completion ?? this.completion,
    participants: participants,
    editedTs: editedTs,
    form: form ?? this.form,
    canEdit: canEdit,
    isResendable: isResendable ?? this.isResendable,
    files: files,
  );

  static Ticket? tryParse(Object? raw, Map<String, TicketForm> forms) {
    if (raw is! Map) return null;
    final id = idNumber(raw['id']);
    if (id == null) return null;
    final tstruct = idText(raw['tstruct']);
    final values = raw['values'];
    return Ticket(
      id: id,
      by: idText(raw['by']),
      ts: intOf(raw['ts']),
      tstruct: tstruct,
      values: values is Map
          ? {for (final e in values.entries) idText(e.key): e.value}
          : const {},
      labels: switch (raw['labels']) {
        final Map m => {for (final e in m.entries) idText(e.key): e.value},
        _ => const {},
      },
      branch: idText(raw['branch']),
      host: raw['host'] == null ? null : idText(raw['host']),
      scope: idText(raw['scope']),
      recordStatus: idText(raw['status']),
      holder: idText(raw['holder']),
      assignor: idText(raw['assignor']),
      completion: intOf(raw['completion']).clamp(0, 100),
      participants: _strings(raw['participants']),
      editedTs: intOf(raw['editedTs']),
      form: forms[tstruct],
      canEdit: switch (raw['canEdit']) {
        final bool b => b,
        _ => null,
      },
      isResendable: switch (raw['rejection']) {
        final Map r => r['allowResubmit'] == true || r['returned'] == true,
        _ => false,
      },
      files: SavedFile.parseAll(raw['files']),
    );
  }
}

/// A `records.mine` reply.
class TicketPage {
  const TicketPage({
    required this.tickets,
    required this.forms,
    required this.total,
    required this.hasMore,
    this.received = 0,
    this.next,
  });

  final List<Ticket> tickets;

  /// How many rows the reply held, readable or not: paging continues from
  /// `offset + received` (`next` is null for `with` and `involved`).
  final int received;

  /// The position the server says to continue from. Real for `raised` and
  /// `team`; always null for `with` and `involved`.
  final int? next;

  /// Where the next page of list [as] starts, given the offset of this one:
  /// `offset + received` for `with` and `involved` (the web does the same),
  /// the server's `next` for `raised` (it scans more rows than it returns).
  int nextOffset(String as, int offset) =>
      (as == 'raised' || as == 'team') && next != null
      ? next!
      : offset + received;
  final Map<String, TicketForm> forms;

  /// Real for `with` and `involved`; for `raised` the server only counts the
  /// rows of this page, so the screen never shows it there.
  final int total;
  final bool hasMore;

  static TicketPage parse(Map<String, dynamic> data) {
    final forms = TicketForm.parseAll(data['structures']);
    final rows = data['submissions'];
    final tickets = [
      if (rows is List)
        for (final r in rows) ?Ticket.tryParse(r, forms),
    ];
    return TicketPage(
      tickets: tickets,
      forms: forms,
      total: data['total'] == null ? tickets.length : intOf(data['total']),
      hasMore: data['hasMore'] == true,
      received: rows is List ? rows.length : 0,
      next: data['next'] == null ? null : intOf(data['next']),
    );
  }
}

/// The live event `ticket_assigned {id, tstruct, action, by}`.
class TicketAssigned {
  const TicketAssigned({
    required this.id,
    this.tstruct = '',
    this.action = '',
    this.by = '',
  });

  final int id;
  final String tstruct;
  final String action;
  final String by;

  bool get isRaised => action == 'Raised';

  static TicketAssigned? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = idNumber(raw['id']);
    if (id == null) return null;
    return TicketAssigned(
      id: id,
      tstruct: idText(raw['tstruct']),
      action: idText(raw['action']),
      by: idText(raw['by']),
    );
  }
}
