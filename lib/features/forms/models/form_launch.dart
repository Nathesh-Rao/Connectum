import 'dart:convert';

import 'package:connectum/data/models/models.dart';

enum FormMode { create, edit, resubmit }

/// What the form screen is opened for. Passed as the route argument; [tag]
/// is unique per opening, so two forms never share a controller.
class FormLaunch {
  FormLaunch({
    required this.name,
    required this.scope,
    required this.caption,
    this.mode = FormMode.create,
    this.convId,
    this.submissionId,
    this.savedValues,
    this.errorDetails,
    this.isEncryptedChat = false,
    this.legacy,
    this.savedFiles = const {},
    this.savedLabels = const {},
  }) : tag = 'form-${newCid()}';

  /// "Review" of something an older version queued: the form again with the
  /// stored answers and the server's old complaint.
  factory FormLaunch.review(LegacyForm item, {bool isEncryptedChat = false}) =>
      FormLaunch(
        name: item.name,
        scope: item.scope,
        caption: item.caption,
        mode: item.isNew
            ? FormMode.create
            : item.isResubmit
            ? FormMode.resubmit
            : FormMode.edit,
        convId: item.chat,
        submissionId: item.isNew ? null : item.refId,
        errorDetails: item.errors,
        isEncryptedChat: isEncryptedChat,
        legacy: item,
      );

  /// An edit of a submission of mine, or its resubmit when it was declined
  /// and the approver allowed a fix.
  factory FormLaunch.forSubmission(
    FormCardData card,
    FormSubmission saved, {
    required String me,
    String scope = '',
    String? convId,
    bool isEncryptedChat = false,
  }) {
    Object? decoded;
    try {
      decoded = jsonDecode(saved.valuesJson);
    } on FormatException {
      decoded = null;
    }
    return FormLaunch(
      name: card.structure,
      scope: card.scope.isNotEmpty ? card.scope : scope,
      caption: card.caption,
      mode: card.canFix(me) ? FormMode.resubmit : FormMode.edit,
      convId: convId,
      submissionId: card.id,
      savedValues: decoded is Map ? decoded.cast<String, dynamic>() : {},
      savedLabels: _labels(saved.labelsJson),
      isEncryptedChat: isEncryptedChat,
    );
  }

  static Map<String, dynamic> _labels(String? json) {
    if (json == null) return const {};
    try {
      final decoded = jsonDecode(json);
      return decoded is Map ? decoded.cast<String, dynamic>() : const {};
    } on FormatException {
      return const {};
    }
  }

  final String tag;

  /// The form's name (what `tstruct.get` takes) and its scope, `user` or
  /// `admin`.
  final String name;
  final String scope;
  final String caption;
  final FormMode mode;

  /// The conversation the form was opened from, null from the workspace.
  /// Whether anything is posted into it is `FormChatRule`'s decision.
  final String? convId;

  /// The submission being edited or resubmitted (a server id).
  final String? submissionId;

  /// The saved answers an edit starts from.
  final Map<String, dynamic>? savedValues;

  /// Names of the files the saved answers hold, by file id (`submission.get`
  /// `files`), so an edit shows them by name, also files someone else
  /// uploaded.
  final Map<String, SavedFile> savedFiles;

  /// The words the record keeps for its choices (`labels`, a grid cell as
  /// `section.row.field`): what a saved value reads as before its list is in.
  final Map<String, dynamic> savedLabels;

  /// The server's complaint about a submission being fixed (`details`).
  final Object? errorDetails;

  /// The leftover of an older version being reviewed.
  final LegacyForm? legacy;

  /// The conversation is end-to-end encrypted: the form says its message is
  /// not.
  final bool isEncryptedChat;

  bool get isEdit => mode != FormMode.create;

  String get title => isEdit ? 'Edit - $caption' : caption;

  String get buttonLabel => switch (mode) {
    FormMode.create => 'Done',
    FormMode.edit => 'Save',
    FormMode.resubmit => 'Resubmit',
  };
}
