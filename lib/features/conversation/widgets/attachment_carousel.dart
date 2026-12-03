import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import '../conversation_controller.dart';
import '../models/document_info.dart';
import 'attach_sheet.dart';
import 'attachment_view.dart';

/// The files picked for the message, as cards in a horizontal scroll inside
/// the composer surface: a header ("3 files · 12.4 MB" and Clear all), a card
/// for each file with its state (waiting, uploading with a ring, ready, or
/// failed with its reason; a tap on a failed card retries), a remove button on
/// each card, and a "+" card at the end that opens the attach sheet. A long
/// press picks a card up to move it: the order is the order of the tags in the
/// message. Both remove and add are off while the files are on their way.
class AttachmentCarousel extends StatelessWidget {
  const AttachmentCarousel({super.key, required this.controller});

  final ConversationController controller;

  static const gap = AppSpacing.xs;
  static const listPadding = AppSpacing.sm;
  static const cardTop = AppSpacing.xs;
  static const reasonHeight = 20.0;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Obx(
      () => AttachmentTrayView(
        items: c.tray.items.toList(),
        isLocked: c.tray.isSending,
        isFull: c.tray.isFull,
        totalBytes: c.tray.totalBytes,
        onClear: c.clearTray,
        onMove: c.moveInTray,
        onAddMore: () {
          if (c.tapAddMore()) AttachSheet.show(context, c);
        },
        onRemove: c.removeFromTray,
        onRetry: c.retryTray,
        onEdit: c.editPhoto,
      ),
    );
  }
}

/// The tray drawn from what it is given: the staged cards in a horizontal
/// scroll with the count line above. The conversation feeds it from its
/// controller; the screenshot studio feeds it fixed files.
class AttachmentTrayView extends StatefulWidget {
  const AttachmentTrayView({
    super.key,
    required this.items,
    required this.isLocked,
    required this.isFull,
    required this.totalBytes,
    required this.onClear,
    required this.onMove,
    required this.onAddMore,
    required this.onRemove,
    required this.onRetry,
    required this.onEdit,
  });

  final List<PendingUpload> items;
  final RxBool isLocked;
  final bool isFull;
  final int totalBytes;
  final VoidCallback onClear;
  final void Function(int from, int to) onMove;
  final VoidCallback onAddMore;
  final void Function(PendingUpload upload) onRemove;
  final VoidCallback onRetry;
  final void Function(PendingUpload upload) onEdit;

  @override
  State<AttachmentTrayView> createState() => _AttachmentTrayViewState();
}

