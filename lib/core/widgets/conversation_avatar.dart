import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import '../../data/profile/presence.dart';
import 'app_avatar.dart';

/// What the avatar of a conversation is drawn from. One rule for the chat
/// list, the conversation header and the info page, so they cannot drift.
class ConversationAvatarSpec {
  const ConversationAvatarSpec(this.name, this.kind);

  /// The palette seed and the letter: the conversation's title.
  final String name;
  final AppAvatarKind kind;

  static ConversationAvatarSpec of(Conversation c) {
    if (c.kind == 'dm') {
      return ConversationAvatarSpec(c.title, AppAvatarKind.person);
    }
    final groupName = ChatThread.groupName(c.convId);
    final isRecord = groupName != null && ChatThread.isRecordName(groupName);
    final isCare = groupName != null && ChatThread.careUser(groupName) != null;
    // A care thread is a person's: their name when the title has one.
    final hasPersonName = isCare && c.title.isNotEmpty && c.title != groupName;
    return ConversationAvatarSpec(
      c.title,
      hasPersonName
          ? AppAvatarKind.person
          : isRecord
          ? AppAvatarKind.ticket
          : AppAvatarKind.group,
    );
  }
}

/// The avatar of [c], the same in every place that shows one.
AppAvatar conversationAvatarFor(
  Conversation c, {
  double size = AppSpacing.avatar,
  AppPresenceDot presence = AppPresenceDot.none,
  Presence? mood,
  String? learned,
}) {
  final spec = ConversationAvatarSpec.of(c);
  return AppAvatar(
    name: spec.name,
    kind: spec.kind,
    // [learned] is the person's picture as last heard of, for a chat whose
    // stored row has none yet.
    picture: c.kind == 'dm' ? c.avatar ?? learned : null,
    size: size,
    presence: presence,
    mood: mood,
  );
}

/// The colours of the chat of [c]: derived from the same name the avatar is
/// drawn from, so the chat screen always matches the chat list.
ChatPalette chatPaletteFor(Conversation c) =>
    ChatPalette.forName(ConversationAvatarSpec.of(c).name);
