import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../motion/press_scale.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_type.dart';
import 'floating_nav_bar.dart';
import 'walkthrough.dart';

/// The room to leave at the foot of a screen: the home indicator's inset, or
/// [least] on a phone that has none.
double screenFoot(BuildContext context, {double least = 20}) =>
    math.max(MediaQuery.paddingOf(context).bottom, least);

/// The tabs of direction F: an icon over its name, straight on the screen's
/// own ground with no bar behind them.
///
/// Takes the same destinations as [FloatingNavBar], so an app moves from one
/// to the other without rewriting its list and a walkthrough still finds each
/// tab. Brightness and weight mark the chosen one.
///
/// It pads its own foot for the home indicator. Content that scrolls behind it
/// leaves [heightOf] at its end.
///
/// A tab named in [unread] carries a dot beside its icon and is announced with
/// [unreadLabel], so something new behind a tab is told to a screen reader and
/// not only shown.
class IconTabBar extends StatelessWidget {
  const IconTabBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.destinations,
    this.unread = const <int>{},
    this.unreadLabel = 'New',
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<NavPillDestination> destinations;

  /// The indexes of the tabs with something new behind them.
  final Set<int> unread;

  /// What a screen reader says after the name of a tab in [unread].
  final String unreadLabel;

  /// One tab, icon and name together.
  static const double tabHeight = 52;
  static const double _top = 6;

  /// The room the bar takes, home indicator included.
  static double heightOf(BuildContext context) =>
      _top + tabHeight + screenFoot(context);

  @override
  Widget build(BuildContext context) {
    // Names stop growing where a phone's own tab bar stops: past this they
    // would not fit under four icons.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          _top,
          AppSpacing.md,
          screenFoot(context),
        ),
        child: Row(
          children: <Widget>[
            for (int i = 0; i < destinations.length; i++)
              Expanded(
                child: WalkthroughTarget(
                  id: destinations[i].walkthroughId,
                  child: _IconTab(
                    destination: destinations[i],
                    selected: i == selectedIndex,
                    unreadLabel: unread.contains(i) ? unreadLabel : null,
                    onTap: () => onSelected(i),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _IconTab extends StatelessWidget {
  const _IconTab({
    required this.destination,
    required this.selected,
    required this.unreadLabel,
    required this.onTap,
  });

  final NavPillDestination destination;
  final bool selected;

  /// Null when there is nothing new behind this tab.
  final String? unreadLabel;
  final VoidCallback onTap;

  static const double _dot = 7;

  @override
  Widget build(BuildContext context) {
    final Color color = selected ? AppColors.textPrimary : AppColors.textLabel;
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      value: unreadLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: PressScale(
        onTap: onTap,
        child: ColoredBox(
          // The space around the icon is part of the target.
          color: Colors.transparent,
          child: SizedBox(
            height: IconTabBar.tabHeight,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Icon(
                      selected ? destination.selectedIcon : destination.icon,
                      size: 22,
                      color: color,
                    ),
                    if (unreadLabel != null)
                      const Positioned(
                        top: -2,
                        right: -5,
                        child: SizedBox.square(
                          dimension: _dot,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.textPrimary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  destination.label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                  style: AppType.text(
                    13,
                    weight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
