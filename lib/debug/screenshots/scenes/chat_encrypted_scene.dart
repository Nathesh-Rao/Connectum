import 'package:flutter/material.dart';

import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/conversation/conversation.dart';
import 'studio_chat.dart';
import 'studio_people.dart';
import 'studio_thread.dart';

/// An encrypted chat: the notice at the very top, and messages this phone is
/// still waiting for a key to open (theirs and one of mine from another
/// device).
class ChatEncryptedScene extends StatelessWidget {
  const ChatEncryptedScene({super.key});

  static StudioThread thread() {
    const me = StudioPeople.me;
    final b = ThreadBuilder(
      convId: 'dm:priya',
      me: me,
      people: StudioPeople.people,
      isDirect: true,
    );
    b.status(ChatItemKind.e2eNotice);
    b.status(ChatItemKind.start);
    b.day(0);
    b.msg(
      '701',
      StudioPeople.priya,
      'secret',
      9,
      10,
      isEncrypted: true,
      decryptState: 'cant_decrypt',
      unreadableCode: 'not_for_this_device',
    );
    b.msg(
      '702',
      me,
      'secret',
      9,
      11,
      isEncrypted: true,
      decryptState: 'cant_decrypt',
      unreadableCode: 'not_for_this_device',
      status: MessageStatus.sent,
    );
    b.msg(
      '703',
      StudioPeople.priya,
      'This one opened fine.',
      9,
      14,
      isEncrypted: true,
    );
    return b.build();
  }

  @override
  Widget build(BuildContext context) => StudioChat(
    thread: thread(),
    title: StudioPeople.priya,
    avatar: StudioPeople.personAvatar(StudioPeople.priya),
    status: 'Active now',
    isEncrypted: true,
  );
}
