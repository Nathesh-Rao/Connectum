import 'dart:convert';

import 'ids.dart';

class FormSubmission {
  const FormSubmission({
    required this.submissionId,
    required this.tstruct,
    required this.byUser,
    required this.ts,
    required this.valuesJson,
    required this.syncState,
    this.status,
    this.editedTs,
    this.rejectionJson,
    this.labelsJson,
    this.canEdit,
  });

  final String submissionId;
  final String tstruct;
  final String byUser;
  final int ts;
  final String valuesJson;
  final String syncState;
  final String? status;
  final int? editedTs;
  final String? rejectionJson;

  /// What the person saw for sourced choices, by field.
  final String? labelsJson;

  /// The server's `canEdit` (`submissions.list` with details); null when it
  /// has not said.
  final bool? canEdit;

  bool get isPending => syncState != 'synced';

  /// Returned to its author to be fixed and sent again: status `returned`, or
  /// an old `rejected` whose `rejection` says `allowResubmit` / `returned`
  /// (read as returned). A plain decline is final.
  bool get canResubmit {
    final s = (status ?? '').toLowerCase();
    if (s == 'returned') return true;
    if (s != 'rejected') return false;
    final json = rejectionJson;
    if (json == null || json.isEmpty) return false;
    try {
      final r = jsonDecode(json);
      return r is Map && (r['allowResubmit'] == true || r['returned'] == true);
    } on FormatException {
      return false;
    }
  }

  factory FormSubmission.fromRow(Map<String, Object?> r) => FormSubmission(
    submissionId: idText(r['submission_id']),
    tstruct: idText(r['tstruct']),
    byUser: idText(r['by_user']),
    ts: intOf(r['ts']),
    valuesJson: idText(r['values_json']),
    syncState: idText(r['sync_state']),
    status: r['status'] as String?,
    editedTs: r['edited_ts'] == null ? null : intOf(r['edited_ts']),
    rejectionJson: r['rejection_json'] as String?,
    labelsJson: r['labels_json'] as String?,
    canEdit: r['can_edit'] == null ? null : r['can_edit'] == 1,
  );
}
