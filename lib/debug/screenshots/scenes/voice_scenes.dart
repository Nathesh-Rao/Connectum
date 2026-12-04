import 'package:flutter/material.dart';

import 'package:connectum/data/models/models.dart';
import '../../../data/voice/voice_player_service.dart';
import '../../../features/conversation/voice/voice_recorder.dart';
import '../data/studio_voice.dart';
import 'studio_chat.dart';
import 'studio_people.dart';
import 'studio_thread.dart';

/// The composer while a voice message is recorded: held, locked or stopped.
class VoiceRecordingScene extends StatelessWidget {
  const VoiceRecordingScene({super.key, required this.phase});

  final VoiceRecPhase phase;

  static StudioThread _thread() {
    final b = ThreadBuilder(
      convId: 'group:operations-team',
      me: StudioPeople.me,
      people: StudioPeople.people,
    );
    b.day(0);
    b.msg(
      '501',
      StudioPeople.sofia,
      'Can you talk me through the level 2 changes?',
      9,
      30,
    );
    b.msg(
      '502',
      StudioPeople.me,
      'Easier to say it. One moment.',
      9,
      31,
      status: MessageStatus.sent,
    );
    return b.build();
  }

  @override
  Widget build(BuildContext context) => StudioChat(
    thread: _thread(),
    title: StudioPeople.groupTitle,
    avatar: StudioPeople.groupAvatar(),
    status: '6 members',
    composer: StudioComposer(voice: StudioVoice.recorder(phase)),
  );
}

/// Voice messages in a group: received and unplayed, playing, and sent.
class VoiceBubblesScene extends StatefulWidget {
  const VoiceBubblesScene({super.key});

  @override
  State<VoiceBubblesScene> createState() => _VoiceBubblesSceneState();
}

class _VoiceBubblesSceneState extends State<VoiceBubblesScene> {
  static final _playing = StudioText.voice('daniel', 47);

  late final VoicePlayerService _player = StudioVoice.player()
    ..played.mark(_playing.url)
    ..speed.value = 1.5
    ..show(
      studioVoiceItem(_playing, isMine: false),
      const VoiceView(
        phase: VoicePhase.playing,
        position: Duration(seconds: 19),
        duration: Duration(seconds: 47),
      ),
    );

  static StudioThread _thread() {
    final b = ThreadBuilder(
      convId: 'group:operations-team',
      me: StudioPeople.me,
      people: StudioPeople.people,
    );
    b.day(0);
    b.msg(
      '601',
      StudioPeople.sofia,
      StudioText.files([StudioText.voice('sofia', 23)]),
      9,
      12,
    );
    b.msg('602', StudioPeople.daniel, StudioText.files([_playing]), 9, 15);
    b.msg(
      '603',
      StudioPeople.me,
      StudioText.files([StudioText.voice('me', 8)]),
      9,
      18,
      status: MessageStatus.sent,
    );
    b.msg(
      '604',
      StudioPeople.priya,
      StudioText.files([StudioText.voice('priya', 754)]),
      9,
      22,
    );
    b.msg(
      '605',
      StudioPeople.me,
      'Got it, thanks. Booking the visit now.',
      9,
      24,
      replyTo: '601',
      status: MessageStatus.sent,
    );
    return b.build();
  }

  @override
  Widget build(BuildContext context) => StudioChat(
    thread: _thread(),
    title: StudioPeople.groupTitle,
    avatar: StudioPeople.groupAvatar(),
    status: '6 members',
    player: _player,
  );
}
