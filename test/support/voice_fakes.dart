import 'dart:async';

import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/voice/voice_audio_session.dart';
import 'package:connectum/data/voice/voice_file_loader.dart';
import 'package:connectum/data/voice/voice_player_gateway.dart';
import 'package:connectum/data/voice/voice_player_service.dart';
import 'package:connectum/data/voice/voice_recorder_gateway.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// The microphone, in memory.
class FakeMic extends Fake implements VoiceRecorderGateway {
  bool isAllowed = true;

  /// Whether the system has already been asked.
  bool isAsked = true;
  Object? startFailure;
  int size = 4000;
  bool isRecording = false;
  final calls = <String>[];
  final deleted = <String>[];
  final level = StreamController<double>.broadcast(sync: true);
  final paused = StreamController<void>.broadcast(sync: true);
  int _next = 0;

  @override
  Future<bool> hasPermission({required bool shouldAsk}) async {
    if (!shouldAsk) return isAsked && isAllowed;
    calls.add('ask');
    isAsked = true;
    return isAllowed;
  }

  @override
  Future<String> newPath() async => '/tmp/take-${_next++}.m4a';

  @override
  Future<void> start(String path) async {
    final f = startFailure;
    if (f != null) throw f;
    isRecording = true;
    calls.add('start');
  }

  @override
  Stream<double> levels() => level.stream;

  @override
  Stream<void> pauses() => paused.stream;

  @override
  Future<bool> stop() async {
    isRecording = false;
    calls.add('stop');
    return true;
  }

  @override
  Future<void> cancel() async {
    isRecording = false;
    calls.add('cancel');
  }

  @override
  Future<int> sizeOf(String path) async => size;

  @override
  Future<void> delete(String path) async => deleted.add(path);

  @override
  Future<void> dispose() async {}
}

class FakeHandle extends Fake implements VoiceHandle {
  FakeHandle(this.path, this.log);

  final String path;
  final List<String> log;
  final _listeners = <VoidCallback>[];

  @override
  Duration duration = const Duration(seconds: 20);
  @override
  Duration position = Duration.zero;
  @override
  bool isPlaying = false;
  @override
  bool isCompleted = false;
  @override
  bool hasError = false;
  double speed = 1;
  bool isDisposed = false;

  void tick() {
    for (final l in List.of(_listeners)) {
      l();
    }
  }

  @override
  void addListener(VoidCallback listener) => _listeners.add(listener);

  @override
  Future<void> play() async {
    isPlaying = true;
    log.add('play $path');
  }

  @override
  Future<void> pause() async {
    isPlaying = false;
    log.add('pause $path');
  }

  @override
  Future<void> seek(Duration to) async {
    position = to;
    isCompleted = false;
  }

  @override
  Future<void> setSpeed(double value) async => speed = value;

  @override
  Future<void> dispose() async {
    isDisposed = true;
    log.add('dispose $path');
  }
}

class FakePlayerGateway extends Fake implements VoicePlayerGateway {
  final log = <String>[];
  final handles = <FakeHandle>[];
  Object? failure;

  @override
  Future<VoiceHandle> open(String path) async {
    final f = failure;
    if (f != null) throw f;
    final handle = FakeHandle(path, log);
    handles.add(handle);
    return handle;
  }
}

class FakeSession extends Fake implements VoiceAudioSession {
  final noisy = StreamController<void>.broadcast(sync: true);

  @override
  Future<void> forPlayback() async {}

  @override
  Stream<void> becomingNoisy() => noisy.stream;
}

class FakeLoader extends Fake implements VoiceFileLoader {
  AttachmentException? failure;

  /// Holds the download until completed.
  Completer<void>? gate;
  final released = <String>[];
  CancelToken? lastCancel;

  @override
  Future<VoiceFile> load(
    AttachmentTag tag, {
    required void Function(double progress) onProgress,
    required CancelToken cancel,
  }) async {
    lastCancel = cancel;
    onProgress(0.5);
    await gate?.future;
    final f = failure;
    if (f != null) throw f;
    return VoiceFile(tag.url, release: () async => released.add(tag.url));
  }
}

VoicePlayerService fakePlayer({
  FakeLoader? loader,
  FakePlayerGateway? gateway,
  FakeSession? session,
}) => VoicePlayerService(
  loader: loader ?? FakeLoader(),
  gateway: gateway ?? FakePlayerGateway(),
  session: session ?? FakeSession(),
  played: VoicePlayedRepository.memory(),
);

AttachmentTag voiceTag(String id, {int? seconds = 23}) => AttachmentTag(
  kind: 'audio',
  name: seconds == null ? 'clip.webm' : VoiceNote.nameOf(seconds),
  size: '',
  url: '/uploads/$id.m4a',
  type: 'audio/mp4',
  dur: seconds,
);

VoiceItem voiceItem(
  String id, {
  String chat = 'dm:ann',
  int? seconds = 23,
  bool isReceived = true,
}) {
  final tag = voiceTag(id, seconds: seconds);
  return VoiceItem(
    key: tag.url,
    conversationId: chat,
    tag: tag,
    seconds: tag.seconds,
    isReceived: isReceived,
  );
}
