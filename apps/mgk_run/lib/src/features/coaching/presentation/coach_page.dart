import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../home/presentation/keyboard_watch.dart';
import '../../home/presentation/tab_photo_ground.dart';

/// The Coach tab's ground and title, whatever the tab is showing under them.
///
/// The dimmed photograph, the C and "Coach" at the top, and room at the foot
/// for the shell's tabs. The conversation, the door and the permission step
/// all stand on it, so moving from one to the next changes the words and not
/// the screen.
class CoachPage extends StatelessWidget {
  const CoachPage({super.key, required this.child, this.trailing});

  final Widget child;

  /// At the right of the title: the way back to earlier conversations.
  final Widget? trailing;

  /// The gap between the last thing on the page and the tabs.
  static const double _aboveTabs = 14;

  @override
  Widget build(BuildContext context) {
    final EdgeInsets safe = MediaQuery.paddingOf(context);

    return Material(
      color: AppColors.ground,
      child: TabPhotoGround(
        child: Padding(
          padding: EdgeInsets.only(
            top: math.max(safe.top - 10, 10),
            bottom: KeyboardWatch.isUp(context)
                ? AppSpacing.md
                : IconTabBar.heightOf(context) + _aboveTabs,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                // The button's own margin is its touch target, so the row ends
                // nearer the edge than the text does.
                padding: const EdgeInsets.only(
                  left: AppSpacing.screen,
                  right: 12,
                ),
                child: ConstrainedBox(
                  // The button's height, held with or without one, so the title
                  // does not move from one state of the tab to the next.
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: <Widget>[
                      const CoachBadge(size: 30),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Coach',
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
