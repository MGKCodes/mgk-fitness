import 'package:mgk_units/mgk_units.dart';
import '../../profile/domain/runner_stats.dart';
import '../../recording/domain/best_effort.dart';
import '../../recording/domain/run_split.dart';
import '../../recording/domain/run_summary.dart';
import 'drawn_week.dart';
import 'coach_lookup.dart';
import 'prescribed_distance.dart';
import 'race_day.dart' show raceWeekdayIn;
import 'stored_plan.dart';
import 'training_plan.dart';
import 'training_prose.dart';

// **The answers to the coach's lookups, as prose.** Each is a plain function
// from what is stored to what is said, with no clock, no database and no chat
// in it, so the same four can answer an outside assistant later
// (`docs/run-2.0.0.md`, section 8).
//
// What goes into one goes to the AI provider, so it is **a fixed list and
// nothing else**:
//
//  * a run: its day, distance, time, average pace, the pace of each split, the
//    effort out of 10, and that it was a race and its official time;
//  * the plan: each session's kind, distance, steps and target paces, strength
//    days, race day, the week's phase and volume;
//  * records: the best time at each standard distance, the longest run and the
//    fastest average pace.
//
// Never a note, a race's name, the runner's own label for a run or a session,
// a route or a place, a heart rate, calories, cadence, steps taken, a device,
// an id or the runner's name. `RunSummary` carries several of those.
// `the_lookups_send_a_fixed_list_test.dart` fills them all in and looks.

/// What is said when the phone could not read what was asked for. Not "there
/// were none": the coach would pass that on as a fact.
const String lookupUnreadable =
    'That could not be read from the phone just now, so it is not known.';

/// The longest range whose runs are given one at a time. Past it they are given
/// by the week: a coach asked about a season wants its shape, and a run a day
/// for three months does not fit in an answer.
const int listedRangeDays = 28;

/// Whether [from] to [to] is short enough to give a run at a time.
bool isListedRange(DateTime from, DateTime to) =>
    daysBetweenDates(from, to) < listedRangeDays;

/// A run, with the two things about it that its summary does not hold.
class RunAsAsked {
  const RunAsAsked(this.run, {this.splits = const <RunSplit>[], this.effort});

  final RunSummary run;
  final List<RunSplit> splits;

  /// Out of 10, or null when they gave none.
  final int? effort;
}

/// `get_run`: the running on [date], earliest first in [ran], and the session
/// set for it.
///
/// [week] is the plan week [date] is in, or null when it is not on the phone.
/// [planUnread] says the plan itself would not load, which is not the same as
/// there being none.
String dayAnswer({
  required DateTime date,
  required List<RunAsAsked> ran,
  required DateTime today,
  StoredPlan? plan,
  TrainingWeek? week,
  bool planUnread = false,
  UnitSystem unit = UnitSystem.metric,
}) {
  final isToday = daysBetweenDates(date, today) == 0;
  // The server knows the time, so this is a phone whose clock is behind.
  final isAhead = daysBetweenDates(today, date) > 0;
  if (isAhead && ran.isEmpty) {
    return 'Nothing is recorded on this phone for that date.';
  }
  final when = isToday
      ? 'today, ${dateWords(date, today)}'
      : 'on ${dateWords(date, today)}';
  final opening = '${_capital(when)}${isToday ? ',' : ''} they ran';

  final runs = switch (ran.length) {
    0 => isToday ? 'They have not run yet $when.' : 'They did not run $when.',
    1 => '$opening ${_detail(ran.single, unit)}',
    _ => <String>[
      '$opening ${_times(ran.length)}.',
      for (final (i, one) in ran.indexed)
        'Run ${i + 1} was ${_detail(one, unit)}',
    ].join('\n'),
  };
  return _fit(
    <String>[
      runs,
      if (!isAhead)
        ?_setFor(
          date,
          <RunSummary>[for (final one in ran) one.run],
          plan: plan,
          week: week,
          planUnread: planUnread,
          today: today,
          unit: unit,
        ),
    ].join('\n'),
  );
}

