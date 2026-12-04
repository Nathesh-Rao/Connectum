import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';

/// The 40 dp square beside a preview: the picture when there is one, else an
/// icon for what the message is. A picture that is not loaded or fails shows
/// the icon, never a broken image.
class PreviewTile extends StatelessWidget {
  const PreviewTile({super.key, required this.preview, this.image});

  final MessagePreview preview;
  final ImageProvider? image;

  static IconData iconOf(MessagePreview p) => switch (p.type) {
    PreviewType.photo => Icons.image_outlined,
    PreviewType.video => Icons.videocam_outlined,
    PreviewType.voice =>
      p.title == VoiceTexts.quoteLabel(null)
          ? Icons.mic_rounded
          : Icons.audiotrack_outlined,
    PreviewType.file => fileIconOf(p.file?.name ?? ''),
    PreviewType.files => Icons.collections_bookmark_outlined,
    PreviewType.link => Icons.link,
    PreviewType.form => Icons.assignment_outlined,
    PreviewType.deleted => Icons.block,
    PreviewType.unreadable => Icons.lock_outline,
    PreviewType.decrypting => Icons.hourglass_empty,
    PreviewType.text => Icons.chat_bubble_outline,
    PreviewType.unknown => Icons.article_outlined,
  };

  static IconData fileIconOf(String name) {
    final dot = name.lastIndexOf('.');
    return switch (dot < 0 ? '' : name.substring(dot + 1).toLowerCase()) {
      'pdf' => Icons.picture_as_pdf_outlined,
      'doc' ||
      'docx' ||
      'odt' ||
      'rtf' ||
      'txt' ||
      'md' => Icons.description_outlined,
      'xls' || 'xlsx' || 'csv' || 'ods' => Icons.table_chart_outlined,
      'ppt' || 'pptx' || 'odp' => Icons.slideshow_outlined,
      'zip' || 'rar' || '7z' || 'tar' || 'gz' => Icons.folder_zip_outlined,
      'jpg' ||
      'jpeg' ||
      'png' ||
      'gif' ||
      'webp' ||
      'heic' => Icons.image_outlined,
      _ => Icons.insert_drive_file_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    final isVideo = preview.type == PreviewType.video;
    final icon = Icon(
      iconOf(preview),
      size: AppSpacing.pinThumb / 2,
      color: p.strong,
    );
    final picture = image;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.xs),
        child: Container(
          width: AppSpacing.pinThumb,
          height: AppSpacing.pinThumb,
          color: p.softStrong,
          child: picture == null
              ? icon
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    Image(
                      image: ResizeImage.resizeIfNeeded(
                        (AppSpacing.pinThumb *
                                MediaQuery.devicePixelRatioOf(context))
                            .round(),
                        null,
                        picture,
                      ),
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => icon,
                    ),
                    if (isVideo)
                      Center(
                        child: Icon(
                          Icons.play_circle_fill,
                          size: AppSpacing.pinThumb / 2,
                          color: p.onOutgoing,
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// The one line (and its small second fact) that says what a message is: a
/// forward carries its icon, a file name is cut in the middle so its ending
/// stays, a form carries its status.
class PreviewLine extends StatelessWidget {
  const PreviewLine({super.key, required this.preview, this.style});

  final MessagePreview preview;
  final TextStyle? style;

  static AppTone toneOf(String status) {
    final s = status.toLowerCase();
    if (s.contains('reject') || s.contains('declin')) return AppTones.red;
    if (s.contains('return') || s.contains('pending') || s.contains('wait')) {
      return AppTones.yellow;
    }
    if (s.contains('approv') || s.contains('complet') || s.contains('clos')) {
      return AppTones.green;
    }
    return AppTones.slate;
  }

  /// The name's start and ending; an over-long ending is not one.
  static (String, String) splitName(String name) {
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || name.length - dot > 8) return (name, '');
    final cut = dot > 4 ? dot - 3 : dot;
    return (name.substring(0, cut), name.substring(cut));
  }

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    final text = (style ?? AppText.chatPreview).copyWith(color: p.onSoft);
    final small = AppText.caption.copyWith(color: p.incomingMeta);
    final detail = preview.detail;
    final isForm = preview.type == PreviewType.form;
    Widget title;
    if (preview.type == PreviewType.file) {
      final (start, end) = splitName(preview.title);
      title = Row(
        mainAxisSize: MainAxisSize.min,
        textDirection: TextDirection.ltr,
        children: [
          Flexible(
            child: Text(
              start,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text,
            ),
          ),
          if (end.isNotEmpty) Text(end, maxLines: 1, style: text),
        ],
      );
    } else {
      title = Text(
        preview.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: text,
      );
    }
    return Semantics(
      label: [
        if (preview.isForwarded) AppTexts.forwardAction,
        preview.title,
        ?detail,
      ].join(', '),
      excludeSemantics: true,
      child: Row(
        children: [
          if (preview.isForwarded) ...[
            Icon(
              Icons.shortcut,
              key: const ValueKey('preview-forwarded'),
              size: AppSpacing.voiceBadgeIcon,
              color: p.incomingMeta,
            ),
            const SizedBox(width: AppSpacing.xxs),
          ],
          Expanded(child: title),
          if (detail != null) ...[
            const SizedBox(width: AppSpacing.xs),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 96),
              child: isForm
                  ? Container(
                      key: const ValueKey('preview-status'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: toneOf(detail).tint,
                        borderRadius: AppRadius.pillAll,
                      ),
                      child: Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption.copyWith(
                          color: toneOf(detail).strong,
                        ),
                      ),
                    )
                  : Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: small,
                    ),
            ),
          ],
        ],
      ),
    );
  }
}
