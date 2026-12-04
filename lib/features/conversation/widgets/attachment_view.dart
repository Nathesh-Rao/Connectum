import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import '../../../data/device_save/device_save_texts.dart';
import '../conversation_controller.dart';
import '../models/document_info.dart';
import '../voice/voice_bubble.dart';
import 'document_card.dart';

/// What an `[ATTACHMENT]` message shows: a rounded picture that opens full
/// screen, or (for anything else) a document card that downloads and opens.
class AttachmentView extends StatelessWidget {
  const AttachmentView({
    super.key,
    required this.tag,
    required this.controller,
    this.isMine = false,
    this.sender = '',
  });

  final AttachmentTag tag;
  final ConversationController controller;

  /// A file I sent: it counts as on the phone, so its card has no download.
  final bool isMine;

  /// Who sent it, as a voice message tells a screen reader.
  final String sender;

  @override
  Widget build(BuildContext context) {
    if (tag.isImage) return _Picture(tag: tag, controller: controller);
    final player = controller.voicePlayer;
    if (tag.isVoice && player != null) {
      return VoiceBubble(
        player: player,
        item: controller.voiceItemOf(tag, isMine: isMine),
        isMine: isMine,
        sender: sender,
      );
    }
    return _Document(tag: tag, controller: controller, isMine: isMine);
  }
}

class _Picture extends StatelessWidget {
  const _Picture({required this.tag, required this.controller});

  final AttachmentTag tag;
  final ConversationController controller;

  static const _decodeWidth = 2 * AppSpacing.attachmentWidth;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Obx(() {
      final retries = c.imageRetries[tag.url] ?? 0;
      final provider = c.imageOf(tag);
      final isLoading = c.isImageLoading(tag);
      final error = _PictureError(
        message: c.imageProblem(tag),
        onRetry: () => c.retryImage(tag),
      );
      return GestureDetector(
        onTap: provider == null
            ? null
            : () {
                c.viewedImage(tag);
                final saver = c.saver;
                final source = c.saveSourceOf(tag);
                AttachmentViewer.show(
                  context,
                  provider,
                  action: saver == null || source == null
                      ? null
                      : AppSaveButton(service: saver, source: source),
                );
              },
        child: LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth.isFinite
                ? (box.maxWidth < AppSpacing.attachmentWidth
                      ? box.maxWidth
                      : AppSpacing.attachmentWidth)
                : AppSpacing.attachmentWidth;
            return ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.chatBubbleInner),
              child: SizedBox(
                width: width,
                height:
                    width *
                    AppSpacing.attachmentHeight /
                    AppSpacing.attachmentWidth,
                child: ColoredBox(
                  color: AppColors.fill,
                  child: isLoading
                      ? const Center(
                          child: AppSpinner(
                            size: AppSpinnerSize.lg,
                            isStandalone: true,
                          ),
                        )
                      : provider == null
                      ? error
                      : Image(
                          key: ValueKey('${tag.url}#$retries'),
                          image: ResizeImage(
                            provider,
                            width: _decodeWidth.toInt(),
                          ),
                          fit: BoxFit.cover,
                          frameBuilder: (context, child, frame, isSync) =>
                              AnimatedOpacity(
                                opacity: isSync || frame != null ? 1 : 0,
                                duration: AppDurations.base,
                                curve: AppCurves.out,
                                child: child,
                              ),
                          errorBuilder: (context, _, _) => error,
                        ),
                ),
              ),
            );
          },
        ),
      );
    });
  }
}

class _PictureError extends StatelessWidget {
  const _PictureError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const Icon(Icons.broken_image_outlined, size: 28, color: AppColors.muted),
      const SizedBox(height: AppSpacing.xxs),
      Text(message, textAlign: TextAlign.center, style: AppText.caption),
      AppButton.text(label: 'Retry', onPressed: onRetry),
    ],
  );
}

class _Document extends StatelessWidget {
  const _Document({
    required this.tag,
    required this.controller,
    required this.isMine,
  });

  final AttachmentTag tag;
  final ConversationController controller;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Obx(() {
      final download = c.downloads[tag.url];
      return DocumentCard(
        tag: tag,
        state: DocumentButtonState.of(
          isSaved: c.isSaved(tag) || isMine,
          download: download,
        ),
        progress: download?.progress.value ?? 0,
        error: download?.error.value,
        onDownload: () => c.downloadFile(tag),
        onOpen: () => c.openFile(tag),
        onCancel: () => c.cancelDownload(tag),
        onShare: () => _fileMenu(context),
        isMine: isMine,
      );
    });
  }

  /// A long press on the card: share it or save it. Share at once where
  /// saving is not set up.
  void _fileMenu(BuildContext context) {
    final c = controller;
    final saver = c.saver;
    final source = c.saveSourceOf(tag);
    if (saver == null || source == null) {
      fireAndLog('attachment_view', () => c.shareFile(tag));
      return;
    }
    AppBottomSheet.show<void>(
      context,
      title: tag.name,
      child: Builder(
        builder: (sheet) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppListRow(
              title: DeviceSaveTexts.save,
              leading: const Icon(Icons.download_rounded, color: AppColors.ink),
              onTap: () {
                Navigator.of(sheet).pop();
                fireAndLog(
                  'attachment_view',
                  () => AppDeviceSave.run(saver, source, showsProgress: true),
                );
              },
            ),
            AppListRow(
              title: DeviceSaveTexts.share,
              leading: const Icon(Icons.share_outlined, color: AppColors.ink),
              onTap: () {
                Navigator.of(sheet).pop();
                fireAndLog('attachment_view', () => c.shareFile(tag));
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// A picture on its own full-screen page: pinch to zoom, close at the top.
class AttachmentViewer extends StatelessWidget {
  const AttachmentViewer({super.key, required this.provider, this.action});

  final ImageProvider provider;

  /// The button beside Close ("Save to device").
  final Widget? action;

  static Future<void> show(
    BuildContext context,
    ImageProvider provider, {
    Widget? action,
  }) => showGeneralDialog<void>(
    context: context,
    barrierLabel: 'Photo',
    barrierColor: AppColors.scrim,
    transitionDuration: AppDurations.base,
    pageBuilder: (context, _, _) =>
        AttachmentViewer(provider: provider, action: action),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: AppCurves.out),
      child: child,
    ),
  );

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.scrim,
    child: Stack(
      children: [
        Positioned.fill(
          child: InteractiveViewer(
            minScale: 1,
            maxScale: 5,
            child: Center(
              child: Image(
                image: provider,
                fit: BoxFit.contain,
                loadingBuilder: (context, child, progress) => progress == null
                    ? child
                    : const Center(
                        child: AppSpinner(
                          size: AppSpinnerSize.lg,
                          isStandalone: true,
                        ),
                      ),
                errorBuilder: (context, _, _) => const Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    size: 40,
                    color: AppColors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.topRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ?action,
                Semantics(
                  button: true,
                  label: 'Close',
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(context).pop(),
                    child: const SizedBox(
                      width: AppSpacing.iconButton,
                      height: AppSpacing.iconButton,
                      child: Icon(Icons.close, color: AppColors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
