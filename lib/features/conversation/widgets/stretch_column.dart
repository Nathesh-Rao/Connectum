import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A column whose children keep their own width and sit at the start, except
/// the one at [stretchIndex], which is widened to the widest of the others
/// (or kept at its own width when that is wider). A reply bubble uses it so
/// the quote block fills the bubble: the bubble is as wide as the quote or the
/// reply needs, capped by the incoming max width, and the quote spans it.
///
/// One pass over the children, each laid out once and the stretched one at
/// most twice, with no intrinsic sizes asked of them (a picture or a file
/// card in the reply may not answer them).
class StretchColumn extends MultiChildRenderObjectWidget {
  const StretchColumn({
    super.key,
    required this.stretchIndex,
    required super.children,
  });

  final int stretchIndex;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderStretchColumn(
    stretchIndex: stretchIndex,
    textDirection: Directionality.of(context),
  );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderStretchColumn renderObject,
  ) {
    renderObject
      ..stretchIndex = stretchIndex
      ..textDirection = Directionality.of(context);
  }
}

class _Data extends ContainerBoxParentData<RenderBox> {}

class RenderStretchColumn extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _Data>,
        RenderBoxContainerDefaultsMixin<RenderBox, _Data> {
  RenderStretchColumn({
    required int stretchIndex,
    required TextDirection textDirection,
  }) : _stretchIndex = stretchIndex,
       _textDirection = textDirection;

  int _stretchIndex;
  set stretchIndex(int value) {
    if (_stretchIndex == value) return;
    _stretchIndex = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (_textDirection == value) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _Data) child.parentData = _Data();
  }

  List<RenderBox> get _kids {
    final out = <RenderBox>[];
    for (var c = firstChild; c != null; c = childAfter(c)) {
      out.add(c);
    }
    return out;
  }

  @override
  double computeMinIntrinsicWidth(double height) => _kids.fold(
    0.0,
    (w, c) => math.max(w, c.getMinIntrinsicWidth(double.infinity)),
  );

  @override
  double computeMaxIntrinsicWidth(double height) => _kids.fold(
    0.0,
    (w, c) => math.max(w, c.getMaxIntrinsicWidth(double.infinity)),
  );

  @override
  double computeMinIntrinsicHeight(double width) =>
      _kids.fold(0.0, (h, c) => h + c.getMinIntrinsicHeight(width));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _kids.fold(0.0, (h, c) => h + c.getMaxIntrinsicHeight(width));

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      defaultComputeDistanceToFirstActualBaseline(baseline);

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _layout(constraints, ChildLayoutHelper.dryLayoutChild, null);

  @override
  void performLayout() {
    size = _layout(constraints, ChildLayoutHelper.layoutChild, (child, y, w) {
      (child.parentData! as _Data).offset = Offset(
        _textDirection == TextDirection.ltr ? 0 : w - child.size.width,
        y,
      );
    });
  }

  Size _layout(
    BoxConstraints constraints,
    Size Function(RenderBox child, BoxConstraints c) layoutChild,
    void Function(RenderBox child, double y, double width)? place,
  ) {
    final loose = BoxConstraints(maxWidth: constraints.maxWidth);
    final kids = _kids;
    final sizes = List<Size>.filled(kids.length, Size.zero);
    var width = 0.0;
    for (var i = 0; i < kids.length; i++) {
      if (i == _stretchIndex) continue;
      sizes[i] = layoutChild(kids[i], loose);
      width = math.max(width, sizes[i].width);
    }
    if (_stretchIndex >= 0 && _stretchIndex < kids.length) {
      final quote = kids[_stretchIndex];
      var s = layoutChild(quote, loose);
      width = math.max(width, s.width);
      if (s.width != width) {
        s = layoutChild(quote, BoxConstraints.tightFor(width: width));
      }
      sizes[_stretchIndex] = s;
    }
    final w = constraints.constrainWidth(width);
    var y = 0.0;
    for (var i = 0; i < kids.length; i++) {
      place?.call(kids[i], y, w);
      y += sizes[i].height;
    }
    return constraints.constrain(Size(w, y));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
