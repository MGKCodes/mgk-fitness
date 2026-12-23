import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';

/// Lets a keyboard, or anything that drives the app through focus, reach
/// [child] and press it: one stop for Tab, pressed by Enter or Space, with a
/// ring round it while it is there.
///
/// Already inside `PressScale`, so most controls get it free. Use it alone
/// round something with its own touch handling that should not settle under
/// the finger. Do not put it round a Material button, an `InkWell` or a text
/// field: they take focus themselves, and one control would be two stops.
///
/// Touch never shows the ring and never moves the focus here. A screen reader
/// hears nothing new, since it presses a control through its semantics.
class KeyboardPress extends StatefulWidget {
  const KeyboardPress({
    super.key,
    required this.child,
    required this.onPressed,
    this.radius = AppRadius.controlAll,
    this.inset = EdgeInsets.zero,
  });

  final Widget child;

  /// Null takes no focus: Tab passes over it.
  final VoidCallback? onPressed;

  /// The corners of the ring, which should be those of what is drawn.
  final BorderRadius radius;

  /// How far inside [child]'s box the ring is drawn. Negative reaches past it,
  /// for words that stand at the very edge of their box.
  final EdgeInsets inset;

  @override
  State<KeyboardPress> createState() => _KeyboardPressState();
}

class _KeyboardPressState extends State<KeyboardPress> {
  final FocusNode _node = FocusNode(debugLabel: 'KeyboardPress');

  late final Map<Type, Action<Intent>> _actions = <Type, Action<Intent>>{
    ActivateIntent: CallbackAction<ActivateIntent>(
      onInvoke: (_) => widget.onPressed?.call(),
    ),
    // What Enter sends in a browser.
    ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
      onInvoke: (_) => widget.onPressed?.call(),
    ),
  };

  bool _ringed = false;

  @override
  void initState() {
    super.initState();
    _node.addListener(_update);
    FocusManager.instance.addHighlightModeListener(_onMode);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_onMode);
    _node.dispose();
    super.dispose();
  }

  void _onMode(FocusHighlightMode _) => _update();

  void _update() {
    if (!mounted) return;
    final bool ringed =
        // Not `hasFocus`, which is also true for a control inside this one.
        _node.hasPrimaryFocus &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    if (ringed != _ringed) setState(() => _ringed = ringed);
  }

  // Wrapped the same way whether or not it can be pressed, so a button that
  // goes busy does not rebuild what is inside it from nothing.
  @override
  Widget build(BuildContext context) => Actions(
    actions: widget.onPressed == null
        ? const <Type, Action<Intent>>{}
        : _actions,
    child: Focus(
      focusNode: _node,
      canRequestFocus: widget.onPressed != null,
      includeSemantics: false,
      child: CustomPaint(
        foregroundPainter: _ringed
            ? FocusRingPainter(radius: widget.radius, inset: widget.inset)
            : null,
        child: widget.child,
      ),
    ),
  );
}

/// The ring round what the keyboard is on: white at the edge, and a dark line
/// inside it.
///
/// The dark line is what makes it show on a white button, where white alone
/// would be the button's own edge. Both are drawn within the control, over it,
/// so nothing moves and a list that clips at its edge does not cut the ring.
class FocusRingPainter extends CustomPainter {
  const FocusRingPainter({
    this.radius = AppRadius.controlAll,
    this.inset = EdgeInsets.zero,
  });

  final BorderRadius radius;
  final EdgeInsets inset;

  /// How thick each of the two lines is.
  static const double width = 2;

  static const Color color = AppColors.textPrimary;
  static const Color inner = AppColors.onPrimary;

  @override
  void paint(Canvas canvas, Size size) {
    final RRect edge = radius
        .toRRect(inset.deflateRect(Offset.zero & size))
        // A pill's radius is a very large number. Brought down to the shape's
        // own first, so that the inner line follows the same curve.
        .scaleRadii();
    void line(double from, Color color) => canvas.drawRRect(
      edge.deflate(from + width / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color,
    );
    line(width, inner);
    line(0, color);
  }

  @override
  bool shouldRepaint(FocusRingPainter oldDelegate) =>
      radius != oldDelegate.radius || inset != oldDelegate.inset;
}
