import 'ids.dart';
import 'package:connectum/core/utils/long_text.dart';

/// One row of the summary a submission request carries.
class ApprovalLine {
  const ApprovalLine(this.caption, this.value);

  final String caption;
  final String value;
}

/// `data.returned` of a request that came back to an earlier approver:
/// who returned it and why.
class ApprovalCameBack {
  const ApprovalCameBack({
    required this.by,
    required this.byName,
    required this.reason,
    this.ts = 0,
    this.fromStage,
  });

  final String by;
  final String byName;
  final String reason;
  final int ts;
  final int? fromStage;

  String get label => byName.isNotEmpty ? byName : by;

  static ApprovalCameBack? tryParse(Object? raw) {
    if (raw is! Map) return null;
    String text(Object? v) => v is String ? v : idText(v);
    final out = ApprovalCameBack(
      by: text(raw['by']),
      byName: text(raw['byName']),
      reason: text(raw['reason']),
      ts: intOf(raw['ts']),
      fromStage: raw['fromStage'] == null ? null : intOf(raw['fromStage']),
    );
    return out.label.isEmpty && out.reason.isEmpty ? null : out;
  }
}

/// One request (`req.list`, `request_created`, `request_resolved`). Every
/// field but [id] may be missing.
class Approval {
  const Approval({
    required this.id,
    this.type = '',
    this.status = pending,
    this.from = '',
    this.fromName = '',
    this.subject = '',
    this.subjectName = '',
    this.approvers = const [],
    this.direction = other,
    this.canRespond = false,
    this.createdTs = 0,
    this.resolvedTs,
    this.resolvedBy,
    this.resolvedByName = '',
    this.resolvedByDesignation,
    this.formId = '',
    this.caption = '',
    this.message = '',
    this.reason = '',
    this.stage,
    this.stages,
    this.lines = const [],
    this.fromUser = '',
    this.returned = false,
    this.submissionId,
    this.isTeam = false,
    this.comment = '',
    this.returnTo = '',
    this.fellBack = false,
    this.canReturnToPrevious,
    this.previousApproverName = '',
    this.previousApproverActive = true,
    this.cameBack,
    this.group = '',
    this.toName = '',
    this.membershipLabel = '',
  });

  static const pending = 'pending';
  static const accepted = 'accepted';
  static const rejected = 'rejected';
  static const ignored = 'ignored';
  static const incoming = 'incoming';
  static const outgoing = 'outgoing';
  static const other = 'other';
  static const submissionType = 'submission';

  final int id;

  /// onboarding, associate, host_transfer, group_invite, membership,
  /// submission, handover.
  final String type;
  final String status;
  final String from;
  final String fromName;
  final String subject;
  final String subjectName;
  final List<String> approvers;

  /// incoming, outgoing or other, for the person reading.
  final String direction;
  final bool canRespond;
  final int createdTs;
  final int? resolvedTs;
  final String? resolvedBy;
  final String resolvedByName;
  final String? resolvedByDesignation;

  /// The form a submission request is for (`tstruct`, top level or in
  /// `data`); '' for the other kinds.
  final String formId;

  // What the request's `data` carries.
  final String caption;
  final String message;
  final String reason;
  final int? stage;
  final int? stages;
  final List<ApprovalLine> lines;

  /// Who raised it, lower case (`fromUser`, else `username`, else `from`).
  final String fromUser;

  /// A return keeps `status: rejected` on the request; this says it was a
  /// return, not a decline. See also [isReturned].
  final bool returned;

  /// What the approver wrote with an answer (any answer), '' when nothing.
  final String comment;

  /// `initiator` or `previous` on a return, else ''.
  final String returnTo;

  /// The return was asked for the previous approver but went to the
  /// initiator.
  final bool fellBack;

  /// On a request the viewer may answer: null when the server did not send
  /// the key at all (an older server without the new Return), else whether
  /// "to the previous approver" may be offered.
  final bool? canReturnToPrevious;
  final String previousApproverName;

  /// False: the earlier approver is gone, a return goes to the initiator.
  final bool previousApproverActive;

  /// `data.returned` on a request that came back to an earlier approver.
  final ApprovalCameBack? cameBack;

  /// The record a submission request is about (`submissionId`).
  final int? submissionId;

  /// `data.group` of a group invitation.
  final String group;

  /// Who an introduction (`handover`) is to.
  final String toName;

  /// `data.label` of a `membership` request ("an employee (...)").
  final String membershipLabel;

  /// It came from `req.team`: a direct report raised it (read only).
  final bool isTeam;

  bool get isPending => status == pending;

  /// The server speaks the new Return (it sent `canReturnToPrevious`).
  bool get knowsReturnTo => canReturnToPrevious != null;

  /// A return (status `returned` of a record, or `returned: true`).
  bool get isReturned => returned || status.trim().toLowerCase() == 'returned';

  /// "To the previous approver" may be offered.
  bool get mayReturnToPrevious => canReturnToPrevious == true;
  bool get isSubmission => type == submissionType;
  bool get isIncoming => direction == incoming;
  bool get isOutgoing => direction == outgoing;
  String get fromLabel => fromName.isEmpty ? from : fromName;
  String get resolvedByLabel =>
      resolvedByName.isNotEmpty ? resolvedByName : (resolvedBy ?? '');

