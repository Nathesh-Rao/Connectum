import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import '../conversation_controller.dart';

/// The pictures of one message as a tidy grid: tiles of a fixed shape (so the
/// layout does not move while pictures load), one column for one picture, two
/// for two or four, three otherwise. Layout only; [tileOf] draws a tile.
class AttachmentGrid extends StatelessWidget {
  const AttachmentGrid({super.key, required this.count, required this.tileOf});

  final int count;
  final Widget Function(int index) tileOf;

  /// The web's rule: 1 picture one column; 2 or 4 two columns; else three.
  static int columnsFor(int count) => switch (count) {
    <= 1 => 1,
    2 || 4 => 2,
    _ => 3,
  };

  static const decodeWidth = 360;

  @override
  Widget build(BuildContext context) {
    final columns = columnsFor(count);
    return LayoutBuilder(
      builder: (context, box) {
        const gap = AppSpacing.xxs;
        final width = box.maxWidth.isFinite
            ? (box.maxWidth < AppSpacing.attachmentWidth
                  ? box.maxWidth
                  : AppSpacing.attachmentWidth)
            : AppSpacing.attachmentWidth;
        final tile = (width - gap * (columns - 1)) / columns;
        final height = columns == 1 ? tile * 3 / 4 : tile;
        return SizedBox(
          width: width,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.chatBubbleInner),
            child: Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var i = 0; i < count; i++)
                  SizedBox(width: tile, height: height, child: tileOf(i)),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The grid of a message's pictures, each tile opening the swipeable viewer.
/// A picture that cannot be opened says so in its own tile only.
class AttachmentPictures extends StatelessWidget {
  const AttachmentPictures({
    super.key,
    required this.tags,
    required this.controller,
  });

  final List<AttachmentTag> tags;
  final ConversationController controller;

  @override
  Widget build(BuildContext context) => AttachmentGrid(
    count: tags.length,
    tileOf: (i) => _Tile(
      tag: tags[i],
      position: i + 1,
      total: tags.length,
      controller: controller,
      onOpen: () => AttachmentGalleryViewer.show(
        context,
        tags: tags,
        initial: i,
        controller: controller,
      ),
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.tag,
    required this.position,
    required this.total,
    required this.controller,
    required this.onOpen,
  });

  final AttachmentTag tag;
  final int position;
  final int total;
  final ConversationController controller;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Obx(() {
      final retries = c.imageRetries[tag.url] ?? 0;
      final provider = c.imageOf(tag);
      final isLoading = c.isImageLoading(tag);
      return Semantics(
        button: true,
        label: 'Photo $position of $total',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: provider != null
              ? () {
                  c.viewedImage(tag);
                  onOpen();
                }
              : isLoading
              ? null
              : () => c.retryImage(tag),
          child: ColoredBox(
            color: AppColors.fill,
            child: isLoading
                ? const Center(
                    child: AppSpinner(
                      size: AppSpinnerSize.sm,
                      isStandalone: true,
                    ),
                  )
                : provider == null
                ? AttachmentTileProblem(message: c.imageProblem(tag))
                : Image(
                    key: ValueKey('${tag.url}#$retries'),
                    image: ResizeImage(
                      provider,
                      width: AttachmentGrid.decodeWidth,
                    ),
                    fit: BoxFit.cover,
                    frameBuilder: (context, child, frame, isSync) =>
                        AnimatedOpacity(
                          opacity: isSync || frame != null ? 1 : 0,
                          duration: AppDurations.base,
                          curve: AppCurves.out,
                          child: child,
                        ),
                    errorBuilder: (context, _, _) =>
                        AttachmentTileProblem(message: c.imageProblem(tag)),
                  ),
          ),
        ),
      );
    });
  }
}

/// The small "could not open" face of one tile; scales down so it never
/// overflows a narrow tile or large text.
class AttachmentTileProblem extends StatelessWidget {
  const AttachmentTileProblem({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.xxs),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: 72,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.broken_image_outlined,
              size: 24,
              color: AppColors.muted,
            ),
            Text(message, textAlign: TextAlign.center, style: AppText.caption),
          ],
        ),
      ),
    ),
  );
}

/// The pictures of a message full screen: swipe between them, pinch to zoom,
/// close at the top, "2 / 5" beside it.
class AttachmentGalleryViewer extends StatefulWidget {
  const AttachmentGalleryViewer({
    super.key,
    required this.tags,
    required this.initial,
    required this.controller,
  });

  final List<AttachmentTag> tags;
  final int initial;
  final ConversationController controller;

  static Future<void> show(
    BuildContext context, {
    required List<AttachmentTag> tags,
    required int initial,
    required ConversationController controller,
  }) => showGeneralDialog<void>(
    context: context,
    barrierLabel: 'Photos',
    barrierColor: AppColors.scrim,
    transitionDuration: AppDurations.base,
    pageBuilder: (context, _, _) => AttachmentGalleryViewer(
      tags: tags,
      initial: initial,
      controller: controller,
    ),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: AppCurves.out),
      child: child,
    ),
  );

  @override
  State<AttachmentGalleryViewer> createState() =>
      _AttachmentGalleryViewerState();
}

class _AttachmentGalleryViewerState extends State<AttachmentGalleryViewer> {
  late final PageController _pages = PageController(
    initialPage: widget.initial.clamp(0, widget.tags.length - 1),
  );
  late int _page = _pages.initialPage;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.scrim,
    child: Stack(
      children: [
        Positioned.fill(
          child: PageView.builder(
            controller: _pages,
            itemCount: widget.tags.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, i) =>
                _ViewerPage(tag: widget.tags[i], controller: widget.controller),
          ),
        ),
        SafeArea(
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: AppSpacing.md),
                child: Text(
                  '${_page + 1} / ${widget.tags.length}',
                  style: AppText.readableStrong.copyWith(
                    color: AppColors.white,
                  ),
                ),
              ),
              const Spacer(),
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
      ],
    ),
  );
}

class _ViewerPage extends StatelessWidget {
  const _ViewerPage({required this.tag, required this.controller});

  final AttachmentTag tag;
  final ConversationController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Obx(() {
      final provider = c.imageOf(tag);
      if (provider == null) {
        return Center(
          child: c.isImageLoading(tag)
              ? const AppSpinner(size: AppSpinnerSize.lg, isStandalone: true)
              : Text(
                  c.imageProblem(tag),
                  textAlign: TextAlign.center,
                  style: AppText.readable.copyWith(color: AppColors.white),
                ),
        );
      }
      return InteractiveViewer(
        minScale: 1,
        maxScale: 5,
        child: Center(
          child: Image(
            image: provider,
            fit: BoxFit.contain,
            errorBuilder: (context, _, _) => const Icon(
              Icons.broken_image_outlined,
              size: 40,
              color: AppColors.white,
            ),
          ),
        ),
      );
    });
  }
}
