import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import '../../../data/e2e/e2e_texts.dart';
import '../models/chat_item.dart';
import '../models/chat_names.dart';
import 'bubble_shape.dart';
import 'bubble_shell.dart';
import 'reaction_chips.dart';
import 'stretch_column.dart';
import 'link_preview_card.dart';
import 'message_status_mark.dart';
import 'unreadable_placeholder.dart';

/// One message: sent on the right, received on the left, in the one
/// [ChatBubbleShell] whatever it holds. The time and, on mine, the status mark
/// sit inside the bubble at the bottom end. A run from the same sender is
/// packed and only one bubble of it has the tail ([BubbleTail]); a received
/// name shows above the first bubble of a run in groups and teams.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.item,
    required this.isDirect,
    required this.original,
    required this.onLongPress,
    required this.onRetry,
    required this.reactions,
    required this.onReact,
    required this.attachmentOf,
    required this.people,
    required this.onReviewKey,
    this.onOpenUnreadable,
    this.imagesOf,
    this.isHighlighted = false,
    this.isSaved = false,
    this.isPinned = false,
    this.onOpenOriginal,
    this.onSetUpEncryption,
    this.senderPicture,
    this.onOpenSender,
    this.myNames = const {},
    this.gapAbove,
  });

  /// The Hero tag of a bubble's sender avatar; one per message, so two
  /// bubbles of the same person never share a tag.
  static Object heroTagOf(Message m) => 'sender-avatar-${m.cid ?? m.msgId}';

  final ChatItem item;
  final bool isDirect;

  /// The message this one replies to, when it is cached.
  final Message? original;
  final VoidCallback onLongPress;
  final VoidCallback onRetry;
  final List<Reaction> reactions;
  final void Function(String emoji) onReact;

  /// The picture or file row of an attachment message.
  final Widget Function(AttachmentTag tag) attachmentOf;

  /// Two or more pictures of one message as a grid; null draws each one on
  /// its own with [attachmentOf].
  final Widget Function(List<AttachmentTag> images)? imagesOf;

  /// Whose @tags are drawn as a name; any other tag stays as typed.
  final MentionPeople people;

  /// Flashes the bubble (it was just opened from a reply quote).
  final bool isHighlighted;

  /// Small marks beside the time: a bookmark for a saved message, a pin for a
  /// pinned one.
  final bool isSaved;
  final bool isPinned;

  /// Scrolls to the quoted message; null when the quote has no known id.
  final VoidCallback? onOpenOriginal;

  /// Opens the key review for a sender whose changed key hid the message.
  final VoidCallback onReviewKey;

  /// Opens the sheet that explains a message waiting for a key.
  final VoidCallback? onOpenUnreadable;

  /// Opens the encryption setup from a note that has waited a long time for
  /// it; null where a message never waits for encryption.
  final VoidCallback? onSetUpEncryption;

  /// The sender's picture address in a group; null shows the letter.
  final String? senderPicture;

  /// Opens the sender's photo; tapping the avatar or the name calls it.
  final VoidCallback? onOpenSender;

  /// My username and display name (lower case): the only way to know that the
  /// author named in a forward line is me, as the line carries a name.
  final Set<String> myNames;

  /// The space above the bubble (`ChatGaps`); null keeps the run default.
  final double? gapAbove;

  /// The content column of a bubble. A reply stretches its quote block to the
  /// bubble's inner width ([StretchColumn]); any other message is a plain
  /// column.
  static Widget _column({
    required int? quoteIndex,
    required List<Widget> children,
  }) => quoteIndex == null
      ? Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        )
      : StretchColumn(stretchIndex: quoteIndex, children: children);

  static Color _senderInk(String name) {
    var h = 0;
    for (final u in name.toLowerCase().codeUnits) {
      h = (h * 31 + u) & 0x7fffffff;
    }
    return AppColors.senderInks[h % AppColors.senderInks.length];
  }

  /// Where the time goes for this message: at the end of its text when it has
  /// some, as a chip over a picture with no caption, else on its own line.
  static BubbleFooterPlacement placementOf(Message m) {
    if (m.status == MessageStatus.failed ||
        m.isSetupNeeded ||
        m.isWaitingForEncryption) {
      return BubbleFooterPlacement.below;
    }
    if (m.isEncryptedUnsupported) {
      return !m.isDecrypting && UnreadableReason.of(m.unreadableCode) != null
          ? BubbleFooterPlacement.inline
          : BubbleFooterPlacement.below;
    }
    // The time goes under a link's preview card, never over it.
    if (m.linkPreview != null) return BubbleFooterPlacement.below;
    final forward = ForwardedText.parse(m.text, sender: m.sender);
    final parsed = AttachmentMessage.parse(forward.text);
    if (!parsed.hasFiles || parsed.words.isNotEmpty) {
      return BubbleFooterPlacement.inline;
    }
    if (parsed.files.length == 1 && parsed.files.first.isVoice) {
      return BubbleFooterPlacement.shared;
    }
    return parsed.files.every((f) => f.isImage)
        ? BubbleFooterPlacement.overlay
        : BubbleFooterPlacement.below;
  }

  @override
  Widget build(BuildContext context) {
    final m = item.message!;
    final isMine = m.isMine;
    final isGrouped = item.isGrouped && !isMine;
    // A person in a group: their bubble, quote, cards, links and meta follow
    // their own hue; mine and a direct chat keep the chat's palette.
    final p = isGrouped
        ? ChatPalette.forSender(item.senderName)
        : ChatPalette.of(context);
    final failed = m.status == MessageStatus.failed;
    final isWaiting =
        m.isEncryptedUnsupported &&
        !m.isDecrypting &&
        UnreadableReason.of(m.unreadableCode) != null;
    final footer = BubbleFooterSpec(
      timeLabel:
          '${ChatTime.time(m.ts, is24Hour: MediaQuery.alwaysUse24HourFormatOf(context))}'
          '${m.editedTs == null ? '' : ' • edited'}',
      isPinned: isPinned,
      isSaved: isSaved,
      mark: isMine
          ? MessageStatusMark(
              status: m.isEditPending ? MessageStatus.pending : m.status,
              isDirect: isDirect,
              palette: p,
            )
          : null,
    );
    final linkColor = isMine ? p.onOutgoingAccent : p.accent;
    Widget bubble = ChatBubbleShell(
      isMine: isMine,
      hasTail: BubbleTail.hasTail(item),
      isHighlighted: isHighlighted,
      isWaiting: isWaiting,
      footer: footer,
      placement: placementOf(m),
      onTap: failed
          ? onRetry
          : isWaiting
          ? onOpenUnreadable
          : null,
      onLongPress: onLongPress,
      contentBuilder: (context, reserve) => _column(
        quoteIndex: m.replyTo == null ? null : (item.showName ? 1 : 0),
        children: [
          if (item.showName && isGrouped)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onOpenSender,
                child: Text(
                  item.senderName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label.copyWith(color: p.strong),
                ),
              ),
            )
          else if (item.showName)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
              child: Text(
                ChatNames.senderOf(m),
                style: AppText.label.copyWith(
                  color: isMine ? p.onOutgoing : _senderInk(m.sender),
                ),
              ),
            ),
          if (m.replyTo != null)
            _Quote(
              original: original,
              replyTo: m.replyTo!,
              people: people,
              isMine: isMine,
              onTap: original == null ? null : onOpenOriginal,
            ),
          _Body(
            message: m,
            isMine: isMine,
            reserve: reserve,
            attachmentOf: attachmentOf,
            imagesOf: imagesOf,
            people: people,
            myNames: myNames,
            onReviewKey: onReviewKey,
            onOpenUnreadable: onOpenUnreadable,
          ),
          if (m.linkPreview case final preview? when !m.isEncryptedUnsupported)
            LinkPreviewCard(preview: preview, isMine: isMine),
          if (failed)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xxs),
              child: Text(
                m.isTooOld
                    ? 'Not sent. Too old to confirm. Tap to send again'
                    : m.secureFailure == null
                    ? 'Not sent. Tap to retry'
                    : 'Not sent. ${m.secureFailure}. Tap to retry',
                style: AppText.error.copyWith(
                  color: isMine ? p.onOutgoing : null,
                ),
              ),
            ),
          if (m.isSetupNeeded && onSetUpEncryption != null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onSetUpEncryption,
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xxs),
                child: Text(
                  SelfConversation.setupNeededLine,
                  style: AppText.label.copyWith(color: linkColor),
                ),
              ),
            )
          else if (m.isWaitingForEncryption)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xxs),
              child: Text(
                'Waiting for encryption',
                style: AppText.label.copyWith(color: p.metaFor(isMine: isMine)),
              ),
            ),
        ],
      ),
    );
    if (isGrouped) bubble = ChatPaletteScope(palette: p, child: bubble);
    if (item.isFresh) bubble = _Entrance(child: bubble);
    final chips = Padding(
      padding: EdgeInsetsDirectional.only(
        start: isMine ? 0 : AppSpacing.bubbleTailWidth,
        end: isMine ? AppSpacing.bubbleTailWidth : 0,
      ),
      child: ReactionChips(reactions: reactions, onToggle: onReact),
    );
    return Padding(
      padding: EdgeInsets.only(
        top:
            gapAbove ??
            (item.isFirstOfRun
                ? AppSpacing.bubbleGap
                : AppSpacing.bubbleRunGap),
      ),
      child: Align(
        alignment: isMine
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        child: LayoutBuilder(
          builder: (context, box) => ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: ChatBubbleShell.maxWidthOf(box.maxWidth),
            ),
            child: isGrouped
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SenderGutter(
                        item: item,
                        picture: senderPicture,
                        heroTag: heroTagOf(m),
                        onTap: onOpenSender,
                      ),
                      Flexible(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [bubble, chips],
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: isMine
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    children: [bubble, chips],
                  ),
          ),
        ),
      ),
    );
  }
}

