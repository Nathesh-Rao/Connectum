import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/animation.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'models/crop_frame_math.dart';
import 'models/photo_edit_tool.dart';
import 'photo_edit_renderer.dart';

/// The photo editor's state: the picture, the crop frame on the stage and the
/// tools. The gestures and their maths are the shared [GestureCropController]
/// (a free frame); this holds where the frame is, moves it by its grips,
/// animates it for presets, turns and reset, and renders the result.
///
/// The editor always starts from the picked file (the original when the
/// photo was edited before), so Reset and "Reset to original" mean the same.
class PhotoEditController extends GetxController
    with GetSingleTickerProviderStateMixin {
  PhotoEditController({
    required this.upload,
    required this.tray,
    this.renderer = const PhotoEditRenderer(),
  });

  final PendingUpload upload;
  final AttachmentTray tray;
  final PhotoEditRenderer renderer;

  /// Space kept free round the frame on the stage, for the grips.
  static const stageInset = AppSpacing.xl;

  static const moveDuration = Duration(milliseconds: 280);

  static const renderFailedNotice =
      "This photo couldn't be prepared. Try again.";
  static const loadFailedNotice = "This photo couldn't be opened.";

  /// The file the editor works from: the picked one.
  PickedAttachment get source => upload.original ?? upload.file;

  final tools = PhotoEditTool.values;
  final tool = PhotoEditTool.crop.obs;
  final preset = CropPreset.free.obs;

  final photo = Rxn<CropImage>();
  final crop = Rxn<GestureCropController>();
  final isLoading = true.obs;
  final hasLoadFailed = false.obs;
  final isRendering = false.obs;

  /// The frame is moving by itself (a preset, a turn, a reset): touches wait.
  final isAnimating = false.obs;

  /// The frame on the stage, from the stage's top left.
  final frame = Rx<ui.Rect>(ui.Rect.zero);

  /// The photo or frame differs from how the editor opened.
  final isDirty = false.obs;

  /// Set by the view: no animation, the frame jumps.
  bool isReducedMotion = false;

  ui.Size _stage = ui.Size.zero;
  late final AnimationController _anim = AnimationController(vsync: this);
  CropTransform _from = const CropTransform();
  CropTransform _to = const CropTransform();
  ui.Rect _fromFrame = ui.Rect.zero;
  ui.Rect _toFrame = ui.Rect.zero;

  // A grip drag in progress.
  ui.Rect _dragStart = ui.Rect.zero;
  ui.Rect _lastGood = ui.Rect.zero;
  ui.Offset _dragDelta = ui.Offset.zero;
  ui.Offset _photoCentre = ui.Offset.zero;
  CropTransform _dragPhoto = const CropTransform();

  ui.Rect get _bounds => CropFrameMath.boundsOf(_stage, stageInset);
  ui.Offset get _stageCentre => ui.Offset(_stage.width / 2, _stage.height / 2);
  GestureCropController? get _crop => crop.value;

  bool get isBusy => isAnimating.value || isRendering.value;

  @override
  void onInit() {
    super.onInit();
    _anim.addListener(_tick);
    _anim.addStatusListener(_status);
    load();
  }

  @override
  void onClose() {
    _anim.dispose();
    _crop?.removeListener(_mirror);
    _crop?.dispose();
    photo.value?.image.dispose();
    super.onClose();
  }

  Future<void> load() async {
    isLoading.value = true;
    hasLoadFailed.value = false;
    try {
      final bytes = await File(source.path).readAsBytes();
      final decoded = await CropImageLoader.decode(
        bytes,
        CropImageLoader.previewSide,
      );
      photo.value = decoded;
      crop.value = GestureCropController(
        imageSize: decoded.size,
        shape: const CropShape.rect(),
        sourceRatio: decoded.sourceRatio,
        isFreeFrame: true,
      )..addListener(_mirror);
      if (!_stage.isEmpty) _placeHome();
    } on Object catch (e, st) {
      AppLog.e('photo_edit_controller', e, st);
      hasLoadFailed.value = true;
    } finally {
      isLoading.value = false;
    }
  }

  // Layout --------------------------------------------------------------------

  /// The view gives the stage's size. A new size (the keyboard, a turn of the
  /// phone) keeps the frame's shape and refits it.
  void layout(ui.Size stage) {
    if (stage.isEmpty || stage == _stage) return;
    final first = _stage.isEmpty;
    final old = _stage;
    _stage = stage;
    if (_crop == null) return;
    if (first) {
      _placeHome();
    } else {
      _anim.stop();
      isAnimating.value = false;
      final centre = ui.Offset(old.width / 2, old.height / 2);
      final shift = _stageCentre - centre;
      final f = frame.value.shift(shift);
      _applyFit(f, _currentTransform);
    }
  }

  /// The whole photo as the frame, fitted to the stage.
  ({ui.Rect frame, CropTransform transform}) _home() {
    final image = _crop!.imageSize;
    final size = CropFrameMath.fitSize(_bounds, image.width / image.height);
    return (
      frame: ui.Rect.fromCenter(
        center: _stageCentre,
        width: size.width,
        height: size.height,
      ),
      transform: CropTransform(scale: size.width / image.width),
    );
  }

  void _placeHome() {
    final h = _home();
    preset.value = CropPreset.free;
    _apply(h.frame, h.transform);
  }

  CropTransform get _currentTransform => _crop!.transform;

  /// Puts the frame and the photo on the stage.
  void _apply(ui.Rect f, CropTransform t, {bool isMoving = false}) {
    frame.value = f;
    _crop?.setFrame(f.size, f.center - _stageCentre, t, isMoving: isMoving);
    _syncDirty();
  }

  /// [f] and [t] scaled about the frame's middle to the largest frame of the
  /// same shape the stage holds, centred.
  void _applyFit(ui.Rect f, CropTransform t) {
    final fit = _fitOf(f, t);
    _apply(fit.frame, fit.transform);
  }

  ({ui.Rect frame, CropTransform transform}) _fitOf(
    ui.Rect f,
    CropTransform t,
  ) {
    final size = CropFrameMath.fitSize(_bounds, f.width / f.height);
    final k = size.width / f.width;
    final out = ui.Rect.fromCenter(
      center: _stageCentre,
      width: size.width,
      height: size.height,
    );
    return (
      frame: out,
      transform: _geometryFor(out.size).clamp(
        CropTransform(
          translation: t.translation * k,
          scale: t.scale * k,
          rotation: t.rotation,
        ),
      ),
    );
  }

  CropGeometry _geometryFor(ui.Size size) => CropGeometry(
    imageSize: _crop!.imageSize,
    shape: _crop!.shape,
    shapeSize: size,
    sourceRatio: _crop!.sourceRatio,
  );

  void _mirror() => _syncDirty();

  void _syncDirty() {
    final c = _crop;
    if (c == null || _stage.isEmpty) return;
    final home = _home();
    final t = c.transform;
    isDirty.value =
        (frame.value.size.width - home.frame.size.width).abs() > 0.5 ||
        (frame.value.size.height - home.frame.size.height).abs() > 0.5 ||
        wrapAngle(t.rotation).abs() > 1e-4 ||
        (t.scale - home.transform.scale).abs() > 1e-3 ||
        t.translation.distance > 0.5;
  }

  // Animation -----------------------------------------------------------------

  void _animateTo(ui.Rect toFrame, CropTransform toTransform) {
    final c = _crop;
    if (c == null) return;
    _anim.stop();
    if (isReducedMotion) {
      isAnimating.value = false;
      _apply(toFrame, toTransform);
      return;
    }
    _fromFrame = frame.value;
    _from = c.transform.copyWith(rotation: c.transform.rotation);
    _toFrame = toFrame;
    _to = toTransform;
    isAnimating.value = true;
    _anim
      ..value = 0
      ..animateTo(1, duration: moveDuration, curve: AppCurves.out);
  }

  void _tick() {
    final f = ui.Rect.lerp(_fromFrame, _toFrame, _anim.value)!;
    final t = CropTransform.lerp(_from, _to, _anim.value);
    _apply(f, _geometryFor(f.size).clamp(t), isMoving: true);
  }

  void _status(AnimationStatus status) {
    if (status != AnimationStatus.completed || !isAnimating.value) return;
    isAnimating.value = false;
    _apply(_toFrame, _geometryFor(_toFrame.size).clamp(_to));
  }

  void selectTool(PhotoEditTool next) => tool.value = next;

  // Presets, turns, reset -------------------------------------------------------

  /// The photo's shape (width over height) as it is turned now.
  double get _photoAspect {
    final c = _crop;
    if (c == null) return 1;
    final isSideways = (c.transform.rotation / (math.pi / 2)).round().isOdd;
    final size = c.imageSize;
    return isSideways ? size.height / size.width : size.width / size.height;
  }

  /// The aspect the frame is held to, or null for a free frame.
  double? get lockedAspect {
    final p = preset.value;
    if (p.isFree) return null;
    return p.ratio ?? _photoAspect;
  }

  /// Holds the frame to [next]: the largest frame of that shape inside the
  /// present one, then zoomed up to fill the stage.
  void selectPreset(CropPreset next) {
    final c = _crop;
    if (c == null || isBusy) return;
    preset.value = next;
    if (next.isFree) return;
    final aspect = next.ratio ?? _photoAspect;
    final f = frame.value;
    final inner = CropFrameMath.insideSize(f.size, aspect);
    final inside = ui.Rect.fromCenter(
      center: f.center,
      width: inner.width,
      height: inner.height,
    );
    final fit = _fitOf(inside, c.transform);
    _animateTo(fit.frame, fit.transform);
  }

  /// A quarter turn of the photo and its frame together: [direction] -1 is
  /// anticlockwise, 1 clockwise.
  void rotate(int direction) {
    final c = _crop;
    if (c == null || isBusy) return;
    final turn = direction * math.pi / 2;
    final f = frame.value;
    final swapped = ui.Rect.fromCenter(
      center: f.center,
      width: f.height,
      height: f.width,
    );
    final t = c.transform;
    final fit = _fitOf(
      swapped,
      CropTransform(
        translation: rotateOffset(t.translation, turn),
        scale: t.scale,
        rotation: t.rotation + turn,
      ),
    );
    final p = preset.value;
    if (p == CropPreset.original) {
      // The photo's own shape turns with it.
    } else {
      preset.value = p.turned;
    }
    _animateTo(fit.frame, fit.transform);
  }

  /// Back to the original photo and the whole-photo frame.
  void reset() {
    final c = _crop;
    if (c == null || isBusy || !isDirty.value && preset.value.isFree) return;
    final h = _home();
    preset.value = CropPreset.free;
    // Start from the shortest way round.
    final t = c.transform;
    final wrapped = t.copyWith(rotation: wrapAngle(t.rotation));
    _crop?.setFrame(
      frame.value.size,
      frame.value.center - _stageCentre,
      wrapped,
    );
    _animateTo(h.frame, h.transform);
  }

  // Grips -------------------------------------------------------------------------

  void startDrag() {
    final c = _crop;
    if (c == null || isBusy) return;
    _anim.stop();
    _dragStart = frame.value;
    _lastGood = frame.value;
    _dragDelta = ui.Offset.zero;
    _dragPhoto = c.transform;
    _photoCentre = c.frameCenter + c.transform.translation;
    _apply(frame.value, c.transform, isMoving: true);
  }

  /// A grip moved by [delta] since the last call. The photo stays where it
  /// is on the stage; the frame follows the finger as far as the photo
  /// still covers it.
  void dragHandle(FrameHandle handle, ui.Offset delta) {
    if (_crop == null || _dragStart.isEmpty) return;
    _dragDelta += delta;
    final wanted = CropFrameMath.resize(
      _dragStart,
      handle,
      _dragDelta,
      bounds: _bounds,
      aspect: lockedAspect,
    );
    final good = _reachable(wanted, handle);
    _lastGood = good;
    _apply(good, _photoIn(good), isMoving: true);
  }

  void endDrag() {
    final c = _crop;
    if (c == null || _dragStart.isEmpty) return;
    _dragStart = ui.Rect.zero;
    final fit = _fitOf(_lastGood, _photoIn(_lastGood));
    _apply(_lastGood, _photoIn(_lastGood));
    _animateTo(fit.frame, fit.transform);
  }

  CropTransform _photoIn(ui.Rect f) => _dragPhoto.copyWith(
    translation: _photoCentre - (f.center - _stageCentre),
  );

  bool _isCovered(ui.Rect f) {
    final t = _photoIn(f);
    return _geometryFor(f.size).covers(t);
  }

  /// [wanted], or the nearest frame towards it the photo still covers.
  ui.Rect _reachable(ui.Rect wanted, FrameHandle handle) {
    if (_isCovered(wanted)) return wanted;
    final from = _lastGood;
    if (lockedAspect == null) {
      final onlyX = ui.Rect.fromLTRB(
        wanted.left,
        from.top,
        wanted.right,
        from.bottom,
      );
      if (handle.movesX && _isCovered(onlyX)) return onlyX;
      final onlyY = ui.Rect.fromLTRB(
        from.left,
        wanted.top,
        from.right,
        wanted.bottom,
      );
      if (handle.movesY && _isCovered(onlyY)) return onlyY;
    }
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 12; i++) {
      final mid = (lo + hi) / 2;
      if (_isCovered(ui.Rect.lerp(from, wanted, mid)!)) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return ui.Rect.lerp(from, wanted, lo)!;
  }

  // Done and cancel -----------------------------------------------------------------

  /// What Done hands back: nothing to change, the picked file back, or a new
  /// copy rendered from the crop.
  Future<void> done() async {
    final c = _crop;
    final geometry = c?.geometry;
    if (c == null || geometry == null || isBusy) return;
    if (!isDirty.value) {
      Get.back<PhotoEditResult>(
        result: upload.isEdited ? const PhotoEditResult.restore() : null,
      );
      return;
    }
    isRendering.value = true;
    CropImage? full;
    try {
      final bytes = await File(source.path).readAsBytes();
      full = await CropImageLoader.decode(bytes, CropImageLoader.sourceSide);
      final limit = tray.editLimitFor(upload);
      final jpeg = await renderer.render(
        source: full.image,
        transform: c.transform,
        geometry: geometry,
        sourceRatio: photo.value?.sourceRatio ?? 1,
        maxBytes: limit,
      );
      if (jpeg == null) {
        final lowest = math.max(limit + 1, 1);
        AppNotices.show(
          tray.editRefusal(upload, source.name, lowest) ??
              'This photo is too big to send.',
          variant: AppNoticeVariant.error,
        );
        return;
      }
      final file = await renderer.save(jpeg, source.name);
      Get.back<PhotoEditResult>(result: PhotoEditResult.edited(file));
    } on Object catch (e, st) {
      AppLog.e('photo_edit_controller', e, st);
      AppNotices.show(renderFailedNotice, variant: AppNoticeVariant.error);
    } finally {
      full?.image.dispose();
      isRendering.value = false;
    }
  }

  /// Leaves with nothing changed. The view asks first when [isDirty].
  void cancel() {
    if (!isRendering.value) Get.back<PhotoEditResult>();
  }
}
