import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '../../core/log/log.dart';
import '../../core/utils/attachment_tag.dart';
import '../../core/utils/voice_note.dart';
import '../../core/utils/voice_texts.dart';
import '../repositories/attachment_repository.dart';
import '../repositories/voice_played_repository.dart';
import 'voice_audio_session.dart';
import 'voice_file_loader.dart';
import 'voice_player_gateway.dart';

enum VoicePhase { idle, loading, playing, paused, failed }

/// Something that can be played: a voice message, or a take on the phone that
/// has not been sent yet ([localPath]).
class VoiceItem {
  const VoiceItem({
    required this.key,
    required this.conversationId,
    this.tag,
    this.localPath,
    this.seconds,
    this.isReceived = false,
  });

  final String key;
  final String conversationId;
  final AttachmentTag? tag;
  final String? localPath;

  /// The length the message itself states, when it does.
  final int? seconds;

  /// Someone else sent it: it counts as unplayed until it plays here.
  final bool isReceived;
}

/// How one item looks right now.
class VoiceView {
  const VoiceView({
    this.phase = VoicePhase.idle,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.download = 0,
    this.error,
    this.canRetry = true,
  });

  final VoicePhase phase;
  final Duration position;

  /// Zero until the message or the player says.
  final Duration duration;

  /// 0 to 1 while loading.
  final double download;
  final String? error;
  final bool canRetry;

  double get progress => duration.inMilliseconds <= 0
      ? 0
      : (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);

  VoiceView copyWith({
    VoicePhase? phase,
    Duration? position,
    Duration? duration,
    double? download,
  }) => VoiceView(
    phase: phase ?? this.phase,
    position: position ?? this.position,
    duration: duration ?? this.duration,
    download: download ?? this.download,
    error: error,
    canRetry: canRetry,
  );
}

/// The one voice player of the app, so only one message sounds at a time and
/// playback outlives any rebuild of a bubble. It pauses when the app leaves
/// the screen, when headphones are pulled and when its chat closes. The next
/// message is never started by itself (the web has no auto-play).
class VoicePlayerService with WidgetsBindingObserver {
  VoicePlayerService({
    required this.loader,
    required this.gateway,
    required this.session,
    required this.played,
  });

  final VoiceFileLoader? loader;
  final VoicePlayerGateway gateway;
  final VoiceAudioSession session;
  final VoicePlayedRepository played;

  final _active = RxnString();
  final _view = const VoiceView().obs;
  final _rests = <String, VoiceView>{}.obs;
  final speed = 1.0.obs;

  VoiceItem? _item;
  VoiceHandle? _handle;
  VoiceFile? _file;
  CancelToken? _cancel;
  StreamSubscription<void>? _noisy;
  int _run = 0;

  void init() {
    WidgetsBinding.instance.addObserver(this);
    _noisy = session.becomingNoisy().listen((_) => pause());
  }

