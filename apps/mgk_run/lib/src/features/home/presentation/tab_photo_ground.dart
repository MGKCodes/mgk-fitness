import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// The dimmed photograph the Coach and You tabs stand on.
///
/// One widget for both, so going from one tab to the other changes the page
/// and not the room, on every size of phone.
class TabPhotoGround extends StatelessWidget {
  const TabPhotoGround({super.key, required this.child});

  final Widget child;

  static const ImageProvider _photo = AssetImage(
    'assets/images/backgrounds/summary.jpg',
  );

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);
    // Where the approved design puts the photograph: 1688 tall on a screen 390
    // wide, 330 of it off the top and 392.3 off the left. As a crop, that is a
    // zoom and the share of the overhang that falls on each side. Clamped for
    // a shape of screen the design was not drawn on.
    final double scale = screen.width / 390;
    final double photoHeight = 1688 * scale;
    final double photoWidth = photoHeight * 768 / 1344;
    final double left = 300 * scale + (photoWidth - 780 * scale) / 2;
    final double top = 330 * scale;
    double along(double off, double overhang) =>
        overhang <= 0 ? 0 : (2 * off / overhang - 1).clamp(-1.0, 1.0);

    return PhotoGround(
      image: _photo,
      // The screen's height, not the box's: the photograph stays where it is
      // when the keyboard takes the bottom of the page.
      height: screen.height,
      zoom: math.max(1, photoHeight / screen.height),
      alignment: Alignment(
        along(left, photoWidth - screen.width),
        along(top, photoHeight - screen.height),
      ),
      opacity: 0.5,
      scrim: const <ScrimStop>[(0, 0.4), (0.34, 0.78), (0.56, 1), (1, 1)],
      child: child,
    );
  }
}
