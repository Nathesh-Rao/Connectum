import 'package:flutter/material.dart';

import 'package:connectum/data/models/models.dart';
import 'studio_chat.dart';
import 'studio_people.dart';
import 'studio_thread.dart';

/// The group chat with a mix of everything the chat can show.
class ChatGroupScene extends StatelessWidget {
  const ChatGroupScene({super.key});

  static StudioThread thread() {
    const me = StudioPeople.me;
    final b = ThreadBuilder(
      convId: 'group:operations-team',
      me: me,
      people: StudioPeople.people,
    );
    b.day(4);
    b.msg(
      '101',
      StudioPeople.priya,
      'Morning all. Two things this week: the Harbor Street site visit and the standing desks purchase. Daniel has the quotes.',
      9,
      12,
      daysAgo: 4,
      reactions: [react('👍', 3)],
    );
    b.day(1);
    b.msg(
      '102',
      StudioPeople.daniel,
      'Quotes are in. Three suppliers, and the lowest is 14% under budget.',
      9,
      20,
      daysAgo: 1,
    );
    b.msg(
      '103',
      StudioPeople.daniel,
      StudioText.files([
        StudioText.file('Desk quotes Q4.xlsx', '248 KB', StudioText.xlsx),
      ], 'Comparison sheet, cheapest first.'),
      9,
      21,
      daysAgo: 1,
    );
    b.msg(
      '104',
      me,
      'Thanks Daniel. @liam can you approve once Priya signs off the spec?',
      9,
      34,
      daysAgo: 1,
      status: MessageStatus.sent,
    );
    b.msg(
      '105',
      StudioPeople.liam,
      'Yes. Send it through the form so it is on record. https://intranet.example.com/forms/purchase',
      9,
      40,
      daysAgo: 1,
    );
    b.msg(
      '106',
      StudioPeople.sofia,
      'Site visit notes from Harbor Street: access is through the east gate, hard hats and boots are required from the car park onwards, and the lift to level 2 is out until Thursday so we will take the stairs. The electrical rough-in is done, plastering starts next Monday, and the client wants the desk layout confirmed before then. I will bring the printed floor plan.',
      14,
      5,
      daysAgo: 1,
    );
    b.msg(
      '107',
      StudioPeople.sofia,
      StudioText.files([
        StudioText.picture(1),
        StudioText.picture(2),
        StudioText.picture(3),
        StudioText.picture(4),
      ], 'Level 2, before the fit-out.'),
      14,
      7,
      daysAgo: 1,
      reactions: [react('🔥', 2), react('👀', 1)],
    );
    b.msg(
      '108',
      me,
      'Looks great. Booking the visit for Thursday at 10:00.',
      15,
      2,
      daysAgo: 1,
      replyTo: '106',
      isEdited: true,
      status: MessageStatus.sent,
      reactions: [react('👍', 2, isMine: true), react('🙏', 1)],
    );
    b.day(0);
    b.msg(
      '109',
      StudioPeople.hana,
      'Reminder: leave requests for the December holidays close on Friday. @maya yours is still open.',
      8,
      12,
    );
    b.msg(
      '110',
      StudioPeople.priya,
      StudioText.forwarded(
        StudioPeople.priya,
        StudioPeople.hana,
        'Holiday cover: two people on site each day, one of them from Operations.',
      ),
      8,
      30,
      reactions: [react('❤️', 2)],
    );
    b.msg(
      '111',
      me,
      StudioText.files([
        StudioText.picture(5),
      ], 'Walnut sample, the one I like.'),
      8,
      45,
      status: MessageStatus.sent,
    );
    b.unread('3 new messages');
    b.msg(
      '112',
      StudioPeople.daniel,
      StudioText.files([
        StudioText.file(
          'Purchase request PR-2041.pdf',
          '1.2 MB',
          StudioText.pdf,
        ),
        StudioText.file('Site safety brief.docx', '86 KB', StudioText.docx),
      ]),
      9,
      36,
    );
    b.msg(
      '113',
      StudioPeople.sofia,
      'Confirmed for Thursday, 10:00. Hard hats are at reception.',
      9,
      38,
      reactions: [react('❤️', 2), react('👍', 3, isMine: true), react('🙏', 1)],
    );
    b.msg(
      '114',
      StudioPeople.priya,
      '@maya can you send the signed spec to @liam before lunch?',
      9,
      40,
    );
    return b.build();
  }

  @override
  Widget build(BuildContext context) => StudioChat(
    thread: thread(),
    title: StudioPeople.groupTitle,
    avatar: StudioPeople.groupAvatar(),
    status: '6 members',
    typingLabel: '${StudioPeople.liam} is typing',
  );
}
