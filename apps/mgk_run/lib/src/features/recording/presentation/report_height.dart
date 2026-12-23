import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Reports its child's height after layout, and again when it changes.
class ReportHeight extends SingleChildRenderObjectWidget {
  const ReportHeight({super.key, required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderReportHeight(onHeight);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderReportHeight).onHeight = onHeight;
  }
}

class _RenderReportHeight extends RenderProxyBox {
  _RenderReportHeight(this.onHeight);

  ValueChanged<double> onHeight;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final double height = size.height;
    if (height == _reported) return;
    _reported = height;
    // After the frame: telling the parent now would be a setState in layout.
    WidgetsBinding.instance.addPostFrameCallback((_) => onHeight(height));
  }
}
