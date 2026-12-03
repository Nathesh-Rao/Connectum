import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../models/photo_edit_tool.dart';
import '../photo_edit_controller.dart';
import '../photo_edit_style.dart';

/// The eight grips round the crop frame: a 44 dp touch target each, with a
/// 24 dp mark drawn in it (an L at a corner, a bar on an edge). Read inside
/// the stage, above the photo: a touch on a grip never reaches the photo.
class CropFrameHandles extends StatelessWidget {
  const CropFrameHandles({super.key, required this.controller});

  final PhotoEditController controller;

  static String labelOf(FrameHandle h) => switch (h) {
    FrameHandle.topLeft => 'top left corner',
    FrameHandle.top => 'top edge',
    FrameHandle.topRight => 'top right corner',
    FrameHandle.right => 'right edge',
    FrameHandle.bottomRight => 'bottom right corner',
    FrameHandle.bottom => 'bottom edge',
    FrameHandle.bottomLeft => 'bottom left corner',
    FrameHandle.left => 'left edge',
  };

  static Offset anchorOf(FrameHandle h, Rect f) {
    final x = h.isLeft
        ? f.left
        : h.isRight
        ? f.right
        : f.center.dx;
    final y = h.isTop
        ? f.top
        : h.isBottom
        ? f.bottom
        : f.center.dy;
    return Offset(x, y);
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final f = controller.frame.value;
    if (f.isEmpty || controller.crop.value == null) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      ignoring: controller.isBusy,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Edges first, so a corner wins where the two touch targets meet.
          for (final h in [
            ...FrameHandle.values.where((h) => !h.isCorner),
            ...FrameHandle.values.where((h) => h.isCorner),
          ])
            Positioned(
              left: anchorOf(h, f).dx - PhotoEditStyle.handleHit / 2,
              top: anchorOf(h, f).dy - PhotoEditStyle.handleHit / 2,
              width: PhotoEditStyle.handleHit,
              height: PhotoEditStyle.handleHit,
              child: _Grip(handle: h, controller: controller),
            ),
        ],
      ),
    );
  });
}

class _Grip extends StatelessWidget {
  const _Grip({required this.handle, required this.controller});

  final FrameHandle handle;
  final PhotoEditController controller;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Crop handle, ${CropFrameHandles.labelOf(handle)}',
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      dragStartBehavior: DragStartBehavior.down,
      onPanStart: (_) => controller.startDrag(),
      onPanUpdate: (d) => controller.dragHandle(handle, d.delta),
      onPanEnd: (_) => controller.endDrag(),
      onPanCancel: controller.endDrag,
      child: CustomPaint(painter: _GripPainter(handle)),
    ),
  );
}

class _GripPainter extends CustomPainter {
  const _GripPainter(this.handle);

  final FrameHandle handle;

  @override
  void paint(Canvas canvas, Size size) {
    const len = PhotoEditStyle.handleSize;
    const half = len / 2;
    final c = size.center(Offset.zero);
    final path = Path();
    if (handle.isCorner) {
      // The L hugs the frame's corner from the outside.
      final dx = handle.isLeft ? 1.0 : -1.0;
      final dy = handle.isTop ? 1.0 : -1.0;
      path
        ..moveTo(c.dx + dx * len, c.dy)
        ..lineTo(c.dx, c.dy)
        ..lineTo(c.dx, c.dy + dy * len);
    } else if (handle.movesX) {
      path
        ..moveTo(c.dx, c.dy - half)
        ..lineTo(c.dx, c.dy + half);
    } else {
      path
        ..moveTo(c.dx - half, c.dy)
        ..lineTo(c.dx + half, c.dy);
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      path,
      stroke
        ..strokeWidth = PhotoEditStyle.handleStroke + 2
        ..color = PhotoEditStyle.handleHalo,
    );
    canvas.drawPath(
      path,
      stroke
        ..strokeWidth = PhotoEditStyle.handleStroke
        ..color = PhotoEditStyle.handleColor,
    );
  }

  @override
  bool shouldRepaint(_GripPainter old) => old.handle != handle;
}
