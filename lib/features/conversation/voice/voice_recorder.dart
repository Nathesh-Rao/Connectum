import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import '../../../data/voice/voice_player_service.dart';
import '../../../data/voice/voice_recorder_gateway.dart';

enum VoiceRecPhase {
  idle,

  /// Recording while the microphone is held.
  holding,

  /// Recording hands-free (slid up, or started by a screen reader).
  locked,

  /// Stopped: listen, then send or delete.
  preview,
  sending,
}

/// A finished recording on the phone.
class VoiceTake {
  const VoiceTake({
    required this.path,
    required this.seconds,
    required this.bytes,
    required this.peaks,
    required this.madeAt,
  });

  final String path;
  final int seconds;
  final int bytes;

  /// The take's own shape, for the preview only: the tag carries none.
  final List<int> peaks;
  final DateTime madeAt;
}

/// The recording side of one composer: hold to record, slide to cancel or to
/// lock, release to send; a stopped take waits to be sent or deleted.
class VoiceRecorder {
  VoiceRecorder({
    required this.gateway,
    required this.conversationId,
    required this.send,
    required this.say,
    this.player,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// How far the finger slides toward the start edge to cancel, and up to
  /// lock, in logical pixels.
  static const cancelDistance = 96.0;
  static const lockDistance = 72.0;

  static const _tick = Duration(milliseconds: 100);
  static const _liveBars = 96;

  final VoiceRecorderGateway gateway;
  final String conversationId;

  /// Uploads and queues [upload]. Null when it went; else why not.
  final Future<String?> Function(PendingUpload upload) send;
  final void Function(String message) say;
  final VoicePlayerService? player;
  final DateTime Function() _now;

  final phase = VoiceRecPhase.idle.obs;
  final elapsed = Duration.zero.obs;

  /// The latest microphone levels, 0 to 1, oldest first.
  final levels = <double>[].obs;

  /// 0 to 1: how close the held finger is to cancelling and to locking.
  final cancelDrag = 0.0.obs;
  final lockDrag = 0.0.obs;

  /// The microphone is refused: the composer offers Settings.
  final isMicOff = false.obs;

  /// The upload of the take being sent, for its progress.
  final upload = Rxn<PendingUpload>();

  VoiceTake? _take;
  VoiceTake? get take => _take;

  String? _path;
  DateTime? _startedAt;
  Timer? _timer;
  StreamSubscription<double>? _levels;
  StreamSubscription<void>? _pauses;
  final _all = <double>[];
  int _run = 0;
  bool _isStarting = false;
  bool _isEnding = false;
  bool _isDeleting = false;
  bool _isClosed = false;

  /// What happened to the finger while the microphone was still opening.
  bool _isReleasedEarly = false;
  bool _isLockedEarly = false;

  bool get isBusy => phase.value != VoiceRecPhase.idle;
  bool get isRecording =>
      phase.value == VoiceRecPhase.holding ||
      phase.value == VoiceRecPhase.locked;

  /// Puts a finished take in the preview (the screenshot studio).
  void showTake(VoiceTake take) {
    _take = take;
    phase.value = VoiceRecPhase.preview;
  }

  /// The preview's player item, while there is a take.
  VoiceItem? get previewItem => switch (_take) {
    final t? => VoiceItem(
      key: t.path,
      conversationId: conversationId,
      localPath: t.path,
      seconds: t.seconds,
    ),
    null => null,
  };

  /// The finger went down on the microphone.
  Future<void> press() => _begin(isLocked: false);

  /// Recording with no finger held (the screen reader's activate).
  Future<void> startLocked() => _begin(isLocked: true);

  Future<void> _begin({required bool isLocked}) async {
    if (_isClosed || isBusy || _isStarting) return;
    _isStarting = true;
    _isReleasedEarly = false;
    _isLockedEarly = false;
    final run = ++_run;
    try {
      if (!await gateway.hasPermission(shouldAsk: false)) {
        final isGranted = await gateway.hasPermission(shouldAsk: true);
        if (run != _run) return;
        isMicOff.value = !isGranted;
        // The system prompt took the gesture: the next hold records.
        if (isGranted) say(VoiceTexts.holdHint);
        return;
      }
      if (run != _run) return;
      isMicOff.value = false;
      await player?.pause();
      final path = await gateway.newPath();
      if (run != _run) return;
      _path = path;
      elapsed.value = Duration.zero;
      cancelDrag.value = 0;
      lockDrag.value = 0;
      levels.clear();
      _all.clear();
      phase.value = isLocked ? VoiceRecPhase.locked : VoiceRecPhase.holding;
      await gateway.start(path);
      if (run != _run) {
        await _dropRecording(path);
        return;
      }
      fireAndLog('voice_recorder', HapticFeedback.mediumImpact);
      _startedAt = _now();
      _timer = Timer.periodic(_tick, (_) => _onTick());
      _levels = gateway.levels().listen(
        _onLevel,
        onError: (Object e, StackTrace st) =>
            AppLog.e('voice_recorder', e, st, 'levels'),
      );
      _pauses = gateway.pauses().listen(
        (_) => interrupted(),
        onError: (Object e, StackTrace st) =>
            AppLog.e('voice_recorder', e, st, 'state'),
      );
      AppLog.i('voice_recorder', 'recording started');
    } catch (e, st) {
      AppLog.e('voice_recorder', e, st, 'start');
      if (run == _run) {
        _reset();
        say(VoiceTexts.micBusy);
      }
      return;
    } finally {
      _isStarting = false;
    }
    if (_isReleasedEarly) {
      await release();
    } else if (_isLockedEarly) {
      lock();
    }
  }

  void _onTick() {
    final from = _startedAt;
    if (from == null) return;
    final length = _now().difference(from);
    elapsed.value = length > VoiceNote.maxLength ? VoiceNote.maxLength : length;
    if (length >= VoiceNote.maxLength) {
      fireAndLog(
        'voice_recorder',
        () => stopToPreview(VoiceTexts.limitReached),
      );
    }
  }

  void _onLevel(double dbfs) {
    final level = VoiceNote.level(dbfs);
    _all.add(level);
    levels.add(level);
    if (levels.length > _liveBars) levels.removeAt(0);
  }

  /// The held finger moved by [toStart] toward the start edge and [up].
  void drag({required double toStart, required double up}) {
    if (phase.value != VoiceRecPhase.holding) return;
    cancelDrag.value = (toStart / cancelDistance).clamp(0.0, 1.0);
    lockDrag.value = (up / lockDistance).clamp(0.0, 1.0);
    if (cancelDrag.value >= 1) {
      fireAndLog('voice_recorder', cancel);
    } else if (lockDrag.value >= 1) {
      lock();
    }
  }

  void lock() {
    if (_isStarting) {
      _isLockedEarly = true;
      return;
    }
    if (phase.value != VoiceRecPhase.holding) return;
    phase.value = VoiceRecPhase.locked;
    cancelDrag.value = 0;
    lockDrag.value = 0;
    fireAndLog('voice_recorder', HapticFeedback.selectionClick);
  }

  /// The held finger came up: a long enough take is sent.
  Future<void> release() async {
    if (_isStarting) {
      _isReleasedEarly = true;
      return;
    }
    if (phase.value != VoiceRecPhase.holding) return;
    await _finish(thenSend: true);
  }

  /// Slid away or deleted while recording.
  Future<void> cancel() async {
    if (!isRecording && !_isStarting) return;
    final path = _path;
    _run++;
    _reset();
    fireAndLog('voice_recorder', HapticFeedback.lightImpact);
    if (path != null) await _dropRecording(path);
    AppLog.i('voice_recorder', 'recording cancelled');
  }

  /// Stops and keeps the take to be listened to.
  Future<void> stopToPreview([String? why]) async {
    if (!isRecording) return;
    final kept = await _finish(thenSend: false);
    if (kept && why != null) say(why);
  }

  /// A call, another app taking the audio, or the app leaving the screen: what
  /// was recorded is kept, never sent by itself.
  Future<void> interrupted() async {
    if (_isStarting) {
      await cancel();
      return;
    }
    await stopToPreview(VoiceTexts.interrupted);
  }

  /// Send: while locked it stops first.
  Future<void> sendNow() async {
    if (isRecording) {
      await _finish(thenSend: true);
    } else if (phase.value == VoiceRecPhase.preview) {
      await _send();
    }
  }

  /// The trash button: drops the take, stopping a recording or an upload.
  Future<void> delete() async {
    if (isRecording) return cancel();
    if (phase.value == VoiceRecPhase.sending) {
      _isDeleting = true;
      upload.value?.cancel.cancel();
      return;
    }
    await _dropTake();
  }

  /// Ends the recording. True when a take was kept or sent.
  Future<bool> _finish({required bool thenSend}) async {
    if (_isEnding) return false;
    _isEnding = true;
    try {
      final path = _path;
      final length = elapsed.value;
      final from = _startedAt;
      final total = from == null ? length : _now().difference(from);
      _stopListening();
      if (path == null) return false;
      if (total < VoiceNote.minLength) {
        _run++;
        _reset();
        await _dropRecording(path);
        say(VoiceTexts.holdHint);
        return false;
      }
      final isSaved = await gateway.stop();
      final bytes = isSaved ? await gateway.sizeOf(path) : 0;
      if (_isClosed) {
        await gateway.delete(path);
        return false;
      }
      if (bytes <= 0) {
        _reset();
        await gateway.delete(path);
        say(VoiceTexts.notSaved);
        return false;
      }
      _take = VoiceTake(
        path: path,
        seconds: VoiceNote.secondsOf(
          total > VoiceNote.maxLength ? VoiceNote.maxLength : total,
        ),
        bytes: bytes,
        peaks: VoiceNote.peaks(_all),
        madeAt: _now(),
      );
      _path = null;
      phase.value = VoiceRecPhase.preview;
    } catch (e, st) {
      AppLog.e('voice_recorder', e, st, 'stop');
      _reset();
      say(VoiceTexts.notSaved);
      return false;
    } finally {
      _isEnding = false;
    }
    if (thenSend) await _send();
    return true;
  }

  Future<void> _send() async {
    final t = _take;
    if (t == null || phase.value != VoiceRecPhase.preview) return;
    phase.value = VoiceRecPhase.sending;
    _isDeleting = false;
    player?.forget(t.path);
    final going = PendingUpload(
      id: t.path,
      file: PickedAttachment(
        kind: VoiceNote.tagKind,
        path: t.path,
        name: VoiceNote.nameOf(t.seconds),
        mime: VoiceNote.mime,
        bytes: t.bytes,
        uploadName: VoiceNote.uploadName(t.madeAt),
        durationSeconds: t.seconds,
      ),
    );
    upload.value = going;
    fireAndLog('voice_recorder', HapticFeedback.lightImpact);
    String? why;
    try {
      why = await send(going);
    } on AttachmentException catch (e) {
      why = e.message;
    } on DioException catch (e) {
      AppLog.w('voice_recorder', 'send ${e.type.name}');
      why = VoiceTexts.sendFailed;
    } catch (e, st) {
      AppLog.e('voice_recorder', e, st, 'send');
      why = VoiceTexts.sendFailed;
    }
    upload.value = null;
    if (why == null || _isDeleting || _isClosed) {
      await _dropTake();
      return;
    }
    phase.value = VoiceRecPhase.preview;
    say(why);
  }

  Future<void> _dropTake() async {
    final t = _take;
    _take = null;
    _reset();
    if (t == null) return;
    player?.forget(t.path);
    await gateway.delete(t.path);
  }

  Future<void> _dropRecording(String path) async {
    try {
      await gateway.cancel();
    } catch (e, st) {
      AppLog.e('voice_recorder', e, st, 'cancel');
    }
    await gateway.delete(path);
  }

  void _stopListening() {
    _timer?.cancel();
    _timer = null;
    _levels?.cancel();
    _levels = null;
    _pauses?.cancel();
    _pauses = null;
    _startedAt = null;
  }

  void _reset() {
    _stopListening();
    _path = null;
    cancelDrag.value = 0;
    lockDrag.value = 0;
    elapsed.value = Duration.zero;
    levels.clear();
    phase.value = VoiceRecPhase.idle;
  }

  void dismissMicOff() => isMicOff.value = false;

  /// The chat closes. True when a recording was dropped unsent. A send under
  /// way carries on and removes its own file.
  bool close() {
    if (_isClosed) return false;
    _isClosed = true;
    final isSending = phase.value == VoiceRecPhase.sending;
    final path = _path;
    final t = _take;
    final isDropped = !isSending && (isRecording || t != null);
    _run++;
    _stopListening();
    fireAndLog('voice_recorder', () async {
      if (path != null) await _dropRecording(path);
      if (!isSending) {
        if (t != null) await gateway.delete(t.path);
        await gateway.dispose();
      }
    });
    return isDropped;
  }
}