String _detail(RunAsAsked one, UnitSystem unit) {
  final effort = one.effort;
  return <String>[
    '${runProse(one.run, unit)}.',
    // The brief's rule: splits a correction has left behind are not this run's.
    if (splitsFit(one.splits, one.run)) ?splitsLine(one.splits, unit),
    ?_effortSaid(effort),
  ].join(' ');
}

/// Null for a run nobody scored, and for a score that is not one.
String? _effortSaid(int? effort) =>
    effort != null && effort >= 1 && effort <= 10
    ? 'They put the effort at $effort out of 10.'
    : null;

/// Whether the sessions stored for [date]'s week are still the ones it had.
///
/// A rhythm keeps one set of sessions for each week number, used every time
/// that week comes round. So they are those of the cycle [today] is in, and a
/// change made now would otherwise be told as what was set months ago.
bool keepsWhatWasSet(StoredPlan plan, DateTime date, DateTime today) {
  DateTime cycle(DateTime on) =>
      plan.dateFor(weekIndex: 1, weekday: DateTime.monday, on: on);
  return daysBetweenDates(cycle(date), cycle(today)) == 0;
}

String? _setFor(
  DateTime date,
  List<RunSummary> ran, {
  required StoredPlan? plan,
  required TrainingWeek? week,
  required bool planUnread,
  required DateTime today,
  required UnitSystem unit,
}) {
  final isToday = daysBetweenDates(date, today) == 0;
  if (planUnread) return 'What was set for the day could not be read.';
  if (plan == null) return null;
  if (!plan.hasStartedBy(date)) {
    return 'Their current plan had not started by then.';
  }
  if (plan.hasEndedBy(date)) return 'Their plan was over by then.';
  if (!keepsWhatWasSet(plan, date, today)) {
    return 'Their plan comes round again, and what was set for that day is no '
        'longer kept.';
  }
  final day = isToday ? 'today' : 'that day';
  if (raceWeekdayIn(plan, plan.weekOn(date)) == date.weekday) {
    return isToday
        ? 'Today is race day in their plan.'
        : 'It was race day in their plan.';
  }
  if (week == null) return 'What was set for the day is not on the phone.';

  final asked = week.runOn(date.weekday);
  final strength = week.support.any((s) => s.weekday == date.weekday);
  if (asked == null) {
    return strength
        ? 'Strength was set for $day, and no run.'
        : 'Nothing was set for $day.';
  }
  final match = matchProse(
    ran,
    asked,
    unit,
    soFar: isToday && isShortOf(asked, ran, unit),
  );
  return <String>[
    'The session set for $day: ${sessionProse(asked, unit, withSteps: true)}',
    if (strength) 'Strength was set as well.',
    if (match != null) ...<String>[match, distanceOnly],
  ].join(' ');
}

