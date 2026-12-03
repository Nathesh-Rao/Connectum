import 'package:flutter/material.dart';

import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/conversation/conversation.dart';
import 'studio_chat.dart';
import 'studio_people.dart';
import 'studio_thread.dart';

/// Every message state and row kind the other scenes do not show: the start
/// of a thread, a command answer, pending, sent, delivered, read, failed, too
/// old to confirm, decrypting, unreadable after a key change, a slides file.
class ChatStatesScene extends StatelessWidget {
  const ChatStatesScene({super.key});

  static StudioThread thread() {
    const me = StudioPeople.me;
    final b = ThreadBuilder(
      convId: 'dm:priya',
      me: me,
      people: StudioPeople.people,
      isDirect: true,
    );
    b.status(ChatItemKind.start);
    b.day(0);
    b.system(
      'Forms you can open: leave_request, purchase_request, expense_claim',
      refId: 'help',
    );
    b.msg('601', StudioPeople.priya, 'Here is the deck for Thursday.', 8, 40);
    b.msg(
      '602',
      StudioPeople.priya,
      StudioText.files([
        StudioText.file(
          'Harbor Street layout.pptx',
          '3.8 MB',
          'application/vnd.openxmlformats-officedocument.presentationml.presentation',
        ),
      ]),
      8,
      41,
    );
    b.msg('603', me, 'Read.', 8, 50, status: MessageStatus.read);
    b.msg('604', me, 'Delivered.', 8, 51, status: MessageStatus.delivered);
    b.msg('605', me, 'Sent.', 8, 52, status: MessageStatus.sent);
    b.msg('606', me, 'Waiting to send.', 8, 53, status: MessageStatus.pending);
    b.msg('607', me, 'Could not be sent.', 8, 54, status: MessageStatus.failed);
    b.msg(
      '608',
      me,
      'Too old to confirm.',
      8,
      55,
      status: MessageStatus.failed,
      failReason: SelfConversation.tooOld,
    );
    b.msg(
      '609',
      StudioPeople.priya,
      'secret',
      9,
      10,
      isEncrypted: true,
      decryptState: 'pending',
    );
    b.msg(
      '610',
      StudioPeople.priya,
      'secret',
      9,
      12,
      isEncrypted: true,
      decryptState: 'failed',
      unreadableCode: 'key_changed',
    );
    return b.build();
  }

  @override
  Widget build(BuildContext context) => StudioChat(
    thread: thread(),
    title: StudioPeople.priya,
    avatar: StudioPeople.personAvatar(StudioPeople.priya),
    status: 'Active now',
  );
}
