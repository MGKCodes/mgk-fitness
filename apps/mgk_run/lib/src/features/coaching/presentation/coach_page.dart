import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../home/presentation/keyboard_watch.dart';

/// The Coach tab's ground and title, whatever the tab is showing under them.
///
/// The dimmed photograph, the C and "Coach" at the top, and room at the foot
/// for the shell's tabs. The conversation, the door and the permission step
/// all stand on it, so moving from one to the next changes the words and not
/// the screen.
///
/// A conversation read back stands on it too, pushed over the tabs: [title] is
/// then the day it was had, and [onBack] puts the way back where the C is.
class CoachPage extends StatelessWidget {
  const CoachPage({
    super.key,
    required this.child,
    this.trailing,
    this.title = 'Coach',
    this.onBack,
  });

  final Widget child;
  final String title;

  /// Set on a page pushed over the tabs, which leaves no room for them.
  final VoidCallback? onBack;

  /// At the right of the title: the way back to earlier conversations.
  final Widget? trailing;

  static const ImageProvider _photo = AssetImage(
    'assets/images/backgrounds/summary.jpg',
  );

  /// The gap between the last thing on the page and the tabs.
  static const double _aboveTabs = 14;

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);
    final EdgeInsets safe = MediaQuery.paddingOf(context);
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

    return Material(
      color: AppColors.ground,
      child: PhotoGround(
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
        child: Padding(
          padding: EdgeInsets.only(
            top: math.max(safe.top - 10, 10),
            bottom: onBack != null
                ? screenFoot(context)
                : KeyboardWatch.isUp(context)
                ? AppSpacing.md
                : IconTabBar.heightOf(context) + _aboveTabs,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                // The button's own margin is its touch target, so the row ends
                // nearer the edge than the text does.
                padding: EdgeInsets.only(
                  left: onBack == null ? AppSpacing.screen : 12,
                  right: 12,
                ),
                child: ConstrainedBox(
                  // The button's height, held with or without one, so the title
                  // does not move from one state of the tab to the next.
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: <Widget>[
                      if (onBack case final VoidCallback back)
                        BackButton(onPressed: back)
                      else ...<Widget>[
                        const CoachBadge(size: 30),
                        const SizedBox(width: 11),
                      ],
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: AppType.text(18, weight: FontWeight.w600),
                          ),
                        ),
                      ),
                      ?trailing,
                    ],
                  ),
                ),
              ),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lets a conversation on a [CoachPage] run out before it reaches the title
/// above it and whatever is below, instead of being cut off by them.
///
/// **Gone before the title, not at it.** Words that only finish fading at the
/// title's own edge are still half there beside it, and the two read as one
/// line on top of another. So the top [_clear] of the page shows nothing but
/// the ground, and the fade ends there.
///
/// [padding] is what the scrolling content leaves at each end, so nothing is
/// faded once it has been scrolled to.
class CoachFade extends StatelessWidget {
  const CoachFade({super.key, required this.child});

  static const double _clear = 8;
  static const double _top = 36;
  static const double _bottom = AppSpacing.screen;

  static const EdgeInsets padding = EdgeInsets.fromLTRB(
    AppSpacing.screen,
    _top,
    AppSpacing.screen,
    _bottom,
  );

  final Widget child;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (Rect box) {
      double at(double y) =>
          box.height <= 0 ? 0 : (y / box.height).clamp(0.0, 0.5);
      return LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const <Color>[
          Color(0x00000000),
          Color(0x00000000),
          Color(0xFF000000),
          Color(0xFF000000),
          Color(0x00000000),
        ],
        stops: <double>[0, at(_clear), at(_top), 1 - at(_bottom), 1],
      ).createShader(box);
    },
    child: child,
  );
}

/// A statement at the foot of a [CoachPage], and what can be done about it.
///
/// Every state of the tab that is not a conversation: the door, the permission
/// step, and a build with no coach in it. It scrolls, so a small phone with
/// large text loses nothing.
class CoachStatement extends StatelessWidget {
  const CoachStatement({
    super.key,
    this.title,
    required this.detail,
    this.actions = const <Widget>[],
  });

  final String? title;
  final String detail;

  /// Top to bottom, the one to press first.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => ConversationView(
    anchor: ConversationAnchor.bottom,
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.screen,
      AppSpacing.xl,
      AppSpacing.screen,
      0,
    ),
    children: <Widget>[
      if (title case final String title) ...<Widget>[
        Semantics(
          header: true,
          child: Text(
            title,
            style: AppType.text(
              26,
              weight: FontWeight.w600,
              tracking: -0.5,
              line: 32,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      Text(
        detail,
        style: AppType.text(16, color: AppColors.textBody, line: 24),
      ),
      if (actions.isNotEmpty) const SizedBox(height: AppSpacing.xl),
      for (int i = 0; i < actions.length; i++) ...<Widget>[
        if (i > 0) const SizedBox(height: 10),
        actions[i],
      ],
    ],
  );
}
