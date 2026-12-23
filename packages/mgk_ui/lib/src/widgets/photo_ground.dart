import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// One step of a scrim: how far down it is, from 0 to 1, and how solid the
/// ground is there.
typedef ScrimStop = (double at, double strength);

/// A photograph across the top of a screen, fading into the ground the rest of
/// the screen stands on.
///
/// Where `PhotoBackdrop` is one faint treatment for every screen, this one is
/// placed: direction F leads with the photograph, so each screen says which
/// part of it shows, how strongly, and where the fade falls under the text.
///
/// The photograph covers a box as wide as the screen and [height] tall, from
/// the top edge. [alignment] picks which part survives the crop and [zoom]
/// enlarges it. Below the box is [ground]. End [scrim] on a strength of 1 when
/// [height] is short of the screen, or the photograph stops in a line.
///
/// The photograph and the scrim are decoration: a screen reader sees only
/// [child]. If the image cannot be loaded, the ground is left.
class PhotoGround extends StatelessWidget {
  const PhotoGround({
    super.key,
    required this.image,
    required this.scrim,
    this.child,
    this.height,
    this.alignment = Alignment.topCenter,
    this.zoom = 1,
    this.opacity = 1,
    this.ground = AppColors.ground,
  }) : assert(zoom >= 1, 'Under 1 the photograph would not fill its box.');

  final ImageProvider image;

  /// Top to bottom, in order.
  final List<ScrimStop> scrim;

  final Widget? child;

  /// Null fills the screen.
  final double? height;

  final Alignment alignment;
  final double zoom;
  final double opacity;
  final Color ground;

  /// The gradient a scrim is drawn with, for anything else that has to fade
  /// into the same ground, such as a map.
  static LinearGradient gradient(Color ground, List<ScrimStop> stops) {
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: <Color>[
        for (final ScrimStop stop in stops) ground.withValues(alpha: stop.$2),
      ],
      stops: <double>[for (final ScrimStop stop in stops) stop.$1],
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget photo = ClipRect(
      child: FractionallySizedBox(
        widthFactor: zoom,
        heightFactor: zoom,
        alignment: alignment,
        child: Opacity(
          opacity: opacity,
          child: Image(
            image: image,
            fit: BoxFit.cover,
            alignment: alignment,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      ),
    );

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ColoredBox(color: ground),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: height,
          bottom: height == null ? 0 : null,
          child: photo,
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          // One further than the photograph, so its last row of pixels cannot
          // show as a line on a screen of fractional density.
          height: height == null ? null : height! + 1,
          bottom: height == null ? 0 : null,
          child: DecoratedBox(
            decoration: BoxDecoration(gradient: gradient(ground, scrim)),
          ),
        ),
        ?child,
      ],
    );
  }
}
