import 'package:flutter/widgets.dart';

import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/profile/presence.dart';
import 'package:connectum/core/utils/utils.dart';

/// The fictional team of the sample chats. Names are made up; nobody here is
/// a real person and nothing is a real brand.
class StudioPeople {
  StudioPeople._();

  static const me = 'Maya Chen';
  static const priya = 'Priya Nair';
  static const daniel = 'Daniel Okoye';
  static const sofia = 'Sofia Marin';
  static const liam = 'Liam Brooks';
  static const hana = 'Hana Sato';

  static const people = MentionPeople(
    me: 'maya',
    names: {
      'maya': me,
      'priya': priya,
      'daniel': daniel,
      'sofia': sofia,
      'liam': liam,
      'hana': hana,
    },
  );

  static const groupTitle = 'Operations Team';

  /// The group's avatar, drawn by the same helper as the chat list.
  static Widget groupAvatar() => conversationAvatarFor(
    const Conversation(
      convId: 'group:operations-team',
      kind: 'group',
      title: groupTitle,
    ),
  );

  /// A person's avatar with the online dot and the "available" ring.
  static Widget personAvatar(String name) => conversationAvatarFor(
    Conversation(convId: 'dm:${name.toLowerCase()}', kind: 'dm', title: name),
    presence: AppPresenceDot.online,
    mood: Presence.available,
  );
}
