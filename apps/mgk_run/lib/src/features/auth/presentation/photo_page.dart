import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// A page that leads with its photograph: the picture from the top edge, the
/// words and the buttons at the foot, on a ground of their own.
///
/// The welcome and the sign-in. The words carry their ground with them,
/// feathered into the photograph over [_feather] points, so however tall they
/// grow (a small phone, large text, the keyboard) they are never read off the
/// bright part of the picture.
///
/// [bar] stays where it is while the rest scrolls, so the way back is always
/// there.
class PhotoPage extends StatefulWidget {
  const PhotoPage({
    super.key,
    required this.photo,
    required this.children,
    this.bar,
  });

  /// Placed by the screen: which part of the picture shows, and how strongly.
  final PhotoGround photo;

  /// At the top, clear of the status bar. Null leaves its room empty.
  final Widget? bar;

  /// Top to bottom, ending at the foot of the screen.
  final List<Widget> children;

  /// So little height for the size of the text that the page closes its gaps up
  /// to keep its heading in view: the first iPhone SE, or an ordinary phone at
  /// one and a half times.
  static bool isShort(BuildContext context) =>
      MediaQuery.sizeOf(context).height <
      620 * MediaQuery.textScalerOf(context).scale(16) / 16;

  @override
  State<PhotoPage> createState() => _PhotoPageState();
}

class _PhotoPageState extends State<PhotoPage> {
  static const double _feather = 110;

  /// The words fill the page and scroll. All that is left of the photograph is
  /// a strip behind the bar, which cuts the runner off at the neck, so it steps
  /// back.
  bool _full = false;

  bool _onMetrics(ScrollMetricsNotification notice) {
    // Not a text field's own scrolling.
    if (notice.depth != 0) return false;
    final bool full = notice.metrics.maxScrollExtent > 0;
    if (full != _full) setState(() => _full = full);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // Read here, above the scaffold, which hides the keyboard from its body.
    // The keyboard has its own edge, so there is no indicator to clear.
    final double foot = MediaQuery.viewInsetsOf(context).bottom > 0
        ? AppSpacing.md
        : screenFoot(context, least: PhotoPage.isShort(context) ? 12 : 20);

    return Scaffold(
      backgroundColor: widget.photo.ground,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          // Out of the body's own box, so the keyboard does not move it.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: MediaQuery.sizeOf(context).height,
            child: AnimatedOpacity(
              opacity: _full ? 0.35 : 1,
              duration: AppMotion.base,
              child: widget.photo,
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PageBar(child: widget.bar),
              Expanded(
                child: FadeUnderBar(
                  child: LayoutBuilder(
                    builder: (context, box) => NotificationListener<ScrollMetricsNotification>(
                      onNotification: _onMetrics,
                      // Clipped here, because a page that only just fits does not
                      // clip itself, and its ground would run up over the bar.
                      child: ClipRect(
                        child: SingleChildScrollView(
                          // Anchored to the foot: with the keyboard up, the field
                          // being typed in and its button stay in view and the head
                          // is what scrolls away.
                          reverse: true,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: box.maxHeight,
                            ),
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: _onItsGround(foot),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _onItsGround(double foot) => Stack(
    clipBehavior: Clip.none,
    children: <Widget>[
      Positioned(
        left: 0,
        right: 0,
        top: -_feather,
        bottom: 0,
        child: IgnorePointer(
          child: LayoutBuilder(
            builder: (context, box) => DecoratedBox(
              decoration: BoxDecoration(
                gradient: PhotoGround.gradient(widget.photo.ground, <ScrimStop>[
                  const (0, 0),
                  (_feather * 0.5 / box.maxHeight, 0.4),
                  (math.min(1, _feather / box.maxHeight), 0.86),
                  (math.min(1, (_feather + 60) / box.maxHeight), 1),
                  const (1, 1),
                ]),
              ),
            ),
          ),
        ),
      ),
      PageColumn(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.screen,
            FadeUnderBar.extent,
            AppSpacing.screen,
            foot,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: widget.children,
          ),
        ),
      ),
    ],
  );
}

/// The column a page's words and buttons keep to: clear of the notch when the
/// phone is on its side, and no wider than [width] of content, in the middle.
/// Upright, no phone is wide enough for it to change anything.
///
/// The margins at each side belong to what is in it.
class PageColumn extends StatelessWidget {
  const PageColumn({super.key, required this.child});

  final Widget child;

  /// What is left for the content between the margins.
  static const double width = 400;

  @override
  Widget build(BuildContext context) {
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    return Padding(
      padding: EdgeInsets.only(left: safe.left, right: safe.right),
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: width + 2 * AppSpacing.screen,
          ),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    );
  }
}

/// The row at the top of a page with no app bar: the same place and height as
/// the title of the Coach and You tabs, so going from one to another moves
/// nothing.
class PageBar extends StatelessWidget {
  const PageBar({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      top: math.max(MediaQuery.paddingOf(context).top - 10, 10),
    ),
    child: PageColumn(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: child,
      ),
    ),
  );
}

/// Fades what scrolls as it passes under a [PageBar].
///
/// A mask, not a strip of colour: there is a photograph behind, and a strip
/// would be seen against it. Leave [extent] at the top of the content, so
/// nothing is faded once it has been scrolled to.
class FadeUnderBar extends StatelessWidget {
  const FadeUnderBar({super.key, required this.child});

  final Widget child;

  /// Under the bar, where nothing shows at all. Words that only finish fading
  /// at the title's own edge are still half there beside it. The same as
  /// `CoachFade`, which also fades the foot of the page; these pages end in
  /// buttons, or in the field being typed in.
  static const double _clear = 8;

  static const double extent = _clear + AppSpacing.xl;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (Rect box) => const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: <Color>[Color(0x00000000), Color(0x00000000), Color(0xFF000000)],
      stops: <double>[0, _clear / extent, 1],
    ).createShader(Rect.fromLTWH(0, 0, box.width, extent)),
    child: child,
  );
}
