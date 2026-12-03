import 'dart:async';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/socket/socket.dart';

enum FormSaveKind { create, edit, resubmit }

/// One save as a form screen asks for it. [cid] is the screen's one id: every
/// retry of the same save carries it, so the server saves once.
class FormSave {
  const FormSave({
    required this.kind,
    required this.name,
    required this.values,
    required this.cid,
    this.scope = '',
    this.caption = '',
    this.chat,
    this.submissionId,
  });

  final FormSaveKind kind;
  final String name;
  final String scope;
  final String caption;
  final Map<String, dynamic> values;
  final String cid;

  /// A new record posted into a shared thread (`FormChatRule`).
  final String? chat;

  /// The record being edited or resubmitted.
  final String? submissionId;

  bool get isCreate => kind == FormSaveKind.create;
}

enum SubmitStatus {
  /// The server said yes (also `duplicate: true`).
  saved,

  /// Nothing left the phone.
  offline,

  /// The request left and no answer came: it may or may not be saved.
  unconfirmed,

  /// `invalid_values`: the fields are named in [SubmitOutcome.details].
  invalid,

  /// Any other refusal, with words to show.
  refused,

  /// The session ended and could not be taken up again.
  sessionEnded,
}

class SubmitOutcome {
  const SubmitOutcome(
    this.status, {
    this.message = '',
    this.code = '',
    this.details,
    this.data = const {},
  });

  static const offlineText =
      "You're offline. Connect to the internet to submit. Your answers are kept.";
  static const unconfirmedText =
      "Couldn't confirm. Check your connection and try again.";
  static const sessionEndedText = 'Your session ended. Your answers are kept.';
  static const failedText = "That couldn't be saved. Try again.";

  final SubmitStatus status;
  final String message;
  final String code;
  final Object? details;

  /// The server's answer to a save it accepted.
  final Map<String, dynamic> data;

  bool get isSaved => status == SubmitStatus.saved;
  bool get isDuplicate => data['duplicate'] == true;
  bool get isPending => data['recordStatus'] == 'pending';
}

/// Sends one form save and waits for the server's answer. Nothing is queued:
/// what cannot be sent now is told to the form, which stays open.
class FormSubmitter {
  FormSubmitter(this._socket);

  final SocketService _socket;

  /// How long an answer is waited for.
  Duration timeout = const Duration(seconds: 30);

  /// `in_progress`: the same `cid` is asked again after this, [busyTries]
  /// times in all.
  Duration busyGap = const Duration(seconds: 2);
  int busyTries = 5;

  /// How long the connection is waited for after signing in again.
  Duration onlineWait = const Duration(seconds: 15);

  /// The app's own re-auth flow; true when this session is back.
  Future<bool> Function()? reauth;

  bool get isOnline => _socket.isOnline;

  Future<SubmitOutcome> send(String action, Map<String, dynamic> args) async {
    var busy = 0;
    var hasSignedInAgain = false;
    var hasLeft = false;
    while (true) {
      if (!_socket.isOnline) {
        return hasLeft ? _unconfirmed : _offline;
      }
      try {
        final data = await _socket.sdCall(action, args, timeout: timeout);
        return SubmitOutcome(SubmitStatus.saved, data: data);
      } on SocketCallError catch (e) {
        if (e.code == 'not_connected') return hasLeft ? _unconfirmed : _offline;
        if (e.isConnectionGap) return _unconfirmed;
        if (e.code == 'invalid_values') {
          return SubmitOutcome(
            SubmitStatus.invalid,
            code: e.code,
            message: e.message,
            details: e.details,
          );
        }
        if (e.code == 'in_progress' && ++busy < busyTries) {
          hasLeft = true;
          await Future<void>.delayed(busyGap);
          continue;
        }
        if ((e.code == 'session_expired' || e.code == 'unauthenticated') &&
            !hasSignedInAgain &&
            reauth != null) {
          hasSignedInAgain = true;
          if (await _signInAgain()) continue;
          return SubmitOutcome(
            SubmitStatus.sessionEnded,
            code: e.code,
            message: SubmitOutcome.sessionEndedText,
          );
        }
        return SubmitOutcome(
          SubmitStatus.refused,
          code: e.code,
          message: wordsOf(e),
        );
      } catch (e, st) {
        AppLog.e('form_submitter', e, st, action);
        return _unconfirmed;
      }
    }
  }

  static const _offline = SubmitOutcome(
    SubmitStatus.offline,
    message: SubmitOutcome.offlineText,
  );
  static const _unconfirmed = SubmitOutcome(
    SubmitStatus.unconfirmed,
    message: SubmitOutcome.unconfirmedText,
  );

  Future<bool> _signInAgain() async {
    try {
      if (!await reauth!()) return false;
      final end = DateTime.now().add(onlineWait);
      while (!_socket.isOnline && DateTime.now().isBefore(end)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      return true;
    } catch (e, st) {
      AppLog.e('form_submitter', e, st, 'sign in again');
      return false;
    }
  }

  /// A refusal in the server's own words ("Records of this form can't be
  /// edited by the person who created them."); a plain sentence only when it
  /// sent none.
  static String wordsOf(SocketCallError e) {
    final said = e.message.trim();
    if (said.isNotEmpty) return said;
    return switch (e.code) {
      'submission_locked' =>
        "It can't be changed while it waits for approval or after it was "
            'approved.',
      'not_resubmittable' =>
        "It can't be sent again: a decline is final, and a record that "
            'waits for approval cannot be resent.',
      'not_found' => 'That submission no longer exists.',
      'forbidden' => "You can't use this form.",
      'rate_limited' => 'Too many requests. Try again in a moment.',
      'busy' || 'unavailable' => 'The server is busy. Try again in a moment.',
      'in_progress' => 'This save is still running. Try again in a moment.',
      'session_expired' ||
      'unauthenticated' => 'Your session ended. Sign in again.',
      _ => SubmitOutcome.failedText,
    };
  }
}
