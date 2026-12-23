import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../domain/plan_shape.dart';
import '../domain/race_day.dart';
import '../domain/runner_profile.dart';
import '../domain/training_plan.dart';
import 'plan_page_bar.dart';
import 'plan_volume_line.dart';
import 'plan_weeks_table.dart';

/// The plan **arc**, shown in full so the runner sees what they've committed to
/// (plan-generation.md): every week's phase, distance and long run, with the
/// easier weeks and the taper visible at a glance. Tapping a week opens its
/// sessions.
///
/// Weeks go by number here and not by date: this takes a skeleton, which is a
/// plan before it has a day to start on. `PlanBlockScreen` is the same weeks
/// once it has.
class PlanArcScreen extends StatelessWidget {
  const PlanArcScreen({
    super.key,
    required this.skeleton,
    required this.profile,
    this.onOpenWeek,
    this.todayCard,
    this.onReplacePlan,
    this.unit = UnitSystem.metric,
  });

  final PlanSkeleton skeleton;
  final RunnerProfile profile;
  final void Function(SkeletonWeek week)? onOpenWeek;

  /// An optional card (today's session) shown above the arc.
  final Widget? todayCard;

  /// Starts a fresh plan, superseding this one. Null hides the action — a goal
  /// or an injury can make a plan obsolete long before its event, and without
  /// this the only route to a new plan is deleting the account.
  final VoidCallback? onReplacePlan;

  final UnitSystem unit;

  @override
  Widget build(BuildContext context) {
    final List<SkeletonWeek> weeks = skeleton.weeks;
    final List<PlanWeekGroup> groups = PlanWeekGroup.of(
      weeks,
      progresses: shapeOf(profile).progresses,
    );
    final double? goalMeters = profile.goalDistanceMeters;
    final Distance? goal = goalMeters == null
        ? null
        : Distance.meters(goalMeters);
    // Null for a profile with no time trial, or a zero in one: the prediction
    // divides by both.
    final Duration? projected = expectedRaceTime(profile);

    return Scaffold(
      backgroundColor: AppColors.ground,
      appBar: planPageBar(
        'Your plan',
        actions: <Widget>[
          if (onReplacePlan != null)
            AppIconButton(
              icon: Icons.autorenew,
              tooltip: 'Start a new plan',
              onPressed: onReplacePlan,
            ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.only(
            top: AppSpacing.sm,
            bottom: AppSpacing.xxl + MediaQuery.paddingOf(context).bottom,
          ),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screen,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (goal != null)
                    Text(
                      '${goal.format(unit, fractionDigits: goal.kilometers >= 10 ? 0 : 1)} goal',
                      style: AppType.title,
                    ),
                  const SizedBox(height: 2),
                  Text(
                    projected == null
                        ? '${weeks.length} weeks.'
                        : '${weeks.length} weeks. Projected '
                              '${projected.hoursMinutesSeconds}.',
                    style: AppType.text(16, color: AppColors.textSoft),
                  ),
                  const SizedBox(height: 18),
                  PlanVolumeLine(weeks: weeks, unit: unit),
                ],
              ),
            ),
            ?todayCard,
            for (final (int i, PlanWeekGroup group)
                in groups.indexed) ...<Widget>[
              const SizedBox(height: 28),
              Entrance(
                index: i + 1,
                child: PlanWeeksTable(
                  group: group,
                  unit: unit,
                  kindOf: (week) => week.isDeload ? 'Deload' : null,
                  onOpenWeek: onOpenWeek,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
