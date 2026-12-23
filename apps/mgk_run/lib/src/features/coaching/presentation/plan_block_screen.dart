import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../domain/plan_builder.dart';
import '../domain/plan_headline.dart';
import '../domain/plan_shape.dart';
import '../domain/prescribed_distance.dart';
import '../domain/race_day.dart';
import '../domain/readiness.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import 'plan_page_bar.dart';
import 'plan_volume_line.dart';
import 'plan_weeks_table.dart';
import 'plan_words.dart';

/// The whole block, week by week.
///
/// **Grouped by phase, not listed flat.** Sixteen undifferentiated rows is a
/// wall; four groups of about four weeks is a story — build, back off, build
/// higher, taper. The grouping is the design: it is what lets a runner see the
/// plan rather than read it.
///
/// Every week here is a *shape*, never a session list. Sessions firm up about a
/// week ahead (see `kPlannedWeekHorizon`), so putting a Tuesday threshold on
/// week nine would present a guess as a commitment.
///
/// **The week is the plan, and this is the background to it.** It is reached by
/// pressing the race at the top of the Plan tab, which is the line that raises
/// the question ("Week 3 of 9") in the first place.
class PlanBlockScreen extends StatelessWidget {
  const PlanBlockScreen({
    super.key,
    required this.plan,
    this.weeks = const <int, TrainingWeek>{},
    this.now,
    this.unit = UnitSystem.metric,
    this.readiness,
  });

  final StoredPlan plan;

  /// The sessions of the weeks that have been filled in, by week number. Only
  /// race week is read from them: see [_raceWeek].
  final Map<int, TrainingWeek> weeks;

  final DateTime? now;
  final UnitSystem unit;

  /// How ready the runner already is for what they are training towards, read
  /// from the run log rather than from the profile they typed months ago.
  ///
  /// Optional because this screen is perfectly coherent without it, and null is
  /// what a caller with no log to read should pass rather than a guess. When it
  /// is here, [planOutlook] can ask the question the old card asked — a horizon
  /// runner who could already run the distance is told so, and asked whether it
  /// is worth entering something.
  final Readiness? readiness;

  @override
  Widget build(BuildContext context) {
    final DateTime today = now ?? DateTime.now();
    final List<SkeletonWeek> weeks = plan.skeleton.weeks;
    // No week is the runner's own before the plan starts, or once it has
    // stopped short of its race.
    final int? current = plan.hasStartedBy(today) && !plan.hasEndedBy(today)
        ? plan.weekIndexOn(today)
        : null;
    final bool progresses = shapeOf(plan.profile).progresses;
    final List<SkeletonWeek> listed = <SkeletonWeek>[
      for (final SkeletonWeek week in weeks)
        raceWeekdayIn(plan, week) == null ? week : _raceWeek(week),
    ];
    final List<PlanWeekGroup> groups = PlanWeekGroup.of(
      listed,
      progresses: progresses,
    );
    final DateTime? race = raceAfterPlan(plan);
    // Written in the domain, because a rhythm has no peak and nothing to taper
    // into. Readiness is handed in rather than derived, because it is read
    // from the run log and this screen is given a plan.
    final PlanOutlook outlook = planOutlook(
      plan,
      weeks: this.weeks,
      unit: unit,
      readiness: readiness,
    );
    // A cycle's dates are read off today; before it starts, off its start.
    final DateTime anchor = plan.hasStartedBy(today) ? today : plan.startDate;

    return Scaffold(
      backgroundColor: AppColors.ground,
      appBar: planPageBar(outlook.title),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.only(
            top: AppSpacing.md,
            bottom: AppSpacing.xxl + MediaQuery.paddingOf(context).bottom,
          ),
          children: <Widget>[
            _inset(
              Entrance(
                child: PlanVolumeLine(
                  weeks: weeks,
                  // The line keeps its dot at the end of a plan that is over.
                  currentIndex: plan.hasStartedBy(today)
                      ? plan.weekIndexOn(today)
                      : null,
                  unit: unit,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            // What the line is doing, in a sentence.
            _inset(
              Entrance(
                index: 1,
                child: Text(outlook.caption, style: AppType.body),
              ),
            ),
            // A rhythm has no length and nothing to count down to.
            if (progresses) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              _inset(
                Entrance(
                  index: 2,
                  child: _Summary(
                    plan: plan,
                    weeks: listed,
                    today: today,
                    unit: unit,
                  ),
                ),
              ),
            ],
            for (final (int i, PlanWeekGroup group)
                in groups.indexed) ...<Widget>[
              const SizedBox(height: 28),
              Entrance(
                index: 3 + i,
                child: PlanWeeksTable(
                  group: group,
                  unit: unit,
                  currentIndex: current,
                  pastThrough: plan.hasEndedBy(today) ? weeks.length : null,
                  mondayOf: (week) => plan.dateFor(
                    weekIndex: week.index,
                    weekday: 1,
                    on: anchor,
                  ),
                  kindOf: (week) => raceWeekdayIn(plan, week) != null
                      ? 'Race week, before the race'
                      : week.isDeload
                      ? 'Deload'
                      : null,
                ),
              ),
            ],
            if (race != null) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              _inset(Text(raceAfterPlanLine(race, today), style: AppType.body)),
            ],
          ],
        ),
      ),
    );
  }

  /// Race week as the running before the race, which is what the week on the
  /// Plan tab and the calendar both say it is.
  ///
  /// The plan's own figure for it still has a long run in it, whose place the
  /// race takes, so this screen asked for ten kilometres more of the same week
  /// than the other two did.
  SkeletonWeek _raceWeek(SkeletonWeek slot) {
    final TrainingWeek week = weeks[slot.index] ?? draftWeekFor(plan, slot);
    final double shown = week.runs.fold<double>(
      0,
      (sum, s) => sum + prescribedValue(s.distanceMeters, unit),
    );
    return SkeletonWeek(
      index: slot.index,
      phase: slot.phase,
      volumeMeters: unit.isMetric
          ? Distance.kilometers(shown).meters
          : Distance.miles(shown).meters,
      longRunMeters: 0,
      isDeload: slot.isDeload,
      easyOnly: slot.easyOnly,
    );
  }

  static Widget _inset(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
    child: child,
  );
}

/// How long the plan is, how far it comes to, and how long is left.
class _Summary extends StatelessWidget {
  const _Summary({
    required this.plan,
    required this.weeks,
    required this.today,
    required this.unit,
  });

  final StoredPlan plan;
  final List<SkeletonWeek> weeks;
  final DateTime today;
  final UnitSystem unit;

  @override
  Widget build(BuildContext context) {
    // Null when there is no race to count down to. A horizon has a line worth
    // reading and no deadline attached to it.
    final DateTime? event = plan.profile.eventDate;
    final int? days = event == null ? null : daysBetweenDates(today, event);

    // Two lines when they do not fit on one.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: AppSpacing.md,
      runSpacing: 2,
      children: <Widget>[
        Text(
          '${weeks.length} weeks, ${totalOfWeeks(weeks, unit)} in all',
          style: AppType.text(15, weight: FontWeight.w600),
        ),
        Text(
          // Zero is a day rather than a quantity. A date that has gone is
          // stated flatly, and as a date rather than as a race that was run:
          // until the runner says so the app does not know which.
          switch (days) {
            null => 'No date set',
            0 => 'Race day',
            1 => 'Tomorrow',
            < 0 => 'After race day',
            _ => '$days days to go',
          },
          style: AppType.text(15, color: AppColors.textLabel),
        ),
      ],
    );
  }
}