  void close() {
    WidgetsBinding.instance.removeObserver(this);
    _noisy?.cancel();
    stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      pause();
    }
  }

  /// Shows [item] in a fixed state with nothing opened (the screenshot studio
  /// and widget tests).
  void show(VoiceItem item, VoiceView view) {
    _item = item;
    _active.value = item.key;
    _view.value = view;
  }

  /// Reads Rx values: call it inside an `Obx`.
  VoiceView viewOf(VoiceItem item) {
    final known = Duration(seconds: item.seconds ?? 0);
    final isActive = _active.value == item.key;
    final view = isActive ? _view.value : _rests[item.key];
    if (view == null) return VoiceView(duration: known);
    return view.duration > Duration.zero
        ? view
        : view.copyWith(duration: known);
  }

  /// A received message that has not played on this phone. Local only.
  bool isUnplayed(VoiceItem item) =>
      item.isReceived && !played.isPlayed(item.key);

  void cycleSpeed() {
    speed.value = VoiceNote.nextSpeed(speed.value);
    final handle = _handle;
    if (handle != null && handle.isPlaying) {
      _guard(() => handle.setSpeed(speed.value));
    }
  }

  /// The play button: starts, pauses, resumes, or cancels a download.
  Future<void> toggle(VoiceItem item) async {
    if (_active.value != item.key) return _start(item);
    switch (_view.value.phase) {
      case VoicePhase.playing:
        await pause();
      case VoicePhase.paused:
        await _resume();
      case VoicePhase.loading:
        stop();
      case VoicePhase.idle || VoicePhase.failed:
        await _start(item);
    }
  }

  /// Moves to [fraction] of the message; an idle one starts there.
  Future<void> seek(VoiceItem item, double fraction) async {
    final at = fraction.clamp(0.0, 1.0);
    if (_active.value != item.key || _handle == null) {
      if (_active.value == item.key &&
          _view.value.phase == VoicePhase.loading) {
        return;
      }
      return _start(item, at: at);
    }
    final handle = _handle!;
    final to = handle.duration * at;
    _view.value = _view.value.copyWith(position: to);
    await _guard(() => handle.seek(to));
  }

  Future<void> pause() async {
    final handle = _handle;
    if (handle == null) {
      if (_view.value.phase == VoicePhase.loading) stop();
      return;
    }
    if (_view.value.phase != VoicePhase.playing) return;
    _view.value = _view.value.copyWith(phase: VoicePhase.paused);
    await _guard(handle.pause);
  }

  /// A chat closed: what it was playing stops.
  void leave(String conversationId) {
    if (_item?.conversationId == conversationId) stop();
  }

  /// Drops the player. The place reached is kept for the next play.
  void stop() {
    final item = _item;
    if (item != null) {
      final view = _view.value;
      if (view.phase == VoicePhase.playing || view.phase == VoicePhase.paused) {
        _rests[item.key] = view.copyWith(phase: VoicePhase.idle);
      }
    }
    _drop();
  }

  /// Forgets what is kept for [key] (a take that was deleted or sent).
  void forget(String key) {
    if (_item?.key == key) _drop();
    _rests.remove(key);
  }

  void _drop() {
    _run++;
    _cancel?.cancel();
    _cancel = null;
    final handle = _handle;
    final file = _file;
    _handle = null;
    _file = null;
    _item = null;
    _active.value = null;
    _view.value = const VoiceView();
    if (handle != null || file != null) {
      fireAndLog('voice_player', () async {
        await handle?.dispose();
        await file?.release?.call();
      });
    }
  }

  Future<void> _start(VoiceItem item, {double? at}) async {
    final resumeAt = _rests[item.key]?.position ?? Duration.zero;
    stop();
    _rests.remove(item.key);
    final run = _run;
    _item = item;
    _active.value = item.key;
    _view.value = VoiceView(
      phase: VoicePhase.loading,
      duration: Duration(seconds: item.seconds ?? 0),
    );
    VoiceFile? file;
    VoiceHandle? handle;
    try {
      final path = item.localPath;
      if (path != null) {
        file = VoiceFile(path);
      } else {
        final load = loader;
        final tag = item.tag;
        if (load == null || tag == null) {
          throw const AttachmentException(
            VoiceTexts.cantOpen,
            isRetryable: false,
          );
        }
        final cancel = _cancel = CancelToken();
        file = await load.load(
          tag,
          cancel: cancel,
          onProgress: (p) {
            if (run == _run) _view.value = _view.value.copyWith(download: p);
          },
        );
      }
      if (run != _run) return await file.release?.call();
      await session.forPlayback();
      handle = await gateway.open(file.path);
      if (run != _run) {
        await handle.dispose();
        return await file.release?.call();
      }
      _file = file;
      _handle = handle;
      final length = handle.duration;
      var from = at != null ? length * at : resumeAt;
      if (from >= length) from = Duration.zero;
      if (from > Duration.zero) await handle.seek(from);
      await handle.setSpeed(speed.value);
      if (run != _run) return;
      _view.value = VoiceView(
        phase: VoicePhase.playing,
        position: from,
        duration: length > Duration.zero ? length : _view.value.duration,
      );
      final opened = handle;
      handle.addListener(() => _onPlayer(run, opened));
      await handle.play();
      if (item.isReceived) await played.mark(item.key);
    } on AttachmentException catch (e) {
      _fail(run, item, e.message, canRetry: e.isRetryable);
    } catch (e, st) {
      AppLog.e('voice_player', e, st);
      if (handle != null && _handle == null) await _guard(handle.dispose);
      _fail(run, item, VoiceTexts.cantPlay);
    }
  }

  void _fail(int run, VoiceItem item, String why, {bool canRetry = true}) {
    if (run != _run) return;
    _drop();
    _rests[item.key] = VoiceView(
      phase: VoicePhase.failed,
      duration: Duration(seconds: item.seconds ?? 0),
      error: why,
      canRetry: canRetry,
    );
  }

  Future<void> _resume() async {
    final handle = _handle;
    if (handle == null) return;
    await session.forPlayback();
    _view.value = _view.value.copyWith(phase: VoicePhase.playing);
    await _guard(() async {
      await handle.setSpeed(speed.value);
      await handle.play();
    });
  }

  void _onPlayer(int run, VoiceHandle handle) {
    if (run != _run) return;
    final item = _item;
    if (item == null) return;
    if (handle.hasError) return _fail(run, item, VoiceTexts.cantPlay);
    if (handle.isCompleted) {
      if (_view.value.position == Duration.zero &&
          _view.value.phase == VoicePhase.paused) {
        return;
      }
      _view.value = _view.value.copyWith(
        phase: VoicePhase.paused,
        position: Duration.zero,
      );
      fireAndLog('voice_player', () async {
        await handle.pause();
        await handle.seek(Duration.zero);
      });
      return;
    }
    // The system may pause (a call, another app) or resume on its own.
    final isPlaying = handle.isPlaying;
    final phase = _view.value.phase;
    if (phase != VoicePhase.playing && !isPlaying) return;
    _view.value = _view.value.copyWith(
      phase: isPlaying ? VoicePhase.playing : VoicePhase.paused,
      position: handle.position,
    );
  }

  Future<void> _guard(Future<void> Function() call) async {
    try {
      await call();
    } catch (e, st) {
      AppLog.e('voice_player', e, st);
    }
  }
}
