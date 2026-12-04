import 'dart:math' as math;

/// The rules of a voice message, shared with the web where it has one
/// (docs/voice-message-parity.md): the tag's name carries the length. Pure.
class VoiceNote {
  VoiceNote._();

  static const tagKind = 'audio';

  /// What the phone records and every browser plays.
  static const mime = 'audio/mp4';
  static const extension = 'm4a';
  static const bitRate = 48000;
  static const sampleRate = 44100;
  static const channels = 1;

  /// The web has no limits; these are the app's own. A shorter take is
  /// dropped, a longer one stops at the limit (about 5 MB at [bitRate], under
  /// the server's 8 MB).
  static const minLength = Duration(seconds: 1);
  static const maxLength = Duration(minutes: 15);

  static const speeds = [1.0, 1.5, 2.0];

  static double nextSpeed(double speed) {
    final i = speeds.indexOf(speed);
    return speeds[(i + 1) % speeds.length];
  }

  /// "1×", "1.5×".
  static String speedText(double speed) =>
      '${speed == speed.roundToDouble() ? speed.toInt() : speed}×';

  /// Whole seconds as the web counts them, never under one.
  static int secondsOf(Duration d) => math.max(1, d.inSeconds);

  /// "m:ss".
  static String clock(int seconds) {
    final s = math.max(0, seconds);
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  /// The tag's name, the web's words.
  static String nameOf(int seconds) => 'Voice note (${clock(seconds)})';

  static final _inName = RegExp(r'\((\d{1,4}):([0-5]\d)\)\s*$');

  /// The length a name carries, or null.
  static int? secondsInName(String name) {
    final m = _inName.firstMatch(name);
    if (m == null) return null;
    return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
  }

  /// The name the upload part carries, as the web names its file.
  static String uploadName(DateTime now) =>
      'voice-note-${now.millisecondsSinceEpoch}.$extension';

  /// The extension of a stored or saved copy of a file of [type].
  static String extensionOf(String type) {
    final t = type.toLowerCase();
    if (t.contains('webm')) return 'webm';
    if (t.contains('ogg')) return 'ogg';
    if (t.contains('mpeg') || t.contains('mp3')) return 'mp3';
    if (t.contains('wav')) return 'wav';
    return extension;
  }

  /// A name "Save to device" can use: no colon, the right extension.
  static String saveName(String name, String type) {
    final plain = name.replaceAll(':', '-').trim();
    final ext = extensionOf(type);
    final stem = plain.isEmpty ? 'Voice note' : plain;
    return stem.toLowerCase().endsWith('.$ext') ? stem : '$stem.$ext';
  }

  /// Readings in a bubble's shape and in a preview's.
  static const shapeSize = 64;

  /// The waveform of a received or sent message, 0 to 1. The tag carries no
  /// peaks, so it is drawn from [seed] (the file's address): the same message
  /// has the same shape on every phone, and two messages differ. It rises and
  /// falls like speech but says nothing about the sound.
  static List<double> shapeOf(String seed, {int count = shapeSize}) {
    var h = 0x811C9DC5;
    for (final unit in seed.codeUnits) {
      h = ((h ^ unit) * 0x01000193) & 0x7FFFFFFF;
    }
    double next() {
      h = (h * 48271) % 0x7FFFFFFF;
      if (h == 0) h = 1;
      return h / 0x7FFFFFFF;
    }

    final phase = next() * math.pi * 2;
    final words = 2.5 + next() * 2.5;
    var last = next();
    return [
      for (var i = 0; i < count; i++)
        () {
          final t = i / count;
          final phrase = math.sin(t * math.pi * 2 * words + phase).abs();
          last = last * 0.35 + next() * 0.65;
          final edge = math.min(1.0, math.min(t, 1 - t) * 8 + 0.45);
          return ((0.12 + (0.35 + 0.65 * phrase) * last * 0.95) * edge)
              .clamp(0.12, 1.0)
              .toDouble();
        }(),
    ];
  }

  /// The loudest level in each of [count] equal parts of a take, 0 to 100.
  /// A take with fewer readings than parts repeats them.
  static List<int> peaks(List<double> levels, {int count = shapeSize}) {
    if (levels.isEmpty) return List.filled(count, 0);
    final n = levels.length;
    return [
      for (var i = 0; i < count; i++)
        () {
          final from = math.min(n - 1, i * n ~/ count);
          final to = math.max(from + 1, (i + 1) * n ~/ count);
          var top = 0.0;
          for (var j = from; j < to && j < n; j++) {
            if (levels[j] > top) top = levels[j];
          }
          return (top.clamp(0.0, 1.0) * 100).round();
        }(),
    ];
  }

  static const _floorDb = -50.0;

  /// A microphone reading in dBFS as a level from 0 to 1.
  static double level(double dbfs) {
    if (dbfs.isNaN || dbfs <= _floorDb) return 0;
    return math.min(1, (dbfs - _floorDb) / -_floorDb);
  }
}
