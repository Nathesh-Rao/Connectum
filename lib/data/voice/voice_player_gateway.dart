import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

/// One opened sound file.
class VoiceHandle {
  VoiceHandle(this._player);

  final VideoPlayerController _player;

  Duration get duration => _player.value.duration;
  Duration get position => _player.value.position;
  bool get isPlaying => _player.value.isPlaying;
  bool get isCompleted => _player.value.isCompleted;
  bool get hasError => _player.value.hasError;

  void addListener(VoidCallback listener) => _player.addListener(listener);

  Future<void> play() => _player.play();
  Future<void> pause() => _player.pause();
  Future<void> seek(Duration to) => _player.seekTo(to);
  Future<void> setSpeed(double speed) => _player.setPlaybackSpeed(speed);
  Future<void> dispose() => _player.dispose();
}

/// Plays sound through the `video_player` package the app already ships:
/// AVPlayer on iOS (playback category, loudspeaker) and ExoPlayer on Android,
/// which takes the audio focus (it pauses for a call or another app and comes
/// back after a short interruption).
class VoicePlayerGateway {
  Future<VoiceHandle> open(String path) async {
    final player = VideoPlayerController.file(
      File(path),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: false),
    );
    try {
      await player.initialize();
    } catch (_) {
      await player.dispose();
      rethrow;
    }
    return VoiceHandle(player);
  }
}