/// `list_runs`: the runs from [from] to [to], out of the whole log.
///
/// Up to [listedRangeDays] days they are given a run at a time, unless there
/// are so many that they would not fit. Otherwise by the week.
///
/// [efforts] is out of 10, by run id. It is said of a run given on its own, and
/// left out of a week.
String rangeAnswer({
  required DateTime from,
  required DateTime to,
  required List<RunSummary> runs,
  required DateTime today,
  Map<String, int> efforts = const <String, int>{},
  UnitSystem unit = UnitSystem.metric,
}) {
  final within = <RunSummary>[
    for (final run in runs)
      if (daysBetweenDates(from, run.startedAt) >= 0 &&
          daysBetweenDates(run.startedAt, to) >= 0)
        run,
  ]..sort((a, b) => a.startedAt.compareTo(b.startedAt));
  final span = daysBetweenDates(from, to) == 0
      ? 'On ${dateWords(from, today)}'
      : 'From ${spanWords(from, to, today, withWeekdays: true)}';
  if (within.isEmpty) {
    return daysBetweenDates(today, to) > 0
        ? 'Nothing is recorded on this phone '
              '${span[0].toLowerCase()}${span.substring(1)}.'
        : '$span they did not run.';
  }

  final opening =
      '$span they ran ${_times(within.length)}, ${_inAll(within, unit)}.';
  if (isListedRange(from, to)) {
    final listed = <String>[
      opening,
      for (final run in within)
        <String>[
          '${dateWords(run.startedAt, today)}: ${runProse(run, unit)}.',
          ?_effortSaid(efforts[run.id]),
        ].join(' '),
    ].join('\n');
    if (listed.length <= maxLookupAnswerChars) return listed;
  }

  final weeks = <String>[];
  for (
    var monday = mondayOf(from);
    daysBetweenDates(monday, to) >= 0;
    monday = addDays(monday, 7)
  ) {
    // Only the days asked about, so a week the range cuts in half is not read
    // as a light one.
    final sunday = addDays(monday, 6);
    final start = daysBetweenDates(monday, from) > 0 ? from : monday;
    final end = daysBetweenDates(to, sunday) > 0 ? to : sunday;
    final these = <RunSummary>[
      for (final run in within)
        if (daysBetweenDates(start, run.startedAt) >= 0 &&
            daysBetweenDates(run.startedAt, end) >= 0)
          run,
    ];
    final days = spanWords(start, end, today);
    weeks.add(
      these.isEmpty
          ? daysBetweenDates(today, start) > 0
                ? '$days: nothing recorded.'
                : '$days: no runs.'
          : these.length == 1
          ? '$days: 1 run, of ${_total(these, unit)}.'
          : '$days: ${these.length} runs, ${_total(these, unit)} in all, the '
                'longest ${covered(_longest(these), unit)}.',
    );
  }
  return _fit(
    <String>['$opening By the week, Monday to Sunday:', ...weeks].join('\n'),
  );
}

/// `get_week`: week [number] of the current plan, and what was run against it.
///
/// [sessions] is null when that week is not on the phone, which for a week to
/// come is ordinary: they are written as they come near.
String weekAnswer({
  required int number,
  required StoredPlan? plan,
  required List<RunSummary> runs,
  required DateTime today,
  TrainingWeek? sessions,
  UnitSystem unit = UnitSystem.metric,
}) {
  if (plan == null) {
    return 'They have no plan at the moment, so there is no week $number.';
  }
  final total = plan.skeleton.weeks.length;
  if (number < 1 || number > total) {
    return 'The plan has no week $number. It is $total '
        '${total == 1 ? 'week' : 'weeks'} long.';
  }

  final slot = plan.skeleton.weeks[number - 1];
  final drawn = weekAsDrawn(plan, slot, stored: sessions, unit: unit);
  final monday = lookupWeekStart(plan, number, today);
  final gone = daysBetweenDates(monday, today);
  final isOver = gone >= 7;
  final isNow = gone >= 0 && !isOver;
  final verb = isOver ? 'was' : 'is';
  final opening =
      'Week $number of $total of their plan, '
      '${spanWords(monday, addDays(monday, 6), today, withWeekdays: true)}'
      '${isNow ? ', which is this week' : ''}. It $verb '
      '${slot.isDeload ? 'a deload week' : '${phaseWord(slot.phase)} week'} '
      'of about ${spokenDistance(Distance.meters(drawn.volumeMeters), unit)}.';

  if (sessions == null) {
    final ran = <RunSummary>[
      for (final run in runs)
        if (daysBetweenDates(monday, run.startedAt) case >= 0 && < 7) run,
    ];
    return <String>[
      opening,
      isOver || isNow
          ? 'Its sessions are not on the phone.'
          : drawn.longRunMeters <= 0
          ? 'It has no long run. Its sessions have not been written yet.'
          : 'Its long run is about '
                '${spokenDistance(Distance.meters(drawn.longRunMeters), unit)}. '
                'Its sessions have not been written yet.',
      if (ran.isNotEmpty)
        'They ran ${_times(ran.length)} in it, ${_inAll(ran, unit)}.',
    ].join(' ');
  }

  String write(Set<int> stepless) {
    final week = weekProse(
      plan: plan,
      slot: slot,
      week: sessions,
      monday: monday,
      runs: runs,
      today: today,
      unit: unit,
      steplessDays: stepless,
    );
    return <String>[
      '$opening Day by day.${week.compared ? ' $distanceOnly' : ''}',
      ...week.lines,
      isNow ? week.soFar : week.inAll,
    ].join('\n');
  }

  final whole = write(const <int>{});
  if (whole.length <= maxLookupAnswerChars) return whole;
  return _fit(write(const <int>{1, 2, 3, 4, 5, 6, 7}));
}

