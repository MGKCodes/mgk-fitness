import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';

/// Sits its child at the foot of [room], with the photograph showing above.
///
/// The gap above the child is whatever is left of [room], never less than
/// [least] and never more than [most]. So a full day fills the screen down to
/// its button, a day with little to say does not push the week out of sight,
/// and a day too long for the screen scrolls.
///
/// A render object because the gap depends on the child's height, which a
/// sheet that measures its own width cannot be asked for ahead of layout.
class FootOf extends SingleChildRenderObjectWidget {
  const FootOf({
    super.key,
    required this.room,
    required this.least,
    required this.most,
    required super.child,
  });

  final double room;
  final double least;
  final double most;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFootOf(room, least, most);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderFootOf).set(room, least, most);
  }
}

class _RenderFootOf extends RenderShiftedBox {
  _RenderFootOf(this._room, this._least, this._most) : super(null);

  double _room;
  double _least;
  double _most;

  void set(double room, double least, double most) {
    if (room == _room && least == _least && most == _most) return;
    _room = room;
    _least = least;
    _most = most;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child!;
    child.layout(
      BoxConstraints.tightFor(width: constraints.maxWidth),
      parentUsesSize: true,
    );
    final gap = (_room - child.size.height).clamp(_least, _most);
    (child.parentData! as BoxParentData).offset = Offset(0, gap);
    size = constraints.constrain(
      Size(child.size.width, child.size.height + gap),
    );
  }
}

/// The day's name in the black cut.
///
/// On one line for as long as that leaves it worth reading, drawn smaller to
/// fit. A name too long for that takes two lines, broken between words.
///
/// Sized to the width it has and so not by the phone's text size, which at
/// its largest is still smaller than this.
class DayName extends StatelessWidget {
  const DayName(this.name, {super.key});

  final String name;

  static const double _size = 100;
  static const double _leastOnOneLine = 40;
  static const double _least = 24;

  @override
  Widget build(BuildContext context) {
    final text = name.toUpperCase();
    return LayoutBuilder(
      builder: (context, box) {
        final (size, lines) = _fit(text, box.maxWidth);
        return Text(
          text,
          semanticsLabel: name,
          maxLines: lines,
          softWrap: lines > 1,
          overflow: TextOverflow.ellipsis,
          textScaler: TextScaler.noScaling,
          style: LiftType.hero(size),
        );
      },
    );
  }

  static (double, int) _fit(String text, double width) {
    TextPainter at(double size) => TextPainter(
      text: TextSpan(text: text, style: LiftType.hero(size)),
      textDirection: TextDirection.ltr,
    );
    final whole = at(_size)..layout();
    final wide = whole.width;
    whole.dispose();
    if (wide <= width) return (_size, 1);
    // Tracking is a share of the size, so the width is too. A pixel under,
    // for the rounding.
    final single = (_size * (width - 1) / wide).floorToDouble();
    if (single >= _leastOnOneLine) return (single, 1);
    for (var size = _leastOnOneLine + 8; size > _least; size -= 2) {
      final two = at(size)
        ..maxLines = 2
        ..layout(maxWidth: width);
      final fits = !two.didExceedMaxLines && two.minIntrinsicWidth <= width;
      two.dispose();
      if (fits) return (size, 2);
    }
    return (_least, 3);
  }
}

/// A second thing that can be done here, said as a line: offered, not pushed.
class QuietAction extends StatelessWidget {
  const QuietAction({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: PressScale(
        onTap: onPressed,
        child: Container(
          // Transparent, not absent: the whole of it takes the press.
          color: Colors.transparent,
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: LiftType.text(
                15,
                weight: LiftType.semi,
                color: AppColors.textSoft,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
