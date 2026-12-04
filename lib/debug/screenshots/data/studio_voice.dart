import 'package:get/get.dart';

import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/repositories/repositories.dart';
import '../../../data/voice/voice_audio_session.dart';
import '../../../data/voice/voice_player_gateway.dart';
import '../../../data/voice/voice_player_service.dart';
import '../../../data/voice/voice_recorder_gateway.dart';
import '../../../features/conversation/voice/voice_recorder.dart';

/// Voice messages for the studio: a player that opens nothing and a recorder
/// frozen in one state. No microphone, file or network is touched.
class StudioVoice {
  StudioVoice._();

  static final _take = VoiceTake(
    path: 'studio-take',
    seconds: 23,
    bytes: 140000,
    peaks: [
      for (final v in VoiceNote.shapeOf('studio-take')) (v * 100).round(),
    ],
    madeAt: DateTime(2026),
  );

  static VoicePlayerService player() => VoicePlayerService(
    loader: null,
    gateway: VoicePlayerGateway(),
    session: VoiceAudioSession(),
    played: VoicePlayedRepository.memory(),
  );

  static VoiceRecorder recorder(
    VoiceRecPhase phase, {
    Duration elapsed = const Duration(seconds: 23),
  }) {
    final recorder = VoiceRecorder(
      gateway: VoiceRecorderGateway(),
      conversationId: 'studio',
      player: player(),
      send: (_) async => null,
      say: (_) {},
    );
    recorder.phase.value = phase;
    recorder.elapsed.value = elapsed;
    recorder.levels.assignAll(VoiceNote.shapeOf('studio-live', count: 72));
    if (phase == VoiceRecPhase.preview) recorder.showTake(_take);
    return recorder;
  }
}
