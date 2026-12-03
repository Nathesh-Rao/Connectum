import 'dart:convert';

import 'form_card.dart';
import 'form_definition.dart';
import 'form_submission.dart';
import 'ids.dart';
import 'outbox_entry.dart';

/// A save an older version of the app queued and never settled: a pending,
/// failed or draft submission, or an unsent edit. It is never sent by itself;
/// the person reviews it or discards it.
class LegacyForm {
  const LegacyForm({
    required this.rowId,
    required this.refId,
    required this.kind,
    required this.name,
    required this.scope,
    required this.caption,
    required this.values,
    required this.createdTs,
    this.chat,
    this.errors,
    this.isDraft = false,
    this.cid,
    this.wasSent = false,
  });

  /// The server remembers a client id for one day.
  static const cidMemory = Duration(hours: 23);

  /// The `outbox` row.
  final int rowId;

  /// The local temp id of a new record, or the id of the record edited.
  final String refId;

  /// `form_submit`, `form_edit` or `form_resubmit`.
  final String kind;
  final String name;
  final String scope;
  final String caption;
  final Map<String, dynamic> values;
  final int createdTs;
  final String? chat;

  /// The server's old complaint (`details`).
  final Object? errors;
  final bool isDraft;

  /// Kept only while the server still remembers it: sending it again cannot
  /// save twice.
  final String? cid;

  /// It left the phone once and was never confirmed or refused.
  final bool wasSent;

  bool get isNew => kind == 'form_submit';
  bool get isResubmit => kind == 'form_resubmit';
  bool get mayBeSaved => wasSent && cid == null;

  /// The id of the card [card] draws.
  String get cardId => 'temp-legacy-$rowId';

  String get note => isDraft
      ? 'Draft, not sent. Review it to send it, or discard it.'
      : mayBeSaved
      ? 'Not confirmed: it may already be saved. Check before sending again.'
      : isNew
      ? 'Not sent. Review it to send it, or discard it.'
      : 'Your change to submission #$refId was not saved.';

  /// The read-only card of this item, wherever there is no message for it.
  FormCardData card(String me, {FormDefinition? definition}) {
    final data = FormCardData.fromSubmission(
      FormSubmission(
        submissionId: cardId,
        tstruct: name,
        byUser: me,
        ts: createdTs,
        valuesJson: jsonEncode(values),
        syncState: 'legacy',
      ),
      definition: definition,
    );
    if (caption.isEmpty || (definition?.caption.isNotEmpty ?? false)) {
      return data;
    }
    return FormCardData(
      id: data.id,
      caption: caption,
      structure: data.structure,
      scope: data.scope,
      by: data.by,
      ts: data.ts,
      entries: data.entries,
      grids: data.grids,
    );
  }

  /// [name], [scope] and [caption] of an unsent edit come from the cached
  /// record it changes.
  factory LegacyForm.fromEntry(
    OutboxEntry e, {
    String name = '',
    String scope = '',
    String caption = '',
    int? now,
  }) {
    final p = e.payload;
    final values = p['values'];
    final chat = idText(p['chat']);
    final first = e.firstAttemptTs;
    final isRemembered =
        first == null ||
        (now ?? DateTime.now().millisecondsSinceEpoch) - first <
            cidMemory.inMilliseconds;
    final wasDraft = p['waiting'] is List;
    // A refusal is known to have saved nothing; only an unanswered send is
    // in doubt.
    final isRefused = p['errors'] != null;
    return LegacyForm(
      rowId: e.id,
      refId: e.refId,
      kind: e.kind,
      name: idText(p['name']).isNotEmpty ? idText(p['name']) : name,
      scope: idText(p['scope']).isNotEmpty ? idText(p['scope']) : scope,
      caption: idText(p['caption']).isNotEmpty ? idText(p['caption']) : caption,
      values: values is Map ? values.cast<String, dynamic>() : const {},
      createdTs: e.createdTs,
      chat: chat.isEmpty ? null : chat,
      errors: p['errors'],
      isDraft: wasDraft,
      cid: isRemembered ? e.cid : null,
      wasSent: first != null && !isRefused,
    );
  }

  LegacyForm withForm(String name, String scope, String caption) => LegacyForm(
    rowId: rowId,
    refId: refId,
    kind: kind,
    name: name,
    scope: scope,
    caption: caption,
    values: values,
    createdTs: createdTs,
    chat: chat,
    errors: errors,
    isDraft: isDraft,
    cid: cid,
    wasSent: wasSent,
  );
}
