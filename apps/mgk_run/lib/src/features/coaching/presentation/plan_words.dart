import 'package:mgk_units/mgk_units.dart';

import '../../recording/domain/run_summary.dart';
import '../domain/plan_headline.dart';
import '../domain/plan_shape.dart';
import '../domain/race_day.dart';
import '../domain/readiness.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import 'session_labels.dart';

/// What the Plan tab and the screens behind it say about dates and weeks.
///
/// Presentation only. What a plan is, and where the runner is in it, is worked
/// out in the domain; this puts it in the words the 2.0.0 screens use.

/// "11 to 17 January", or "28 December to 3 January" across two months.
String weekSpan(DateTime monday) => _span(monday, monthLongName);

/// "11 to 17 Jan": the same where there is less room.
String shortWeekSpan(DateTime monday) => _span(monday, monthShortName);

String _span(DateTime monday, String Function(int month) name) {
  final DateTime sunday = addDays(monday, 6);
  final String to = '${sunday.day} ${name(sunday.month)}';
  return monday.month == sunday.month
      ? '${monday.day} to $to'
      : '${monday.day} ${name(monday.month)} to $to';
}

/// "January".
String monthLongName(int month) =>
    dayAndLongDate(DateTime(2027, month)).split(' ').last;

/// Whether [day] is one of the seven that start on [monday].
bool isInWeekOf(DateTime monday, DateTime day) {
  final int days = daysBetweenDates(monday, day);
  return days >= 0 && days < 7;
}

/// The race, when the plan stops before the week it is in.
///
/// Race plans built on a Monday before 2.0.0 did (ADR-0052), and were left as
/// they were saved. Null for every other plan.
DateTime? raceAfterPlan(StoredPlan plan) {
  final DateTime? race = plan.profile.eventDate;
  if (race == null || shapeOf(plan.profile) != PlanShape.block) return null;
  final int day = daysBetweenDates(plan.startDate, race);
  return day >= plan.skeleton.weeks.length * 7 ? race : null;
}

/// What stands under the last week of a plan its race is not in.
String raceAfterPlanLine(DateTime race, DateTime today) =>
    'Race day ${daysBetweenDates(today, race) < 0 ? 'was' : 'is'} '
    "${_raceDate(race, today)}, after the plan's last week.";

/// "Sunday 28 February", with the year once it is not this one.
String _raceDate(DateTime race, DateTime today) =>
    '${dayAndLongDate(race)}${race.year == today.year ? '' : ' ${race.year}'}';

/// What the plan is for, and where the runner is in it, as the Plan tab says
/// it: "Half marathon", then "Sunday 28 February." and "Week 6 of 12."
///
/// The facts are [planHeadline]'s. A race is given as its date rather than as
/// a number of days, which Today counts down.
({String goal, List<String> position}) planTitle(
  StoredPlan plan,
  DateTime today, {
  UnitSystem unit = UnitSystem.metric,
  List<RunSummary> runs = const <RunSummary>[],
}) {
  final PlanHeadline headline = planHeadline(
    plan,
    today,
    unit: unit,
    completedThisPlan: turnedUpCount(plan, runs, now: today),
    readiness: assessReadiness(plan.profile, runs, now: today),
  );
  final List<String> parts = headline.position.split(' · ');
  final DateTime? race = shapeOf(plan.profile) == PlanShape.block
      ? plan.profile.eventDate
      : null;
  if (race != null) {
    final int days = daysBetweenDates(today, race);
    if (days > 1) parts[0] = _raceDate(race, today);
    // A plan that stopped short of its race has no week for today to be in.
    if (days >= 0 && plan.hasEndedBy(today)) {
      parts[parts.length - 1] =
          'all ${plan.skeleton.weeks.length} weeks are behind you';
    }
  }
  return (
    goal: headline.goal,
    position: <String>[
      for (final String part in parts)
        '${part[0].toUpperCase()}${part.substring(1)}.',
    ],
  );
}

/// What kind of week [slot] is, in a word or two. Null when there is nothing to
/// say: a rhythm's weeks are all the same week.
String? weekKind(StoredPlan plan, SkeletonWeek slot) {
  if (!shapeOf(plan.profile).progresses) return null;
  if (raceWeekdayIn(plan, slot) != null) return 'Race week';
  return slot.isDeload ? 'Deload' : phaseLabel(slot.phase);
}

/// What stands under "Race day": the race by name, and the time to expect on a
/// line of its own.
///
/// On one line with the name it broke wherever the row ran out, which on most
/// phones left "min" by itself. The spaces inside the time do not break, so
/// larger text cannot do it either. Null when there is nothing to say.
String? raceLines(RaceDayEntry race, {String after = ''}) {
  final Duration? time = race.expected;
  final List<String> lines = <String>[
    ?race.raceName,
    if (time != null)
      'About ${aboutRaceTime(time).replaceAll(' ', '\u00A0')}$after',
  ];
  return lines.isEmpty ? null : lines.join('\n');
}

/// A distance as a screen reader says it: "6 kilometres", "1 mile".
String sayDistance(String figure, UnitSystem unit) {
  final String word = unit.isMetric ? 'kilometre' : 'mile';
  return '$figure ${figure == '1' ? word : '${word}s'}';
}
