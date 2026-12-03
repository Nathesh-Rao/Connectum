import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'app_avatar.dart';
import 'app_button.dart';
import 'app_spinner.dart';
import 'avatar_image.dart';

/// A person's (or a group's) picture full screen: Hero from the avatar that
/// was tapped, pinch and double-tap to zoom, swipe down or the close button to
/// leave. The picture comes through [AvatarImages], the same cached fetch
/// every avatar uses. Without a picture a large letter avatar and "No profile
/// photo" show.
class AppAvatarPhotoViewer extends StatefulWidget {
  const AppAvatarPhotoViewer({
    super.key,
    required this.name,
    required this.picture,
    this.heroTag,
    this.kind = AppAvatarKind.person,
  });

  static const maxScale = 5.0;
  static const doubleTapScale = 2.5;
  static const _dismissDistance = 120.0;
  static const _dismissVelocity = 800.0;

  final String name;

  /// The picture address (`/uploads/..`); null or empty means none.
  final String? picture;

  /// Must equal the tag of the [Hero] around the tapped avatar.
  final Object? heroTag;
  final AppAvatarKind kind;

  static Future<void> open(
    BuildContext context, {
    required String name,
    required String? picture,
    Object? heroTag,
    AppAvatarKind kind = AppAvatarKind.person,
  }) => Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: AppDurations.base,
      reverseTransitionDuration: AppDurations.fast,
      pageBuilder: (context, _, _) => AppAvatarPhotoViewer(
        name: name,
        picture: picture,
        heroTag: heroTag,
        kind: kind,
      ),
      transitionsBuilder: (context, animation, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: AppCurves.out),
        child: child,
      ),
    ),
  );

  /// Wraps an avatar so the viewer can fly from it; a no-op without a tag.
  static Widget hero(Object? tag, Widget child) =>
      tag == null ? child : Hero(tag: tag, child: child);

  @override
  State<AppAvatarPhotoViewer> createState() => _AppAvatarPhotoViewerState();
}

class _AppAvatarPhotoViewerState extends State<AppAvatarPhotoViewer> {
  final _transform = TransformationController();
  Offset _tap = Offset.zero;
  double _dragY = 0;
  int _attempt = 0;

  ImageProvider? get _provider => AvatarImages.providerFor(widget.picture);

  bool get _isZoomed => _transform.value.getMaxScaleOnAxis() > 1.01;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    if (_isZoomed) {
      _transform.value = Matrix4.identity();
      return;
    }
    const z = AppAvatarPhotoViewer.doubleTapScale;
    _transform.value = Matrix4.identity()
      ..translateByDouble(-_tap.dx * (z - 1), -_tap.dy * (z - 1), 0, 1)
      ..scaleByDouble(z, z, 1, 1);
  }

  void _onUpdate(ScaleUpdateDetails d) {
    if (_isZoomed || d.pointerCount != 1) return;
    setState(() => _dragY = (_dragY + d.focalPointDelta.dy).clamp(0, 600));
  }

  void _onEnd(ScaleEndDetails d) {
    final shouldLeave =
        _dragY > AppAvatarPhotoViewer._dismissDistance ||
        d.velocity.pixelsPerSecond.dy > AppAvatarPhotoViewer._dismissVelocity &&
            _dragY > 0;
    if (shouldLeave) {
      Navigator.of(context).maybePop();
    } else if (_dragY != 0) {
      setState(() => _dragY = 0);
    }
  }

  Future<void> _retry() async {
    await _provider?.evict();
    if (mounted) setState(() => _attempt++);
  }

  Widget _photo(ImageProvider provider) => Image(
    key: ValueKey('avatar-photo-$_attempt'),
    image: provider,
    fit: BoxFit.contain,
    gaplessPlayback: true,
    frameBuilder: (context, child, frame, isSync) => frame == null
        ? const Center(
            child: AppSpinner(size: AppSpinnerSize.lg, isStandalone: true),
          )
        : child,
    errorBuilder: (context, error, stack) => _Problem(onRetry: _retry),
  );

  Widget _body() {
    final provider = _provider;
    if (provider == null) {
      return _NoPhoto(
        name: widget.name,
        kind: widget.kind,
        heroTag: widget.heroTag,
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTapDown: (d) => _tap = d.localPosition,
      onDoubleTap: _toggleZoom,
      child: InteractiveViewer(
        transformationController: _transform,
        minScale: 1,
        maxScale: AppAvatarPhotoViewer.maxScale,
        panEnabled: false,
        onInteractionUpdate: _onUpdate,
        onInteractionEnd: _onEnd,
        child: Center(
          child: Transform.translate(
            offset: Offset(0, _dragY),
            child: AppAvatarPhotoViewer.hero(widget.heroTag, _photo(provider)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fade = (1 - _dragY / 400).clamp(0.3, 1.0);
    return Material(
      color: AppColors.scrim.withValues(alpha: fade),
      child: Stack(
        children: [
          Positioned.fill(child: _body()),
          SafeArea(
            child: Row(
              children: [
                Semantics(
                  button: true,
                  label: 'Close',
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(context).maybePop(),
                    child: const SizedBox(
                      width: AppSpacing.iconButton,
                      height: AppSpacing.iconButton,
                      child: Icon(Icons.close, color: AppColors.white),
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    widget.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.title.copyWith(color: AppColors.white),
                  ),
                ),
                const SizedBox(width: AppSpacing.iconButton),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NoPhoto extends StatelessWidget {
  const _NoPhoto({required this.name, required this.kind, this.heroTag});

  final String name;
  final AppAvatarKind kind;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppAvatarPhotoViewer.hero(
          heroTag,
          AppAvatar(name: name, kind: kind, size: AppSpacing.photoViewerAvatar),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          kind == AppAvatarKind.person ? 'No profile photo' : 'No photo',
          style: AppText.readable.copyWith(color: AppColors.white),
        ),
      ],
    ),
  );
}

class _Problem extends StatelessWidget {
  const _Problem({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.broken_image_outlined,
          size: 40,
          color: AppColors.white,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          "The photo can't be shown.",
          style: AppText.readable.copyWith(color: AppColors.white),
        ),
        AppButton.text(label: 'Retry', onPressed: onRetry),
      ],
    ),
  );
}
