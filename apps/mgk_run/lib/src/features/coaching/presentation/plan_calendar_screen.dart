import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../domain/plan_builder.dart';
import '../domain/plan_headline.dart';
import '../domain/race_day.dart';
import '../domain/session_status.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import 'plan_page_bar.dart';
import 'plan_screen.dart' show kPlannedWeekHorizon;
import 'plan_words.dart';
import 'session_labels.dart';
import 'week_calendar.dart';

/// Every week of the block as a calendar, scrolled through.
///
/// The Plan tab shows only the week the runner is in; this is where the rest
/// lives. Opening on the current week rather than at week one, because a runner
/// eleven weeks in does not want to scroll past eleven weeks they have run.
///
/// **Weeks past the horizon are drawn back, not withheld.** Sessions firm up
/// about a week ahead, so week nine's Tuesday is a projection — the runner can
/// see it, and can see that it is provisional, which is more honest than either
/// hiding it or presenting it as settled.
///
/// **This week is where the list starts, and not somewhere it is scrolled to.**
/// The weeks already run are laid out upwards from it ([CustomScrollView]'s
/// center), so it is at the top whatever the height of a week, which changes
/// with the size of the text. It used to be guessed at 208 points, and from
/// week 13 at larger text, or week 81 at the default, the calendar opened
/// somewhere else.
class PlanCalendarScreen extends StatelessWidget {
  const PlanCalendarScreen({
    super.key,
    required this.plan,
    required this.weeks,
    this.now,
    this.statusFor,
    this.onOpenWeek,
    this.unit = UnitSystem.metric,
  });

  final StoredPlan plan;

  /// The sessions for each week index. Weeks absent from this map are shown as
  /// their skeleton shape rather than invented on the spot.
  final Map<int, TrainingWeek> weeks;

  final DateTime? now;

  /// Status for a weekday of the *current* week.
  final SessionStatus? Function(int weekday)? statusFor;

  final void Function(SkeletonWeek slot, int weekday)? onOpenWeek;
  final UnitSystem unit;

  static const Key _fromThisWeek = ValueKey<String>('from this week');

  @override
  Widget build(BuildContext context) {
    final DateTime today = now ?? DateTime.now();
    final bool started = plan.hasStartedBy(today);
    // The day the calendar is read from: today once the plan has started, its
    // first day before then (ADR-0034), so a rhythm does not open on the last
    // week of a cycle it has not begun.
    final DateTime anchor = started ? today : plan.startDate;
    final int current = plan.weekIndexOn(anchor);
    final int total = plan.skeleton.weeks.length;
    final DateTime? race = raceAfterPlan(plan);

    Widget week(int index, {required int arrives}) => Entrance(
      index: arrives,
      child: _week(
        plan.skeleton.weeks[index - 1],
        current: current,
        started: started,
        anchor: anchor,
        today: today,
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.ground,
      appBar: planPageBar('Your calendar'),
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          center: _fromThisWeek,
          slivers: <Widget>[
            // Upwards from this week: the first of these is last week.
            SliverList.builder(
              itemCount: current - 1,
              itemBuilder: (context, i) => week(current - 1 - i, arrives: 0),
            ),
            SliverList.builder(
              key: _fromThisWeek,
              itemCount: total - current + 1,
              itemBuilder: (context, i) => week(current + i, arrives: i),
            ),
            SliverToBoxAdapter(
              child: Container(
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: AppColors.hairline)),
                ),
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.md,
                  AppSpacing.screen,
                  AppSpacing.xxl + MediaQuery.paddingOf(context).bottom,
                ),
                child: race == null
                    ? null
                    : Text(raceAfterPlanLine(race, today), style: AppType.body),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _week(
    SkeletonWeek slot, {
    required int current,
    required bool started,
    required DateTime anchor,
    required DateTime today,
  }) {
    final DateTime monday = plan.dateFor(
      weekIndex: slot.index,
      weekday: 1,
      on: anchor,
    );
    final bool isCurrent = slot.index == current;
    // By the date: a plan that stopped the week before its race is still on
    // its last week in race week, and that week is not this one.
    final bool isThisWeek = isCurrent && started && isInWeekOf(monday, today);
    final bool beyondHorizon = slot.index > current + kPlannedWeekHorizon - 1;

    return WeekCalendar(
      // Not yet materialised: draw the deterministic fill so a future week is
      // a shape rather than a blank. It is marked provisional, which is what
      // makes showing it honest. Race week as race week, which the plain fill
      // does not know it is.
      week: weeks[slot.index] ?? draftWeekFor(plan, slot),
      raceWeekday: raceWeekdayIn(plan, slot),
      weekStart: monday,
      today: isThisWeek ? today : null,
      statusFor: isThisWeek ? statusFor : null,
      dimmed: beyondHorizon,
      title: isCurrent && !started
          ? planStartsLabel(plan.startDate)
          : '${isThisWeek ? 'This week, ' : ''}${weekSpan(monday)}',
      subtitle: weekSubtitle(
        plan,
        slot,
        unit: unit,
        provisional: beyondHorizon,
        week: weeks[slot.index],
      ),
      unit: unit,
      onTapDay: onOpenWeek == null
          ? null
          : (weekday) => onOpenWeek!(slot, weekday),
    );
  }
}
