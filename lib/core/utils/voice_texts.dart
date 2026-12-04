import 'voice_note.dart';

/// Every word the app says about voice messages.
class VoiceTexts {
  VoiceTexts._();

  static const record = 'Record voice message';
  static const holdHint =
      'Hold the microphone to record, then release to send.';
  static const slideToCancel = 'Slide to cancel';
  static const releaseToCancel = 'Release to cancel';
  static const slideToLock = 'Slide up to lock';
  static const stop = 'Stop recording';
  static const delete = 'Delete recording';
  static const send = 'Send voice message';
  static const sending = 'Sending voice message';
  static const recording = 'Recording';
  static const recorded = 'Recording ready';
  static const handsFree = 'Hands-free';
  static const preview = 'Preview';
  static const sendingShort = 'Sending…';
  static const micOff =
      'Microphone access is off. Allow it in Settings to record.';
  static const openSettings = 'Open Settings';
  static const dismiss = 'Dismiss';
  static const micBusy =
      "The microphone can't be used right now. Another app may be using it.";
  static const interrupted =
      'Recording stopped. Listen, then send or delete it.';
  static const limitReached =
      'Recording stopped at 15 minutes. Listen, then send or delete it.';
  static const notSaved = "The recording couldn't be saved. Try again.";
  static const needsConnection = 'Voice messages need a connection';
  static const sendFailed =
      "Couldn't send the voice message. Please try again.";
  static const discardedOnLeave = 'Voice message not sent';

  static const play = 'Play voice message';
  static const pause = 'Pause voice message';
  static const retry = 'Try again';
  static const cancelDownload = 'Cancel download';
  static const position = 'Playback position';
  static const notPlayed = 'Not played yet';
  static const cantOpen = "This voice message can't be opened here.";
  static const cantPlay = "This voice message can't be played on this phone.";

  static String speed(double value) =>
      'Playback speed ${VoiceNote.speedText(value)}';

  /// The chat list, notifications and forwards: the web's "Voice note".
  static String listLabel(int? seconds) =>
      seconds == null ? 'Voice note' : VoiceNote.nameOf(seconds);

  /// A reply quote: the web's "Voice message".
  static String quoteLabel(int? seconds) => seconds == null
      ? 'Voice message'
      : 'Voice message (${VoiceNote.clock(seconds)})';

  /// "Voice message, 0:23, sent by Priya".
  static String bubbleSemantics(int? seconds, String sender) => [
    'Voice message',
    if (seconds != null) VoiceNote.clock(seconds),
    if (sender.isNotEmpty) 'sent by $sender',
  ].join(', ');
}
