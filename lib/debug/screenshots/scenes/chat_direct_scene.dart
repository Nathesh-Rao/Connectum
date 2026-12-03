import 'package:flutter/material.dart';

import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import 'studio_chat.dart';
import 'studio_people.dart';
import 'studio_thread.dart';

/// A person-to-person chat, end-to-end encrypted: the lock in the header and
/// on every bubble, double ticks, an encrypted file, a reply, reactions.
class ChatDirectScene extends StatelessWidget {
  const ChatDirectScene({super.key});

  static AttachmentTag _secureFile(String name, String size, String type) =>
      AttachmentTag(
        kind: 'file',
        name: name,
        size: size,
        url: '/uploads/studio-secure-${name.length}.e2e',
        type: type,
        e2eKey: 'studio-key',
        e2eIv: 'studio-iv',
      );

  static StudioThread thread() {
    const me = StudioPeople.me;
    final b = ThreadBuilder(
      convId: 'dm:priya',
      me: me,
      people: StudioPeople.people,
      isDirect: true,
    );
    b.day(1);
    b.msg(
      '301',
      me,
      'Hi Priya, do you have five minutes to go over the spec for the standing desks?',
      16,
      10,
      daysAgo: 1,
      isEncrypted: true,
    );
    b.msg(
      '302',
      StudioPeople.priya,
      'Of course. I am out of a meeting at 4:30, call me then.',
      16,
      14,
      daysAgo: 1,
      isEncrypted: true,
    );
    b.day(0);
    b.msg(
      '303',
      StudioPeople.priya,
      'Morning! I went through the spec last night. Two small changes: the frame colour and the cable tray.',
      8,
      2,
      isEncrypted: true,
      reactions: [react('👍', 1, isMine: true)],
    );
    b.msg(
      '304',
      StudioPeople.priya,
      StudioText.files([
        _secureFile('Desk spec v3 (signed).pdf', '1.4 MB', StudioText.pdf),
      ]),
      8,
      3,
      isEncrypted: true,
    );
    b.msg(
      '305',
      me,
      'Perfect, that matches what Daniel quoted. I will send the request to Liam this morning.',
      8,
      20,
      isEncrypted: true,
      replyTo: '303',
      status: MessageStatus.read,
      reactions: [react('🙏', 1)],
    );
    b.msg(
      '306',
      me,
      'Request is in. Thank you for turning it around so fast.',
      9,
      37,
      isEncrypted: true,
      isEdited: true,
      status: MessageStatus.delivered,
    );
    b.msg(
      '307',
      StudioPeople.priya,
      'Anytime. Shout if Liam needs anything from me.',
      9,
      39,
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
