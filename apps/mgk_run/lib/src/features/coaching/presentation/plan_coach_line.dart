import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../recording/domain/run_summary.dart';
import '../domain/plan_shape.dart';
import '../domain/prescribed_distance.dart';
import '../domain/race_day.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import 'session_labels.dart';
import 'coach_reportable.dart';

/// What the coach says about this week on Plan, and the question pressing it
/// writes.
///
/// **The one place the words come from**, as `todayCoachLine` is for Today.
/// They are worked out from the plan and need no network. A line the coach has
/// written for the week takes their place on the screen (`PlanScreen.coachLine`),
/// and the question stays this one.
///
/// Every one of them is a fact about the plan or the log, and a session already
/// run is spoken of as run. Null when there is none worth a line: a week still
/// being read, or a race already run, which Today is asking about.
({String line, String question})? planCoachLine(
  StoredPlan plan, {
  required TrainingWeek? week,
  required DateTime today,
  List<RunSummary> runs = const <RunSummary>[],
  UnitSystem unit = UnitSystem.metric,
}) {
  // Still being read. What could be said without it might not be what is said
  // a moment later, and a line that changes under the eye reads as a mistake.
  if (week == null) return null;
  if (!plan.hasStartedBy(today)) {
    return (
      line:
          'Your plan asks nothing of you until ${dayAndDate(plan.startDate)}.',
      question: 'What should I do before my plan starts?',
    );
  }
  final PlanShape shape = shapeOf(plan.profile);
  final DateTime? race = shape == PlanShape.block
      ? plan.profile.eventDate
      : null;
  if (race != null && daysBetweenDates(today, race) < 0) return null;

  const String aboutTheWeek = 'What should I focus on this week?';
  final SkeletonWeek slot = plan.weekOn(today);

  if (plan.hasEndedBy(today)) {
    return race == null
        ? null
        : (
            line: 'The training is done. What is left is the race.',
            question: 'What should I do between now and my race?',
          );
  }
  if (!shape.progresses) {
    return (
      line: 'The same shape every week, for as long as you want it.',
      question: 'Is my week still the right one for me?',
    );
  }
  if (race != null && daysBetweenDates(today, race) == 0) {
    // Once there is a run today the race may be behind them, and advice about
    // the start of it is no use.
    return runs.any((r) => daysBetweenDates(r.startedAt, today) == 0)
        ? null
        : (
            line: 'Race day. Start slower than feels right.',
            question: 'How should I pace my race today?',
          );
  }
  if (raceWeekdayIn(plan, slot) != null) {
    return (
      line: 'Race week. Less running, so that you start fresh.',
      question: 'How should I run the days before my race?',
    );
  }
  if (slot.phase == Phase.taper) {
    return (
      line: race != null
          ? 'Less running from here, so that you start the race fresh.'
          // The coach can lay out a taper for a distance with no date on it.
          : 'Less running from here. The build is behind you.',
      question: 'Why am I running less now?',
    );
  }

  final PlannedSession? now = week.runOn(today.weekday);
  final bool done = now != null && _isDone(now, runs, today, unit);
  // Some of it run and not all: neither done nor still to come, so nothing is
  // said about today.
  final bool begun = runs.any(
    (run) => daysBetweenDates(run.startedAt, today) == 0,
  );

  if (done && now.kind == SessionKind.long) {
    return (
      line: _wasLongestYet(plan, runs, today)
          ? "Today's long run is done, your longest so far. Eat, drink and rest."
          : "Today's long run is done. Eat, drink and rest.",
      question: "How should I recover from today's long run?",
    );
  }
  final PlannedSession? long = week.runs
      .where((s) => s.kind == SessionKind.long && s.weekday >= today.weekday)
      .firstOrNull;
  if (long != null &&
      !(begun && long.weekday == today.weekday) &&
      _isLongestYet(plan, long, runs)) {
    return long.weekday == today.weekday
        ? (
            line: 'Today is your longest run so far.',
            question: "How should I run today's long run?",
          )
        : (
            line:
                '${weekdayLongName(long.weekday)} will be your longest run so '
                'far.',
            question:
                "How should I run ${weekdayLongName(long.weekday)}'s long run?",
          );
  }
  if (slot.isDeload) {
    return (
      line: 'An easier week, on purpose. It is where the training settles in.',
      question: 'Why is this week easier?',
    );
  }
  if (slot.easyOnly) {
    return (
      line: 'Easy running only, until the build starts.',
      question: 'What are the base weeks for?',
    );
  }
  final List<PlannedSession> hard = <PlannedSession>[
    ...week.runs.where((s) => s.kind.isHard),
  ];
  final List<PlannedSession> left = <PlannedSession>[
    ...hard.where(
      (s) =>
          s.weekday > today.weekday || (s.weekday == today.weekday && !begun),
    ),
  ];
  if (done && now.kind.isHard) {
    return (
      line: left.isNotEmpty
          ? "Today's hard run is done. Keep it easy until "
                '${weekdayLongName(left.first.weekday)}.'
          : week.runs.any((s) => s.weekday > today.weekday)
          ? "Today's hard run is done. Nothing else this week is hard."
          : "Today's hard run is done, and it was the last of the week.",
      question: 'What should I do after a hard run?',
    );
  }
  if (left.length == 1) {
    final String day = left.single.weekday == today.weekday
        ? 'Today'
        : weekdayLongName(left.single.weekday);
    return (
      // "Left" when the week had others: the table above still shows them.
      line:
          '$day is the hard one${hard.length > 1 ? ' left' : ''}. Keep the '
          'other days easy.',
      question: aboutTheWeek,
    );
  }
  return (
    line: 'Keep the easy days easy, and the week looks after itself.',
    question: aboutTheWeek,
  );
}