/// The Monday of week [number], in the cycle [today] is in for a plan whose
/// weeks come round again.
DateTime lookupWeekStart(StoredPlan plan, int number, DateTime today) =>
    plan.dateFor(
      weekIndex: number,
      weekday: DateTime.monday,
      on: plan.hasStartedBy(today) ? today : plan.startDate,
    );

/// `get_records`: the bests in [stats], which is what You is drawn from.
String recordsAnswer(RunnerStats stats, {UnitSystem unit = UnitSystem.metric}) {
  if (stats.isEmpty) return 'They have not logged any runs, so none yet.';

  final held = <String>[];
  final without = <String>[];
  for (final meters in kRecordDistancesMeters) {
    final name = raceName(meters) ?? formatPrescribed(meters, unit);
    // "Half marathon" inside a sentence, and "5K" as it is.
    final said = name.startsWith(RegExp(r'\d')) ? name : name.toLowerCase();
    final best = stats.bestEffortAt(meters);
    best == null ? without.add(said) : held.add('$said in ${clockTime(best)}');
  }
  final longest = stats.longestRunMeters;
  final fastest = stats.fastestPaceSecondsPerKm;
  return _fit(
    <String>[
      if (held.isNotEmpty) ...<String>[
        'Their best ${held.length == 1 ? 'time' : 'times'} so far: '
            '${listed(held)}.',
        '${held.length == 1 ? 'It' : 'Each'} is the quickest unbroken stretch '
            'of that distance inside a run, except in a race, which counts as '
            'its own time.',
      ],
      if (without.isNotEmpty) 'They have no time yet for the ${_or(without)}.',
      if (stats.hasRecordlessRuns)
        'Some of their longer runs count towards none of these, because the '
            'phone did not follow them from start to finish.',
      if (longest != null) 'Their longest run is ${covered(longest, unit)}.',
      if (fastest != null)
        'Their fastest average pace over a whole run is '
            '${Pace.secondsPerKilometer(fastest).format(unit)}.',
    ].join(' '),
  );
}

String _fit(String text) => wholeSentences(text, maxLookupAnswerChars);

String _total(List<RunSummary> runs, UnitSystem unit) =>
    coveredInAll(runs.map((r) => r.distanceMeters), unit);

/// "25.1 km in all", or for one run only its distance.
String _inAll(List<RunSummary> runs, UnitSystem unit) =>
    '${_total(runs, unit)}${runs.length == 1 ? '' : ' in all'}';

double _longest(List<RunSummary> runs) => runs.fold<double>(
  0,
  (most, r) => r.distanceMeters > most ? r.distanceMeters : most,
);

String _times(int n) => switch (n) {
  1 => 'once',
  2 => 'twice',
  _ => '$n times',
};

String _or(List<String> items) => items.length == 1
    ? items.single
    : '${items.sublist(0, items.length - 1).join(', ')} or ${items.last}';

String _capital(String text) => '${text[0].toUpperCase()}${text.substring(1)}';
