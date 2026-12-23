import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// What [ShrinkToFit] keeps whole.
enum ShrinkKeep {
  /// The widest word. Text still wraps between words.
  word,

  /// The whole line.
  line,
}

/// Scales text down when it is wider than its room, and leaves it alone
/// otherwise.
///
/// Private to this package. Unlike a `FittedBox` it can let text wrap and only
/// protect its words, it can stop at a smallest scale, and it reports the
/// baseline of what it drew, so a unit can be lined up beside a shrunken
/// figure.
///
/// It asks its child for its natural width, which a `LayoutBuilder` cannot
/// answer. It is for text.
class ShrinkToFit extends SingleChildRenderObjectWidget {
  const ShrinkToFit({
    super.key,
    required this.keep,
    this.minScale = 0,
    required Widget super.child,
  });

  final ShrinkKeep keep;

  /// Below this it stops shrinking and the text wraps between its words. A
  /// single word that is still too wide shrinks past it: broken in two is worse
  /// than small.
  final double minScale;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderShrinkToFit(keep, minScale);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderShrinkToFit renderObject,
  ) {
    renderObject
      ..keep = keep
      ..minScale = minScale;
  }
}

class RenderShrinkToFit extends RenderProxyBox {
  RenderShrinkToFit(this._keep, this._minScale);

  ShrinkKeep _keep;
  set keep(ShrinkKeep value) {
    if (value == _keep) return;
    _keep = value;
    markNeedsLayout();
  }

  double _minScale;
  set minScale(double value) {
    if (value == _minScale) return;
    _minScale = value;
    markNeedsLayout();
  }

  /// How large the child is drawn. 1 when it fits.
  double get scale => _scale;
  double _scale = 1;

  double _scaleFor(BoxConstraints constraints) {
    final double room = constraints.maxWidth;
    if (!room.isFinite || room <= 0) return 1;
    // Rounded up, so a word laid out in exactly its own width is not broken.
    double scaleOf(double need) => math.min(1, room / need.ceilToDouble());
    final double word = scaleOf(child!.getMinIntrinsicWidth(double.infinity));
    if (_keep == ShrinkKeep.word) return word;
    final double line = scaleOf(child!.getMaxIntrinsicWidth(double.infinity));
    return line >= _minScale ? line : math.min(1, math.min(word, _minScale));
  }

  BoxConstraints _childConstraints(BoxConstraints constraints, double scale) =>
      scale == 1
      ? constraints
      : BoxConstraints(
          maxWidth: constraints.maxWidth / scale,
          maxHeight: constraints.maxHeight / scale,
        );

  @override
  void performLayout() {
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    _scale = _scaleFor(constraints);
    child!.layout(_childConstraints(constraints, _scale), parentUsesSize: true);
    size = constraints.constrain(child!.size * _scale);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    if (child == null) return constraints.smallest;
    final double scale = _scaleFor(constraints);
    return constraints.constrain(
      child!.getDryLayout(_childConstraints(constraints, scale)) * scale,
    );
  }

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    if (child == null) return null;
    final double scale = _scaleFor(constraints);
    final double? own = child!.getDryBaseline(
      _childConstraints(constraints, scale),
      baseline,
    );
    return own == null ? null : own * scale;
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    final double? own = child?.getDistanceToActualBaseline(baseline);
    return own == null ? null : own * _scale;
  }

  Matrix4 get _transform => Matrix4.diagonal3Values(_scale, _scale, 1);

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.multiply(_transform);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
        transform: _transform,
        position: position,
        hitTest: (BoxHitTestResult result, Offset position) =>
            super.hitTestChildren(result, position: position),
      );

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_scale == 1) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      super.paint,
      oldLayer: layer as TransformLayer?,
    );
  }
}
