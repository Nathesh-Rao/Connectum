import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import '../models/chat_names.dart';
import '../models/document_info.dart';

/// The card at the top of the composer surface while a message is quoted: an
/// accent bar in the sender's avatar colour, the sender (semi-bold), the
/// quoted line on up to two lines, a small picture when the quoted message
/// has one, and a close. [quote] is the short line the quote shows ("Photo",
/// "3 attachments", the words).
class ComposerReplyCard extends StatelessWidget {
  const ComposerReplyCard({
    super.key,
    required this.message,
    required this.quote,
    required this.onClose,
    this.people,
    this.thumbnail,
    this.closeLabel = 'Cancel reply',
  });

  final Message message;
  final String quote;
  final VoidCallback onClose;
  final MentionPeople? people;

  /// The quoted message's first picture, when it has one and it is ready.
  final ImageProvider? thumbnail;
  final String closeLabel;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    final accent = p.accent;
    final people = this.people;
    final picture = thumbnail;
    return _CardFrame(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.soft,
          borderRadius: const BorderRadius.all(Radius.circular(AppRadius.md)),
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.all(Radius.circular(AppRadius.md)),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ColoredBox(
                  color: accent,
                  child: const SizedBox(width: AppSpacing.replyBar),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.sm,
                      AppSpacing.xs,
                      AppSpacing.xxs,
                      AppSpacing.xs,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          ChatNames.senderOf(message),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.label.copyWith(color: accent),
                        ),
                        if (AttachmentMessage.voiceOf(
                              ForwardedText.parse(message.text).text,
                            ) !=
                            null)
                          Row(
                            children: [
                              const Icon(
                                Icons.mic_rounded,
                                size: AppSpacing.voiceBadgeIcon,
                                color: AppColors.muted,
                              ),
                              const SizedBox(width: AppSpacing.xxs),
                              Expanded(
                                child: Text(
                                  quote,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.caption,
                                ),
                              ),
                            ],
                          )
                        else if (people == null)
                          Text(
                            quote,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.caption,
                          )
                        else
                          AppMentionText(
                            text: quote,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.caption,
                            people: people,
                          ),
                      ],
                    ),
                  ),
                ),
                if (picture != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.xs,
                    ),
                    child: ClipRRect(
                      key: const ValueKey('reply-thumbnail'),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      child: SizedBox(
                        width: AppSpacing.trayThumb,
                        height: AppSpacing.trayThumb,
                        child: Image(
                          image: ResizeImage(
                            picture,
                            width: AppSpacing.trayDecodeWidth.toInt(),
                          ),
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          errorBuilder: (context, _, _) =>
                              const ColoredBox(color: AppColors.fill),
                        ),
                      ),
                    ),
                  ),
                _CloseButton(label: closeLabel, onTap: onClose),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The card while the words of a message are edited: a pencil in a tonal
/// circle, [label], the original words on up to two lines, and, for a message
/// with files, a read-only row of small file chips. An edit never changes the
/// files; the card has no remove on them.
class ComposerEditCard extends StatelessWidget {
  const ComposerEditCard({
    super.key,
    required this.words,
    required this.onClose,
    this.label = 'Edit message',
    this.files = const [],
    this.closeLabel = 'Cancel edit',
  });

  final String words;
  final String label;
  final List<AttachmentTag> files;
  final VoidCallback onClose;
  final String closeLabel;

  static const filesNote = 'Files stay as sent';

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    return _CardFrame(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.soft,
          borderRadius: const BorderRadius.all(Radius.circular(AppRadius.md)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xs,
            AppSpacing.xs,
            0,
            AppSpacing.xs,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: AppSpacing.xxl,
                height: AppSpacing.xxl,
                decoration: TonalAccent.circle(p.accent),
                child: Icon(Icons.edit_outlined, size: 16, color: p.accent),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.label.copyWith(color: p.accent),
                    ),
                    if (words.isNotEmpty)
                      Text(
                        words,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption,
                      ),
                    if (files.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xxs),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final f in files) ...[
                              _MiniFileChip(tag: f),
                              const SizedBox(width: AppSpacing.xxs),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      const Text(filesNote, style: AppText.caption),
                    ],
                  ],
                ),
              ),
              _CloseButton(label: closeLabel, onTap: onClose),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardFrame extends StatelessWidget {
  const _CardFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.xs,
      AppSpacing.xs,
      AppSpacing.xs,
      0,
    ),
    child: child,
  );
}

class _MiniFileChip extends StatelessWidget {
  const _MiniFileChip({required this.tag});

  final AttachmentTag tag;

  @override
  Widget build(BuildContext context) {
    final kind = DocumentKind.of(tag.name, tag.type);
    final palette = kind.palette;
    final name = tag.isImage
        ? (tag.name.isEmpty ? 'Photo' : tag.name)
        : (tag.name.isEmpty ? 'File' : tag.name);
    return Container(
      constraints: const BoxConstraints(maxWidth: 150),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: tag.isImage ? AppColors.white : palette.background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(
          color: tag.isImage ? AppColors.cardLine : palette.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            tag.isImage
                ? Icons.image_outlined
                : Icons.insert_drive_file_outlined,
            size: 14,
            color: tag.isImage ? AppColors.cardMuted : palette.foreground,
          ),
          const SizedBox(width: AppSpacing.xxs),
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption.copyWith(
                color: tag.isImage ? AppColors.cardMuted : palette.foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: const SizedBox(
        width: AppSpacing.composerButton,
        height: AppSpacing.composerButton,
        child: Icon(Icons.close, size: 18, color: AppColors.muted),
      ),
    ),
  );
}
