import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The session's three parts, one under the other: the sheet, the drawing of
/// the lift in hand, and what is done with the set.
///
/// ## Who gives way
///
/// The foot is what a lifter is here for, so it is laid out first and takes
/// what it needs. The sheet comes next, at its own height, and scrolls inside
/// what is left. **The drawing gives way first**: it has the room nobody else
/// asked for, and where that is too little to draw in it is not there at all.
///
/// On a phone tall enough for all three, a long sheet leaves the drawing the
/// least it can be drawn in. On a short one, or over the keyboard, even the
/// foot scrolls before anything is drawn outside the screen.
class SessionLayout extends StatelessWidget {
  const SessionLayout({
    super.key,
    required this.sheet,
    required this.foot,
    this.drawing,
  });

  final Widget sheet;
  final Widget foot;

  /// Null when there is nothing to draw: the sheet may then use its room.
  final Widget? drawing;

  /// The least height a drawing is given.
  static const double leastDrawing = 110;

  @override
  Widget build(BuildContext context) => CustomMultiChildLayout(
    delegate: _Delegate(draws: drawing != null),
    children: <Widget>[
      LayoutId(id: _Part.sheet, child: sheet),
      if (drawing != null) LayoutId(id: _Part.drawing, child: drawing!),
      LayoutId(
        id: _Part.foot,
        // From the bottom, so what is cut on the smallest screen is the
        // heading and not the numbers.
        child: SingleChildScrollView(reverse: true, child: foot),
      ),
    ],
  );
}

enum _Part { sheet, drawing, foot }

class _Delegate extends MultiChildLayoutDelegate {
  _Delegate({required this.draws});

  final bool draws;

  /// The sheet is never squeezed under this: its heads and two lifts.
  static const double _leastSheet = 118;

  /// A sheet with less than this to scroll in takes the drawing's room too.
  static const double _roomySheet = 166;

  @override
  void performLayout(Size size) {
    final least = math.min(_leastSheet, size.height * 0.4);
    final foot = layoutChild(
      _Part.foot,
      BoxConstraints(
        minWidth: size.width,
        maxWidth: size.width,
        maxHeight: size.height - least,
      ),
    );
    final room = size.height - foot.height;
    final spare = room - SessionLayout.leastDrawing;
    final sheet = layoutChild(
      _Part.sheet,
      BoxConstraints(
        minWidth: size.width,
        maxWidth: size.width,
        maxHeight: draws && spare >= _roomySheet ? spare : room,
      ),
    );
    positionChild(_Part.sheet, Offset.zero);
    if (draws) {
      final left = room - sheet.height;
      layoutChild(
        _Part.drawing,
        BoxConstraints.tight(
          Size(size.width, left >= SessionLayout.leastDrawing - 1 ? left : 0),
        ),
      );
      positionChild(_Part.drawing, Offset(0, sheet.height));
    }
    positionChild(_Part.foot, Offset(0, size.height - foot.height));
  }

  @override
  bool shouldRelayout(_Delegate old) => old.draws != draws;
}
