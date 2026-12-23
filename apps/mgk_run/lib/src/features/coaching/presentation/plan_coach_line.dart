import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../recording/domain/run_summary.dart';
import '../domain/plan_shape.dart';
import '../domain/race_day.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import 'session_labels.dart';

/// What the coach says about this week on Plan, and the question pressing it
/// writes.
///
/// **The one place the words come from**, as `todayCoachLine` is for Today.
/// For now they are worked out from the plan and need no network. A line the
/// coach has written for the week replaces the return value here and nothing
/// about the layout.
///
/// Every one of them is a fact about the plan or the log. Null when there is
/// none worth a line: a race already run, which Today is asking about.
({String line, String question})? planCoachLine(
  StoredPlan plan, {
  required TrainingWeek? week,
  required DateTime today,
  List<RunSummary> runs = const <RunSummary>[],
}) {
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
      line: 'Less running from here, so that you start the race fresh.',
      question: 'Why am I running less now?',
    );
  }

  final PlannedSession? long = week?.runs
      .where((s) => s.kind == SessionKind.long)
      .firstOrNull;
  if (long != null &&
      long.weekday >= today.weekday &&
      _isLongestYet(plan, long, runs, today)) {
    return (
      line:
          '${long.weekday == today.weekday ? 'Today' : weekdayLongName(long.weekday)}'
          ' is your longest run so far.',
      question:
          'How should I run '
          "${long.weekday == today.weekday ? "today's" : "${weekdayLongName(long.weekday)}'s"}"
          ' long run?',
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
    ...?week?.runs.where((s) => s.kind.isHard && s.weekday >= today.weekday),
  ];
  if (hard.length == 1) {
    final bool now = hard.single.weekday == today.weekday;
    return (
      line:
          '${now ? 'Today' : weekdayLongName(hard.single.weekday)} is the hard '
          'one. Keep the other days easy.',
      question: aboutTheWeek,
    );
  }
  return (
    line: 'Keep the easy days easy, and the week looks after itself.',
    question: aboutTheWeek,
  );
}

/// Whether [long] is further than anything on the log and anything the runner
/// said they had run when the plan was built.
bool _isLongestYet(
  StoredPlan plan,
  PlannedSession long,
  List<RunSummary> runs,
  DateTime today,
) {
  if (long.distanceMeters <= plan.profile.longestRecentMeters) return false;
  return !runs.any((run) => run.distanceMeters >= long.distanceMeters);
}

/// [planCoachLine] as the coach's bar. Pressing it opens the Coach tab with
/// the question written and **not sent**.
class PlanCoachLine extends StatelessWidget {
  const PlanCoachLine({super.key, required this.says, required this.onTap});

  final ({String line, String question}) says;
  final void Function(String question) onTap;

  @override
  Widget build(BuildContext context) =>
      CoachBar(line: says.line, onTap: () => onTap(says.question));
}
