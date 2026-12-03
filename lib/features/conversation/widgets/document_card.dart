import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import '../models/document_info.dart';

/// A non-image attachment: a file-type tile, the name, "PDF · 2.4 MB" and one
/// action button (download, progress with cancel, open, retry). Drawn only
/// from what it is given, so the debug page can show every state. Same width
/// and corner as the picture; a white card reads on both bubbles.
class DocumentCard extends StatelessWidget {
  const DocumentCard({
    super.key,
    required this.tag,
    required this.state,
    required this.onDownload,
    required this.onOpen,
    required this.onCancel,
    required this.onShare,
    this.progress = 0,
    this.error,
    this.isMine = false,
  });

  final AttachmentTag tag;
  final DocumentButtonState state;

  /// 0 to 1; 0 while the length is unknown.
  final double progress;
  final String? error;

  /// Drawn inside my own (strong colour) bubble: a lighter translucent
  /// surface with light text. In a received bubble it is a soft tint of the
  /// chat's accent.
  final bool isMine;
  final VoidCallback onDownload;
  final VoidCallback onOpen;
  final VoidCallback onCancel;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    final nameColor = isMine ? p.onOutgoing : p.onIncoming;
    final detailColor = isMine ? p.onOutgoingMeta : p.onSoft;
    final info = DocumentInfo.of(tag);
    final isFailed = state == DocumentButtonState.failed;
    final isBusy = state == DocumentButtonState.downloading;
    final detail = isFailed
        ? error ?? "Couldn't download. Tap to retry"
        : isBusy
        ? tag.isEncrypted
              ? 'Decrypting attachment…'
              : 'Downloading…'
        : info.details;
    final label = switch (state) {
      DocumentButtonState.idle => 'Download ${info.name}',
      DocumentButtonState.downloading => 'Downloading ${info.name}, cancel',
      DocumentButtonState.done => 'Open ${info.name}',
      DocumentButtonState.failed => 'Retry download of ${info.name}',
    };
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: switch (state) {
        DocumentButtonState.idle || DocumentButtonState.failed => onDownload,
        DocumentButtonState.downloading => onCancel,
        DocumentButtonState.done => onOpen,
      },
      onLongPress: onShare,
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Share or save'): onShare,
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: switch (state) {
          DocumentButtonState.idle || DocumentButtonState.failed => onDownload,
          DocumentButtonState.downloading => null,
          DocumentButtonState.done => onOpen,
        },
        onLongPress: onShare,
        child: LayoutBuilder(
          builder: (context, box) => Container(
            width:
                box.maxWidth.isFinite &&
                    box.maxWidth < AppSpacing.attachmentWidth
                ? box.maxWidth
                : AppSpacing.attachmentWidth,
            padding: const EdgeInsets.all(AppSpacing.xs),
            decoration: BoxDecoration(
              color: p.innerFor(isMine: isMine),
              borderRadius: BorderRadius.circular(kBubbleInnerRadius),
            ),
            child: Row(
              children: [
                _TypeTile(info: info, isMine: isMine),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        info.shortName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.readableStrong.copyWith(
                          color: nameColor,
                        ),
                      ),
                      Text(
                        detail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption.copyWith(
                          color: isFailed && !isMine
                              ? AppColors.error
                              : detailColor,
                        ),
                      ),
                    ],
                  ),
                ),
                if (state != DocumentButtonState.done)
                  _ActionButton(
                    state: state,
                    progress: progress,
                    onCancel: onCancel,
                    isMine: isMine,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TypeTile extends StatelessWidget {
  const _TypeTile({required this.info, required this.isMine});

  final DocumentInfo info;
  final bool isMine;

  /// Every file type looks the same in a bubble: a translucent tone of the
  /// bubble's text colour, the extension label in that text colour. The
  /// per-type colours stay on the other screens.
  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    return Container(
      key: const ValueKey('file-tile'),
      width: AppSpacing.documentTile,
      height: AppSpacing.documentTile,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.fileTileFor(isMine: isMine),
        borderRadius: BorderRadius.circular(kBubbleInnerRadius),
      ),
      child: Text(
        info.tileLabel,
        maxLines: 1,
        style: AppText.label.copyWith(
          color: p.textFor(isMine: isMine),
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.state,
    required this.progress,
    required this.onCancel,
    required this.isMine,
  });

  final DocumentButtonState state;
  final double progress;
  final VoidCallback onCancel;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    final fill = isMine ? p.onOutgoing : p.accent;
    final glyph = isMine ? p.outgoing : p.onAccent;
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: AppSpacing.documentAction,
        minHeight: AppSpacing.documentAction,
      ),
      child: Center(
        child: AnimatedSwitcher(
          duration: AppDurations.fast,
          switchInCurve: AppCurves.out,
          child: KeyedSubtree(
            key: ValueKey(state),
            child: switch (state) {
              DocumentButtonState.idle => _Round(
                color: fill,
                child: Icon(
                  Icons.file_download_outlined,
                  size: 22,
                  color: glyph,
                ),
              ),
              DocumentButtonState.downloading => _Ring(
                progress: progress,
                onCancel: onCancel,
                color: isMine ? p.onOutgoing : p.accent,
                track: isMine ? p.onOutgoingSoft : p.surface,
                ink: isMine ? p.onOutgoing : p.accent,
              ),
              DocumentButtonState.done => const SizedBox.shrink(),
              DocumentButtonState.failed => _Round(
                color: isMine ? p.onOutgoing : AppColors.white,
                borderColor: isMine ? null : AppColors.error,
                child: Icon(
                  Icons.refresh,
                  size: 22,
                  color: isMine ? p.outgoing : AppColors.error,
                ),
              ),
            },
          ),
        ),
      ),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round({required this.color, required this.child, this.borderColor});

  final Color color;
  final Color? borderColor;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: AppSpacing.documentButton,
    height: AppSpacing.documentButton,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color,
      border: borderColor == null
          ? null
          : Border.all(color: borderColor!, width: 1.5),
    ),
    child: child,
  );
}

/// The progress ring with the percentage in it, or a cross while the length
/// is unknown. A tap cancels.
class _Ring extends StatelessWidget {
  const _Ring({
    required this.progress,
    required this.onCancel,
    required this.color,
    required this.track,
    required this.ink,
  });

  final double progress;
  final VoidCallback onCancel;
  final Color color;
  final Color track;
  final Color ink;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onCancel,
    child: SizedBox(
      width: AppSpacing.documentButton,
      height: AppSpacing.documentButton,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: progress > 0 ? progress : null,
              strokeWidth: 3,
              color: color,
              backgroundColor: track,
            ),
          ),
          progress > 0
              ? Text(
                  '${(progress * 100).round()}%',
                  style: AppText.label.copyWith(color: ink),
                )
              : Icon(Icons.close, size: 16, color: ink),
        ],
      ),
    ),
  );
}
