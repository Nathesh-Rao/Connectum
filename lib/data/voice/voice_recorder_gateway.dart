import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../core/log/log.dart';
import '../../core/utils/voice_note.dart';

/// The microphone: one recording at a time into a file in the app's cache.
/// The only user of the `record` package. A path is never logged.
class VoiceRecorderGateway {
  static const _folder = 'voice-rec';
  static const _levelEvery = Duration(milliseconds: 100);

  AudioRecorder? _made;
  AudioRecorder get _recorder => _made ??= AudioRecorder();

  /// Whether the microphone may be used. With [shouldAsk] the system prompt
  /// is shown when it has not been answered yet.
  Future<bool> hasPermission({required bool shouldAsk}) =>
      _recorder.hasPermission(request: shouldAsk);

  /// A fresh file for a take. Takes left from an earlier run are removed.
  Future<String> newPath() async {
    final base = await getTemporaryDirectory();
    final dir = Directory(p.join(base.path, _folder));
    await dir.create(recursive: true);
    final random = Random.secure();
    final id = [
      for (var i = 0; i < 8; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    return p.join(dir.path, '$id.${VoiceNote.extension}');
  }

  /// Throws when the microphone can't be opened. A call or another app taking
  /// the audio pauses the take (see [pauses]).
  Future<void> start(String path) => _recorder.start(
    const RecordConfig(
      encoder: AudioEncoder.aacLc,
      bitRate: VoiceNote.bitRate,
      sampleRate: VoiceNote.sampleRate,
      numChannels: VoiceNote.channels,
      noiseSuppress: true,
      audioInterruption: AudioInterruptionMode.pause,
      androidConfig: AndroidRecordConfig(manageBluetooth: false),
    ),
    path: path,
  );

  /// Microphone readings in dBFS while recording.
  Stream<double> levels() =>
      _recorder.onAmplitudeChanged(_levelEvery).map((a) => a.current);

  /// Fires when the system paused the take.
  Stream<void> pauses() =>
      _recorder.onStateChanged().where((s) => s == RecordState.pause);

  /// Ends the take; false when no file came of it.
  Future<bool> stop() async => await _recorder.stop() != null;

  /// Ends the take and drops its file.
  Future<void> cancel() => _recorder.cancel();

  Future<int> sizeOf(String path) async {
    try {
      final file = File(path);
      return await file.exists() ? await file.length() : 0;
    } on FileSystemException {
      return 0;
    }
  }

  Future<void> delete(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (e) {
      AppLog.w('voice_recorder', 'delete ${e.runtimeType}');
    }
  }

  /// Removes every take on the phone (app start, sign out).
  static Future<void> clearAll() async {
    try {
      final base = await getTemporaryDirectory();
      final dir = Directory(p.join(base.path, _folder));
      if (await dir.exists()) await dir.delete(recursive: true);
    } on FileSystemException catch (e) {
      AppLog.w('voice_recorder', 'clear ${e.runtimeType}');
    }
  }

  Future<void> dispose() async {
    final made = _made;
    _made = null;
    await made?.dispose();
  }
}
