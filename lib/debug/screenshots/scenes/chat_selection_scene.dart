import 'package:flutter/material.dart';

import 'package:connectum/data/models/models.dart';
import 'studio_chat.dart';
import 'studio_people.dart';
import 'studio_thread.dart';

/// One of my messages selected: the selection bar replaces the header with
/// its actions, and the reaction bar floats over the message.
class ChatSelectionScene extends StatelessWidget {
  const ChatSelectionScene({super.key});

  static const selectedId = '504';

  static StudioThread thread() {
    const me = StudioPeople.me;
    final b = ThreadBuilder(
      convId: 'group:operations-team',
      me: me,
      people: StudioPeople.people,
    );
    b.day(0);
    b.msg(
      '501',
      StudioPeople.sofia,
      'Site visit confirmed for Thursday, 10:00. Hard hats are at reception.',
      9,
      22,
      reactions: [react('❤️', 2)],
    );
    b.msg(
      '502',
      StudioPeople.daniel,
      'I will bring the signed purchase request and the supplier samples.',
      9,
      27,
    );
    b.msg(
      '503',
      StudioPeople.priya,
      'Great. @maya please share the floor plan with everyone before then.',
      9,
      31,
    );
    b.msg(
      selectedId,
      me,
      'Floor plan is on its way. I will print three copies for the visit.',
      9,
      38,
      status: MessageStatus.sent,
    );
    b.msg('505', StudioPeople.liam, 'Thanks Maya, that helps a lot.', 9, 40);
    return b.build();
  }

  @override
  Widget build(BuildContext context) => StudioChat(
    thread: thread(),
    title: StudioPeople.groupTitle,
    avatar: StudioPeople.groupAvatar(),
    status: '6 members',
    selected: const [selectedId],
  );
}