class _AttachmentTrayViewState extends State<AttachmentTrayView> {
  final _scroll = ScrollController();
  int? _count;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _followNewest(int count, bool isReduced) {
    final grew = _count != null && count > _count!;
    _count = count;
    if (!grew) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      if (isReduced) {
        _scroll.jumpTo(end);
      } else {
        _scroll.animateTo(
          end,
          duration: AppDurations.smartControls,
          curve: AppCurves.out,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isReduced = MediaQuery.disableAnimationsOf(context);
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();
    _followNewest(items.length, isReduced);
    final isFull = widget.isFull;
    final hasReason = items.any((u) => u.isFailed.value);
    final height =
        AttachmentCarousel.cardTop +
        AppSpacing.trayImage +
        (hasReason ? AttachmentCarousel.reasonHeight : 0);
    return Obx(() {
      final isLocked = widget.isLocked.value;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(
            count: items.length,
            bytes: widget.totalBytes,
            canClear: items.length > 1 && !isLocked,
            onClear: widget.onClear,
          ),
          SizedBox(
            height: height,
            child: _Faded(
              child: ReorderableListView.builder(
                scrollController: _scroll,
                scrollDirection: Axis.horizontal,
                buildDefaultDragHandles: false,
                padding: const EdgeInsets.symmetric(
                  horizontal: AttachmentCarousel.listPadding,
                ),
                itemCount: items.length,
                proxyDecorator: (child, _, _) =>
                    Material(color: Colors.transparent, child: child),
                onReorder: (from, to) {
                  widget.onMove(from, to > from ? to - 1 : to);
                },
                footer: _AddCard(
                  isDisabled: isLocked || isFull,
                  onTap: widget.onAddMore,
                ),
                itemBuilder: (context, i) {
                  final upload = items[i];
                  return ReorderableDelayedDragStartListener(
                    key: ValueKey(upload.id),
                    index: i,
                    enabled: !isLocked && items.length > 1,
                    child: TrayCard(
                      upload: upload,
                      isLocked: widget.isLocked,
                      onRemove: () => widget.onRemove(upload),
                      onRetry: widget.onRetry,
                      onEdit: () => widget.onEdit(upload),
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
      );
    });
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.count,
    required this.bytes,
    required this.canClear,
    required this.onClear,
  });

  final int count;
  final int bytes;
  final bool canClear;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.sm,
      AppSpacing.xs,
      AppSpacing.xxs,
      0,
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 32),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$count ${count == 1 ? 'file' : 'files'} · ${AttachmentTag.sizeText(bytes)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.label,
            ),
          ),
          if (count > 1)
            Semantics(
              button: true,
              enabled: canClear,
              label: 'Clear all',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: canClear ? onClear : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: AppSpacing.xs,
                  ),
                  child: Text(
                    'Clear all',
                    style: AppText.label.copyWith(
                      color: canClear
                          ? AppColors.primaryStrong
                          : AppColors.disabledInk,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// A soft fade at the left and right edge of the scroll.
class _Faded extends StatelessWidget {
  const _Faded({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final edge = box.maxWidth.isFinite && box.maxWidth > 0
          ? (AppSpacing.sm / box.maxWidth).clamp(0.0, 0.2)
          : 0.0;
      return ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => LinearGradient(
          colors: const [
            Colors.transparent,
            AppColors.white,
            AppColors.white,
            Colors.transparent,
          ],
          stops: [0, edge, 1 - edge, 1],
        ).createShader(rect),
        child: child,
      );
    },
  );
}

/// One staged file. Stateful only for its coming and going: it grows in with a
/// scale and fade and shrinks out when removed, then asks for the removal.
class TrayCard extends StatefulWidget {
  const TrayCard({
    super.key,
    required this.upload,
    required this.isLocked,
    required this.onRemove,
    required this.onRetry,
    required this.onEdit,
  });

  final PendingUpload upload;

  /// True while the files are on their way: nothing is removed or retried.
  final RxBool isLocked;
  final VoidCallback onRemove;
  final VoidCallback onRetry;

  /// A tap on a photo: opens the photo editor.
  final VoidCallback onEdit;

  @override
  State<TrayCard> createState() => _TrayCardState();
}

class _TrayCardState extends State<TrayCard> {
  bool _isLeaving = false;

  Future<void> _remove(Duration duration) async {
    if (_isLeaving || widget.isLocked.value) return;
    if (duration == Duration.zero) {
      widget.onRemove();
      return;
    }
    setState(() => _isLeaving = true);
    await Future<void>.delayed(duration);
    if (mounted) widget.onRemove();
  }

  @override
  Widget build(BuildContext context) {
    final isReduced = MediaQuery.disableAnimationsOf(context);
    final duration = isReduced ? Duration.zero : AppDurations.fast;
    final upload = widget.upload;
    final file = upload.file;
    final content = Padding(
      padding: const EdgeInsets.only(
        top: AttachmentCarousel.cardTop,
        right: AttachmentCarousel.gap,
      ),
      child: SizedBox(
        width: file.isImage ? AppSpacing.trayImage : AppSpacing.trayFileWidth,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            _Body(
              upload: upload,
              isLocked: widget.isLocked,
              onRetry: widget.onRetry,
              onRemove: () => _remove(duration),
              onEdit: widget.onEdit,
            ),
            Positioned(
              top: 0,
              right: 0,
              child: ExcludeSemantics(
                child: _RemoveButton(
                  upload: upload,
                  isLocked: widget.isLocked,
                  onTap: () => _remove(duration),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    // Reduced motion: no animation widget at all.
    if (isReduced) return content;
    return AnimatedSize(
      duration: duration,
      curve: AppCurves.out,
      alignment: Alignment.centerLeft,
      child: _isLeaving
          ? const SizedBox(width: 0, height: AppSpacing.trayImage)
          : TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: duration,
              curve: AppCurves.out,
              builder: (context, t, child) => Opacity(
                opacity: t,
                child: Transform.scale(scale: 0.85 + 0.15 * t, child: child),
              ),
              child: content,
            ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.upload,
    required this.isLocked,
    required this.onRetry,
    required this.onRemove,
    required this.onEdit,
  });

  final PendingUpload upload;
  final RxBool isLocked;
  final VoidCallback onRetry;
  final VoidCallback onRemove;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final file = upload.file;
      final isFailed = upload.isFailed.value;
      final canRetry = isFailed && upload.canRetry.value && !isLocked.value;
      final canEdit =
          file.isImage && !isLocked.value && !upload.isUploading.value;
      final label = canRetry
          ? 'Retry ${file.name}'
          : canEdit
          ? 'Edit photo ${file.name}'
          : file.isImage
          ? 'Open photo ${file.name}'
          : file.name;
      return Semantics(
        button: canRetry || file.isImage,
        label: label,
        excludeSemantics: true,
        // The list merges a card into one node, so its remove button is a
        // custom action there (the round button is hidden from the reader).
        customSemanticsActions: {
          if (!isLocked.value)
            CustomSemanticsAction(label: 'Remove ${file.name}'): onRemove,
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: canRetry
              ? onRetry
              : canEdit
              ? onEdit
              : file.isImage
              ? () => AttachmentViewer.show(context, FileImage(File(file.path)))
              : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Face(upload: upload, canRetry: canRetry),
              if (isFailed)
                SizedBox(
                  height: AttachmentCarousel.reasonHeight,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      upload.error.value ?? 'Could not be uploaded',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    });
  }
}

/// The card itself: the picture or the file tile, and over it the state.
/// Read inside an `Obx`, so it follows the upload.
class _Face extends StatelessWidget {
  const _Face({required this.upload, required this.canRetry});

  final PendingUpload upload;
  final bool canRetry;

  @override
  Widget build(BuildContext context) => Obx(() {
    final file = upload.file;
    final isFailed = upload.isFailed.value;
    final isUploading = upload.isUploading.value;
    final isReady = upload.isReady.value;
    return Container(
      width: file.isImage ? AppSpacing.trayImage : AppSpacing.trayFileWidth,
      height: AppSpacing.trayImage,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: isFailed ? AppColors.error.withValues(alpha: 0.06) : null,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: isFailed
            ? TonalAccent.border(AppColors.error)
            : Border.all(color: AppColors.cardLine),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          file.isImage ? _Thumbnail(path: file.path) : _FileFace(file: file),
          if (upload.isEdited)
            const Positioned(
              left: AppSpacing.xxs,
              top: AppSpacing.xxs,
              child: _EditedBadge(),
            ),
          if (isUploading) _Progress(progress: upload.progress.value),
          if (isReady && !isUploading)
            const Positioned(
              left: AppSpacing.xxs,
              bottom: AppSpacing.xxs,
              child: _Badge(
                color: AppColors.yesDot,
                icon: Icons.check,
                iconColor: AppColors.white,
              ),
            ),
          if (isFailed && canRetry)
            const Positioned(
              right: AppSpacing.xxs,
              bottom: AppSpacing.xxs,
              child: _Badge(
                color: AppColors.white,
                icon: Icons.refresh,
                iconColor: AppColors.error,
              ),
            ),
        ],
      ),
    );
  });
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) => Image(
    image: ResizeImage(
      FileImage(File(path)),
      width: AppSpacing.trayDecodeWidth.toInt(),
    ),
    fit: BoxFit.cover,
    gaplessPlayback: true,
    errorBuilder: (context, _, _) => const ColoredBox(
      color: AppColors.fill,
      child: Icon(Icons.broken_image_outlined, color: AppColors.cardMuted),
    ),
  );
}

class _FileFace extends StatelessWidget {
  const _FileFace({required this.file});

  final PickedAttachment file;

  @override
  Widget build(BuildContext context) {
    final info = DocumentInfo.of(
      AttachmentTag(
        kind: file.kind,
        name: file.name,
        size: AttachmentTag.sizeText(file.bytes),
        url: '',
        type: file.mime,
      ),
    );
    final palette = info.kind.palette;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: AppSpacing.trayMaxTextScale,
      child: ColoredBox(
        color: AppColors.white,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xs),
          child: Row(
            children: [
              Container(
                width: AppSpacing.trayTile,
                height: AppSpacing.trayTile,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(color: palette.border),
                ),
                child: Text(
                  info.tileLabel,
                  maxLines: 1,
                  style: AppText.label.copyWith(
                    color: palette.foreground,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      file.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.readableStrong.copyWith(
                        height: AppText.heightControl,
                      ),
                    ),
                    Text(
                      info.details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption.copyWith(
                        height: AppText.heightControl,
                      ),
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

class _Progress extends StatelessWidget {
  const _Progress({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.scrim.withValues(alpha: 0.45),
    child: Center(
      child: SizedBox(
        width: AppSpacing.spinnerLg + AppSpacing.xs,
        height: AppSpacing.spinnerLg + AppSpacing.xs,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: progress > 0 ? progress : null,
                strokeWidth: 3,
                color: AppColors.white,
                backgroundColor: AppColors.white.withValues(alpha: 0.3),
              ),
            ),
            if (progress > 0)
              Text(
                '${(progress * 100).round()}%',
                style: AppText.label.copyWith(
                  color: AppColors.white,
                  height: AppText.heightControl,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// "Edited": the photo in the tray is an edited copy of the picked one.
class _EditedBadge extends StatelessWidget {
  const _EditedBadge();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.scrim.withValues(alpha: 0.7),
      borderRadius: AppRadius.pillAll,
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xxs / 2,
      ),
      child: Text(
        'Edited',
        maxLines: 1,
        style: AppText.caption.copyWith(
          color: AppColors.white,
          height: AppText.heightControl,
        ),
      ),
    ),
  );
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.color,
    required this.icon,
    required this.iconColor,
  });

  final Color color;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) => Container(
    width: AppSpacing.statusIcon + AppSpacing.xxs,
    height: AppSpacing.statusIcon + AppSpacing.xxs,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    child: Icon(icon, size: AppSpacing.statusIcon - 2, color: iconColor),
  );
}

/// The remove button at the card's top-right: a 22 dp circle drawn in a 44 dp
/// hit area that stays inside the card's own cell. Off while sending.
class _RemoveButton extends StatelessWidget {
  const _RemoveButton({
    required this.upload,
    required this.isLocked,
    required this.onTap,
  });

  final PendingUpload upload;
  final RxBool isLocked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Obx(() {
    final isOff = isLocked.value;
    return Semantics(
      button: true,
      enabled: !isOff,
      label: 'Remove ${upload.file.name}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: isOff ? null : onTap,
        child: SizedBox(
          width: AppSpacing.trayRemoveHit,
          height: AppSpacing.trayRemoveHit,
          child: Align(
            alignment: Alignment.topRight,
            child: Container(
              width: AppSpacing.trayRemove,
              height: AppSpacing.trayRemove,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.scrim.withValues(alpha: isOff ? 0.35 : 0.7),
              ),
              child: const Icon(Icons.close, size: 14, color: AppColors.white),
            ),
          ),
        ),
      ),
    );
  });
}

/// The "+" card at the end of the row. Dimmed when nothing can be added (ten
/// staged, or the files are on their way); a tap then says why.
class _AddCard extends StatelessWidget {
  const _AddCard({required this.isDisabled, required this.onTap});

  final bool isDisabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AttachmentCarousel.cardTop),
    child: Semantics(
      button: true,
      enabled: !isDisabled,
      label: 'Add more files',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: AppSpacing.trayImage,
          height: AppSpacing.trayImage,
          decoration: BoxDecoration(
            color: AppColors.cardChip,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.cardLine),
          ),
          child: Icon(
            Icons.add,
            size: AppSpacing.xl,
            color: isDisabled ? AppColors.disabledInk : AppColors.primaryStrong,
          ),
        ),
      ),
    ),
  );
}