/// The left column of a group bubble: the sender's avatar on the first bubble
/// of a run, an empty space of the same width on the others, so every bubble
/// of the run lines up.
class _SenderGutter extends StatelessWidget {
  const _SenderGutter({
    required this.item,
    required this.picture,
    required this.heroTag,
    required this.onTap,
  });

  final ChatItem item;
  final String? picture;
  final Object heroTag;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const width = AppSpacing.bubbleAvatar + AppSpacing.bubbleAvatarGap;
    if (!item.showName) return const SizedBox(width: width);
    return SizedBox(
      width: width,
      child: Align(
        alignment: Alignment.topLeft,
        child: Semantics(
          button: true,
          label: 'Photo of ${item.senderName}',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: AppAvatarPhotoViewer.hero(
              heroTag,
              AppAvatar(
                name: item.senderName,
                kind: AppAvatarKind.person,
                picture: picture,
                size: AppSpacing.bubbleAvatar,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.message,
    required this.isMine,
    required this.reserve,
    required this.attachmentOf,
    required this.imagesOf,
    required this.people,
    required this.myNames,
    required this.onReviewKey,
    required this.onOpenUnreadable,
  });

  final Message message;
  final bool isMine;

  /// The room for the time at the end of the last line of text, or null.
  final Widget? reserve;
  final Widget Function(AttachmentTag tag) attachmentOf;
  final Widget Function(List<AttachmentTag> images)? imagesOf;
  final MentionPeople people;
  final Set<String> myNames;
  final VoidCallback onReviewKey;
  final VoidCallback? onOpenUnreadable;

  /// A single file is drawn as it always was. Several: the pictures together
  /// as a grid (one picture alone as before), then every other file as its
  /// card, each in the order received.
  List<Widget> _files(List<AttachmentTag> files) {
    if (files.length == 1) return [attachmentOf(files.first)];
    final images = [
      for (final f in files)
        if (f.isImage) f,
    ];
    final others = [
      for (final f in files)
        if (!f.isImage) f,
    ];
    final grid = imagesOf;
    return [
      if (images.length > 1 && grid != null)
        grid(images)
      else
        for (final f in images) _spaced(attachmentOf(f)),
      for (final f in others) _spaced(attachmentOf(f)),
    ];
  }

  Widget _spaced(Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    final textStyle = AppText.chatMessage.copyWith(
      color: p.textFor(isMine: isMine),
    );
    final metaStyle = AppText.chatMessage.copyWith(
      color: p.metaFor(isMine: isMine),
    );
    if (message.isEncryptedUnsupported) {
      if (!message.isDecrypting) {
        if (UnreadableReason.of(message.unreadableCode) != null) {
          return UnreadablePlaceholder(
            onLearnMore: onOpenUnreadable,
            trailing: reserve,
          );
        }
        final text = Text(
          E2eTexts.unreadableFor(message.unreadableCode),
          style: metaStyle,
        );
        return message.unreadableCode == 'key_changed'
            ? GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onReviewKey,
                child: text,
              )
            : text;
      }
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_outline, size: 14, color: p.metaFor(isMine: isMine)),
          const SizedBox(width: AppSpacing.xxs),
          Flexible(child: Text('Decrypting...', style: metaStyle)),
        ],
      );
    }
    final forward = ForwardedText.parse(message.text, sender: message.sender);
    final parsed = AttachmentMessage.parse(forward.text);
    final mention = isMine ? p.onOutgoingAccent : p.accent;
    final body = !parsed.hasFiles
        ? AppMentionText(
            text: forward.text,
            style: textStyle,
            people: people,
            mentionColor: mention,
            mentionMeColor: mention,
            trailing: reserve,
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ..._files(parsed.files),
              if (parsed.words.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xxs),
                  child: AppMentionText(
                    text: parsed.words,
                    style: textStyle,
                    people: people,
                    mentionColor: mention,
                    mentionMeColor: mention,
                    trailing: reserve,
                  ),
                ),
            ],
          );
    if (!forward.isForwarded) return body;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ForwardBanner(
          forwardedBy: ChatNames.forwarderOf(
            message,
            forward.forwardedBy ?? message.sender,
          ),
          originalFrom: forward.originalFrom == null
              ? null
              : ChatNames.authorOf(forward.originalFrom!, myNames),
          isMine: isMine,
        ),
        body,
      ],
    );
  }
}