  Approval copyWith({
    String? status,
    bool? canRespond,
    String? direction,
    int? resolvedTs,
    String? resolvedBy,
    String? resolvedByName,
    String? resolvedByDesignation,
    String? reason,
    bool? returned,
    String? comment,
    String? returnTo,
    bool? fellBack,
    bool? isTeam,
  }) => Approval(
    id: id,
    type: type,
    status: status ?? this.status,
    from: from,
    fromName: fromName,
    subject: subject,
    subjectName: subjectName,
    approvers: approvers,
    direction: direction ?? this.direction,
    canRespond: canRespond ?? this.canRespond,
    createdTs: createdTs,
    resolvedTs: resolvedTs ?? this.resolvedTs,
    resolvedBy: resolvedBy ?? this.resolvedBy,
    resolvedByName: resolvedByName ?? this.resolvedByName,
    resolvedByDesignation: resolvedByDesignation ?? this.resolvedByDesignation,
    formId: formId,
    caption: caption,
    message: message,
    reason: reason ?? this.reason,
    stage: stage,
    stages: stages,
    lines: lines,
    fromUser: fromUser,
    returned: returned ?? this.returned,
    submissionId: submissionId,
    isTeam: isTeam ?? this.isTeam,
    comment: comment ?? this.comment,
    returnTo: returnTo ?? this.returnTo,
    fellBack: fellBack ?? this.fellBack,
    canReturnToPrevious: canReturnToPrevious,
    previousApproverName: previousApproverName,
    previousApproverActive: previousApproverActive,
    cameBack: cameBack,
    group: group,
    toName: toName,
    membershipLabel: membershipLabel,
  );

  /// The same request marked as one of a direct report's (`req.team`).
  Approval asTeam() => copyWith(isTeam: true);

  /// Null when the map has no usable id. [viewer] works out [direction] and
  /// [canRespond] for an event, which does not carry them.
  static Approval? tryParse(Object? json, {String? viewer}) {
    if (json is! Map) return null;
    final id = idNumber(json['id']);
    if (id == null) return null;
    final data = json['data'] is Map ? json['data'] as Map : const {};
    final status = _text(json['status']);
    final from = _text(json['from']);
    final approvers = [
      if (json['approvers'] is List)
        for (final a in json['approvers'] as List) _text(a),
    ];
    var direction = _text(json['direction']);
    var canRespond = json['canRespond'] == true;
    if (direction.isEmpty && viewer != null) {
      final me = viewer.toLowerCase();
      direction = approvers.any((a) => a.toLowerCase() == me)
          ? incoming
          : from.toLowerCase() == me
          ? outgoing
          : other;
      canRespond =
          (status.isEmpty || status == pending) && direction == incoming;
    }
    final summary = data['summary'];
    final fromUser = _text(json['fromUser']).isNotEmpty
        ? _text(json['fromUser'])
        : _text(json['username']).isNotEmpty
        ? _text(json['username'])
        : from;
    return Approval(
      id: id,
      type: _text(json['type']),
      status: status.isEmpty ? pending : status,
      from: from,
      fromName: _text(json['fromName']),
      subject: _text(json['subject']),
      subjectName: _text(json['subjectName']),
      approvers: approvers,
      direction: direction.isEmpty ? other : direction,
      canRespond: canRespond,
      createdTs: intOf(json['createdTs']),
      resolvedTs: json['resolvedTs'] == null ? null : intOf(json['resolvedTs']),
      resolvedBy: json['resolvedBy'] == null ? null : _text(json['resolvedBy']),
      resolvedByName: _text(json['resolvedByName']),
      resolvedByDesignation: json['resolvedByDesignation'] == null
          ? null
          : _text(json['resolvedByDesignation']),
      formId: _text(json['tstruct']).isNotEmpty
          ? _text(json['tstruct'])
          : _text(data['tstruct']),
      caption: _text(data['caption']),
      message: _text(data['message']),
      reason: _text(json['reason']).isNotEmpty
          ? _text(json['reason'])
          : _text(data['reason']),
      stage: data['stage'] == null ? null : intOf(data['stage']),
      stages: data['stages'] == null ? null : intOf(data['stages']),
      fromUser: fromUser.toLowerCase(),
      returned: json['returned'] == true,
      comment: _text(json['comment']),
      returnTo: _text(json['returnTo']),
      fellBack: json['fellBack'] == true,
      canReturnToPrevious: json['canReturnToPrevious'] is bool
          ? json['canReturnToPrevious'] as bool
          : null,
      previousApproverName: _text(json['previousApproverName']),
      previousApproverActive: json['previousApproverActive'] != false,
      cameBack: ApprovalCameBack.tryParse(data['returned']),
      group: _text(data['group']),
      toName: _text(json['toName']).isNotEmpty
          ? _text(json['toName'])
          : _text(data['to']),
      membershipLabel: _text(data['label']),
      submissionId: json['type'] == submissionType
          ? idNumber(json['submissionId'])
          : null,
      isTeam: json['team'] == true,
      lines: [
        if (summary is List)
          for (final s in summary)
            if (s is Map)
              ApprovalLine(
                _text(s['caption']),
                LongText.clip(_text(s['value'])),
              ),
      ],
    );
  }

  static String _text(Object? v) => v is String ? v : idText(v);
}

/// One page of `req.list`.
class ApprovalPage {
  const ApprovalPage(
    this.requests, {
    required this.total,
    required this.hasMore,
  });

  final List<Approval> requests;
  final int total;
  final bool hasMore;

  static ApprovalPage parse(Map<String, dynamic> data) {
    final raw = data['requests'];
    final requests = <Approval>[
      if (raw is List)
        for (final j in raw) ?Approval.tryParse(j),
    ];
    return ApprovalPage(
      requests,
      total: data['total'] == null ? requests.length : intOf(data['total']),
      hasMore: data['hasMore'] == true,
    );
  }
}