/// Whether what was run on [today] is [session] done, or more than done.
///
/// By [fulfils], as the rest of the app reads a day, so 13.9 of 14 kilometres
/// is a long run finished. Further than was asked is finished too.
bool _isDone(
  PlannedSession session,
  List<RunSummary> runs,
  DateTime today,
  UnitSystem unit,
) {
  final double ran = runs
      .where((run) => daysBetweenDates(run.startedAt, today) == 0)
      .fold<double>(0, (sum, run) => sum + run.distanceMeters);
  return fulfils(session, ran, unit: unit) ||
      (ran > 0 && ran > session.distanceMeters);
}

/// Whether [long] is further than anything on the log and anything the runner
/// said they had run when the plan was built.
bool _isLongestYet(
  StoredPlan plan,
  PlannedSession long,
  List<RunSummary> runs,
) {
  if (long.distanceMeters <= plan.profile.longestRecentMeters) return false;
  return !runs.any((run) => run.distanceMeters >= long.distanceMeters);
}

/// Whether a run on [today] was further than every one before it.
bool _wasLongestYet(StoredPlan plan, List<RunSummary> runs, DateTime today) {
  double most(Iterable<RunSummary> of) =>
      of.fold<double>(0, (far, run) => math.max(far, run.distanceMeters));
  bool isToday(RunSummary run) => daysBetweenDates(run.startedAt, today) == 0;
  return most(runs.where(isToday)) >
      math.max(
        plan.profile.longestRecentMeters,
        most(runs.where((run) => !isToday(run))),
      );
}

/// [planCoachLine] as the coach's bar. Pressing it opens the Coach tab with
/// the question written and **not sent**.
class PlanCoachLine extends StatelessWidget {
  const PlanCoachLine({
    super.key,
    required this.says,
    required this.onTap,
    this.isWritten = false,
  });

  /// Whether the coach wrote the line, and not the app.
  final bool isWritten;
  final ({String line, String question}) says;
  final void Function(String question) onTap;

  @override
  Widget build(BuildContext context) => CoachReportable(
    reply: isWritten ? says.line : null,
    child: CoachBar(line: says.line, onTap: () => onTap(says.question)),
  );
}
