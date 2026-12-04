import 'dart:io';

import 'package:audio_session/audio_session.dart';

import '../../core/log/log.dart';

/// The phone's audio route. The only user of the `audio_session` package.
class VoiceAudioSession {
  /// Back to playing after a recording: on iOS the playback category, so the
  /// sound leaves the loudspeaker. Android needs nothing (the player holds its
  /// own audio focus).
  Future<void> forPlayback() async {
    if (!Platform.isIOS) return;
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.speech());
    } catch (e, st) {
      AppLog.e('voice_session', e, st, 'playback category');
    }
  }

  /// Fires when headphones are pulled or a headset drops: playback must not
  /// carry on over the speaker.
  Stream<void> becomingNoisy() async* {
    try {
      final session = await AudioSession.instance;
      yield* session.becomingNoisyEventStream;
    } catch (e, st) {
      AppLog.e('voice_session', e, st, 'noisy events');
    }
  }
}