/// "Forwarded by `name`" above a forwarded message. The web shows only the
/// forwarder; the " • from `author`" part is a small addition of ours, kept
/// here so it is easy to remove. Drawn in the chat's accent (a light accent on
/// my own bubble). No side bar: that belongs to the reply quote.
class ForwardBanner extends StatelessWidget {
  const ForwardBanner({
    super.key,
    required this.forwardedBy,
    required this.originalFrom,
    this.isMine = false,
  });

  final String forwardedBy;
  final String? originalFrom;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    final from = originalFrom;
    final color = isMine ? p.onOutgoingAccent : p.accent;
    final base = AppText.label.copyWith(
      fontSize: AppText.sizeReadable,
      color: color,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.shortcut, size: 14, color: color),
          const SizedBox(width: AppSpacing.xxs),
          Flexible(
            child: Text.rich(
              TextSpan(
                style: base,
                children: [
                  TextSpan(text: 'Forwarded by $forwardedBy'),
                  if (from != null) ...[
                    const TextSpan(text: ' • from '),
                    TextSpan(
                      text: from,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _Quote extends StatelessWidget {
  const _Quote({
    required this.original,
    required this.replyTo,
    required this.people,
    required this.isMine,
    required this.onTap,
  });

  final Message? original;
  final String replyTo;
  final MentionPeople people;
  final bool isMine;
  final VoidCallback? onTap;

  static const _bar = 3.0;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    final o = original;
    final text = o == null ? 'Message #$replyTo' : MessagePreview.quoteLine(o);
    final isVoice =
        o != null &&
        !o.isEncryptedUnsupported &&
        AttachmentMessage.voiceOf(ForwardedText.parse(o.text).text) != null;
    final bar = isMine ? p.onOutgoingAccent : p.accent;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: isMine ? p.outgoingQuoteFill : p.soft,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Stack(
            children: [
              PositionedDirectional(
                start: 0,
                top: 0,
                bottom: 0,
                width: _bar,
                child: ColoredBox(color: bar),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  _bar + AppSpacing.xs,
                  AppSpacing.xxs,
                  AppSpacing.xs,
                  AppSpacing.xxs,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      o == null ? 'Replied message' : ChatNames.senderOf(o),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.label.copyWith(
                        color: isMine ? p.onOutgoing : p.accent,
                      ),
                    ),
                    if (isVoice)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.mic_rounded,
                            size: AppSpacing.voiceBadgeIcon,
                            color: isMine ? p.onOutgoingMeta : p.onSoft,
                          ),
                          const SizedBox(width: AppSpacing.xxs),
                          Flexible(
                            child: Text(
                              text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.caption.copyWith(
                                color: isMine ? p.onOutgoingMeta : p.onSoft,
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      AppMentionText(
                        text: text,
                        style: AppText.caption.copyWith(
                          color: isMine ? p.onOutgoingMeta : p.onSoft,
                        ),
                        people: people,
                        mentionColor: bar,
                        mentionMeColor: bar,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Entrance extends StatelessWidget {
  const _Entrance({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: AppDurations.base,
      curve: AppCurves.out,
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, AppDistances.tab * (1 - t)),
          child: child,
        ),
      ),
    );
  }
}
