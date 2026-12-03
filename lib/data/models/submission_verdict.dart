import 'ids.dart';

/// A `submission_rejected` event. It is sent for a decline and for a return:
/// `data.status` says `rejected` or `returned`, `data.allowResubmit` is true
/// only for a return. An older server sends neither: a plain rejection.
class SubmissionVerdict {
  const SubmissionVerdict({
    required this.id,
    required this.isReturned,
    this.tstruct = '',
  });

  /// The record (`submissionId`, else `id`).
  final int id;

  /// A return: the author may fix it and send it again. A decline is final.
  final bool isReturned;
  final String tstruct;

  /// The record's status after the answer.
  String get status => isReturned ? 'returned' : 'rejected';

  /// Null when the event names no record.
  static SubmissionVerdict? tryParse(Object? data) {
    if (data is! Map) return null;
    final id = idNumber(data['submissionId']) ?? idNumber(data['id']);
    if (id == null) return null;
    final status = idText(data['status']).trim().toLowerCase();
    return SubmissionVerdict(
      id: id,
      tstruct: idText(data['tstruct']),
      isReturned: status == 'returned' || data['allowResubmit'] == true,
    );
  }
}
