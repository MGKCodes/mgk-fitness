import 'dart:math' as math;

import 'package:mgk_units/mgk_units.dart';
import '../../recording/domain/run_split.dart';
import '../../recording/domain/run_summary.dart';
import '../presentation/session_labels.dart' show kindLabel;
// The words and figures the runner sees on the screen, so the coach cannot
// give a rep or a range in different ones.
import '../presentation/session_steps_table.dart'
    show formatPaceRange, formatStepDistance, repeatLabel;
import 'pace_model.dart';
import 'prescribed_distance.dart';
import 'race_day.dart' show raceWeekdayIn;
import 'session_effort.dart';
import 'stored_plan.dart';
import 'training_plan.dart';
import 'week_progress.dart';

// **How training is said to the coach**: a session, a run, a week, in the
// runner's own units. The brief and the answers to lookups are both written
// from here, so the coach never reads the same run put two ways.
//
// Nothing here takes a note, a name, a heart rate or a route. The runs it is
// handed carry some of those; only the day, distance, time, pace, splits, and
// that a run was a race and its official time are read off them.

/// What a run being "the distance asked for" does not say, said wherever a run
/// is set beside its session.
const String distanceOnly =
    'A run is checked against its session by distance only. Whether they ran '
    'the steps as set is not known, so ask.';

/// "Monday 21 December", with the year when it is not [today]'s.
String dateWords(DateTime date, DateTime today) =>
    '${weekdayWord(date.weekday)} ${_dayAndMonth(date, today)}';

/// "14 to 20 December", or "Monday 14 to Sunday 20 December" [withWeekdays].
/// A single day is only itself.
String spanWords(
  DateTime from,
  DateTime to,
  DateTime today, {
  bool withWeekdays = false,
}) {
  String day(DateTime d) => withWeekdays ? '${weekdayWord(d.weekday)} ' : '';
  final end = '${day(to)}${_dayAndMonth(to, today)}';
  if (daysBetweenDates(from, to) == 0) return end;
  final start = from.year != to.year
      ? '${from.day} ${monthWord(from.month)} ${from.year}'
      : from.month != to.month
      ? '${from.day} ${monthWord(from.month)}'
      : '${from.day}';
  // Across a new year both ends carry theirs, whichever of them is this year.
  final year = from.year != to.year && to.year == today.year
      ? ' ${to.year}'
      : '';
  return '${day(from)}$start to $end$year';
}

String _dayAndMonth(DateTime date, DateTime today) =>
    '${date.day} ${monthWord(date.month)}'
    '${date.year == today.year ? '' : ' ${date.year}'}';

/// As many whole sentences of [text] as fit in [room], which may be none.
String wholeSentences(String text, int room) {
  if (room <= 0) return '';
  if (text.length <= room) return text;
  // Looked for in the whole text and not in the part that fits, or the point
  // in "12.5 km" would pass for a full stop when the room ran out after it.
  final end = text.lastIndexOf(RegExp(r'[.!?](?=\s|$)'), room - 1);
  return end < 0 ? '' : text.substring(0, end + 1);
}

/// "Monday, Tuesday and Saturday" — days in the runner's language.
String dayList(List<int> weekdays) {
  final words = weekdays.map(weekdayWord).toList();
  if (words.length == 1) return words.single;
  return '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}';
}

String monthWord(int month) => const <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
][month - 1];

String weekdayWord(int weekday) => const <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
][weekday - 1];

/// What a day asked for: "Threshold run, 10 km. 2 km easy to warm up, then
/// 5 × 1 km at 4:33 to 4:43 /km, and 90 seconds of jogging after each, then
/// 1.5 km easy to cool down."
///
/// A session of one step has its pace beside its distance and no second
/// sentence. One with no steps, which is any stored before 2.0.0, is its name
/// and its distance.
String sessionProse(
  PlannedSession session,
  UnitSystem unit, {
  required bool withSteps,
}) {
  final name = kindLabel(session.kind);
  if (session.distanceMeters <= 0) return '$name, no distance set.';
  final distance = formatPrescribed(session.distanceMeters, unit);
  final steps = session.steps;
  if (steps.length == 1) {
    final only = steps.single;
    final pace = only is SingleStep ? only.pace : null;
    return '$name, $distance'
        '${pace == null ? '' : ' at ${_range(pace, unit)}'}'
        // The event is the whole distance, so there is no warm-up in it.
        '${session.kind == SessionKind.timeTrial ? ', with a warm-up first that is not part of the $distance' : ''}'
        '.';
  }
  if (steps.isEmpty || !withSteps) return '$name, $distance.';
  return '$name, $distance. '
      '${steps.map((s) => _step(s, unit)).join(', then ')}.';
}

String _step(SessionStep step, UnitSystem unit) => switch (step) {
  // An easy end gets no range. The app shows none either: it would be a
  // target nobody should be chasing.
  SingleStep(role: StepRole.warmUp) => '${_length(step, unit)} easy to warm up',
  SingleStep(role: StepRole.coolDown) =>
    '${_length(step, unit)} easy to cool down',
  SingleStep() => '${_length(step, unit)}${_manner(step, unit)}',
  RepeatStep(:final work, :final recovery) =>
    '${repeatLabel(step, unit)}${_manner(work, unit)}, '
        'and ${_length(recovery, unit)} of jogging after each',
};

String _length(SingleStep step, UnitSystem unit) {
  final time = step.duration;
  if (time == null) return formatStepDistance(step.distanceMeters!, unit);
  if (time.inSeconds < 120) return '${time.inSeconds} seconds';
  final seconds = time.inSeconds % 60;
  return '${time.inMinutes} minutes${seconds == 0 ? '' : ' $seconds'}';
}

/// The pace range where there is one, and the effort in words where the
/// runner's paces are not known.
String _manner(SingleStep step, UnitSystem unit) {
  final pace = step.pace;
  return pace == null
      ? ', ${effortFor(step.effort).label.toLowerCase()}'
      : ' at ${_range(pace, unit)}';
}

String _range(PaceBand band, UnitSystem unit) =>
    '${formatPaceRange(band, unit)} ${unit.paceSuffix}';

/// Whether [ran] has made a start on [asked] and not got there.
bool isShortOf(PlannedSession asked, List<RunSummary> ran, UnitSystem unit) {
  if (ran.isEmpty || asked.distanceMeters <= 0) return false;
  if (_answers(asked, ran, unit)) return false;
  return _metres(ran) < prescribedMeters(asked.distanceMeters, unit);
}

/// Whether a day's runs were the distance [asked] for, any one of them or all
/// of them together.
bool _answers(PlannedSession asked, List<RunSummary> ran, UnitSystem unit) =>
    fulfils(asked, _metres(ran), unit: unit) ||
    ran.any((r) => fulfils(asked, r.distanceMeters, unit: unit));

double _metres(List<RunSummary> runs) =>
    runs.fold<double>(0, (sum, r) => sum + r.distanceMeters);

/// One run: "8 km in 44:08 at 5:31 /km", with [raceProse] after it for a race.
String runProse(RunSummary run, UnitSystem unit) {
  final pace = paceOf(run);
  return '${covered(run.distanceMeters, unit)} in ${clockTime(run.duration)}'
      '${pace == null ? '' : ' at ${pace.format(unit)}'}${raceProse(run)}';
}

/// " (a race, official time 24:50)" for a race, and nothing for another run.
///
/// The figures before it are the phone's, which reads long in a race. A record
/// is kept at the official time (ADR-0049), so without this the coach is given
/// one race at two times. Never the race's name.
String raceProse(RunSummary run) {
  final race = run.race;
  if (race == null) return '';
  final official = race.officialTime;
  return official == null
      ? ' (a race)'
      : ' (a race, official time ${clockTime(official)})';
}

/// What was run on a day, and whether it was the distance [asked] for.
///
/// [soFar] is a day that is not over: a short run this morning may be the
/// first of two, so it is a start and not a session missed.
String ranProse(
  List<RunSummary> ran,
  PlannedSession? asked,
  UnitSystem unit, {
  required bool soFar,
}) {
  final runs = listed(<String>[for (final run in ran) runProse(run, unit)]);
  final match = matchProse(ran, asked, unit, soFar: soFar);
  if (match == null) return 'They ran $runs.';
  // One run and its verdict are one sentence.
  if (ran.length == 1 && match.startsWith('That ') && !soFar) {
    return 'They ran $runs, which ${match.substring('That '.length)}';
  }
  return 'They ran $runs. $match';
}

/// Whether a day's runs were the distance [asked] for, as a sentence of its
/// own. Null when no distance was asked for.
String? matchProse(
  List<RunSummary> ran,
  PlannedSession? asked,
  UnitSystem unit, {
  required bool soFar,
}) {
  if (asked == null || asked.distanceMeters <= 0 || ran.isEmpty) return null;
  final inAll = coveredInAll(ran.map((r) => r.distanceMeters), unit);
  if (soFar) {
    return "That is $inAll of today's "
        '${formatPrescribed(asked.distanceMeters, unit)} so far.';
  }
  final verdict = _answers(asked, ran, unit)
      ? 'counts as the distance asked for'
      : 'is off the distance asked for';
  if (ran.length == 1) return 'That $verdict.';
  if (ran.any((r) => fulfils(asked, r.distanceMeters, unit: unit))) {
    return 'One of those on its own $verdict.';
  }
  return 'Their ${ran.length == 2 ? 'two' : ran.length} runs '
      'that day come to $inAll, which $verdict.';
}

/// A plan week in sentences, and what was counted on the way.
class WeekProse {
  const WeekProse({
    required this.lines,
    required this.compared,
    required this.soFar,
    required this.inAll,
  });

  /// A line to a day with anything on it, then one naming the days without.
  final List<String> lines;

  /// Some run was set beside its session, so [distanceOnly] has to be said.
  final bool compared;

  /// What has been run and what is left, for a week under way.
  final String soFar;

  /// What was run and what was set, for a week that is over, or what is set in
  /// one still to come.
  final String inAll;
}

/// [week] a day at a time: what was asked, step by step, and what was run.
///
/// [slot] is the plan's own entry for it and [monday] the day it begins, which
/// may be behind, around or ahead of [today]. The days in [steplessDays] are
/// given without their steps.
WeekProse weekProse({
  required StoredPlan plan,
  required SkeletonWeek slot,
  required TrainingWeek week,
  required DateTime monday,
  required List<RunSummary> runs,
  required DateTime today,
  required UnitSystem unit,
  Set<int> steplessDays = const <int>{},
}) {
  final asRun = weekAsRun(
    week: week,
    weekStart: monday,
    now: today,
    runs: runs,
  );
  final raceDay = raceWeekdayIn(plan, slot);

  final lines = <String>[];
  final empty = <int>[];
  var compared = false;
  var shortToday = false;
  var raceToCome = false;
  for (final day in asRun.days) {
    final isRace = day.weekday == raceDay;
    final asked = isRace ? null : day.prescribed;
    final strength = week.support.any((s) => s.weekday == day.weekday);
    final ran = runsOn(day.date, runs);
    if (!isRace && asked == null && !strength && ran.isEmpty) {
      empty.add(day.weekday);
      continue;
    }

    final isToday = daysBetweenDates(today, day.date) == 0;
    if (isRace) raceToCome = ran.isEmpty && !day.hasPassed;
    final stillOut = isToday && asked != null && isShortOf(asked, ran, unit);
    shortToday = shortToday || stillOut;
    final sentences = <String>[
      if (isRace) 'Race day.',
      if (asked != null)
        sessionProse(
          asked,
          unit,
          withSteps: !steplessDays.contains(day.weekday),
        ),
      if (strength)
        asked == null && !isRace ? 'Strength.' : 'Strength as well.',
      if (!isRace && asked == null && !strength) 'Nothing was set.',
      if (ran.isNotEmpty)
        ranProse(ran, asked, unit, soFar: stillOut)
      else if ((asked != null || isRace) && day.hasPassed)
        'No run is logged for it.'
      else if ((asked != null || isRace) && isToday)
        'No run is logged for it yet.',
    ];
    compared =
        compared ||
        (asked != null && asked.distanceMeters > 0 && ran.isNotEmpty);
    lines.add(
      '${isToday ? 'Today, ' : ''}${weekdayWord(day.weekday)}: '
      '${sentences.join(' ')}',
    );
  }
  if (empty.isNotEmpty && lines.isNotEmpty) {
    lines.add('Nothing is set for ${dayList(empty)}.');
  }

  // Added up here because the coach is told not to add anything up itself.
  final ranInIt = <double>[
    for (final run in runs)
      if (asRun.days.any((d) => daysBetweenDates(run.startedAt, d.date) == 0))
        run.distanceMeters,
  ];
  return WeekProse(
    lines: lines,
    compared: compared,
    soFar: _soFar(
      ran: ranInIt,
      left: <double>[
        for (final day in asRun.remaining)
          if (day.weekday != raceDay) day.prescribed!.distanceMeters,
      ],
      // A day with any run on it is settled everywhere in the app, so what is
      // left of a session cut short today is in no figure. Said, not changed.
      after: shortToday ? ' after today' : '',
      race: !raceToCome
          ? null
          : raceDay == today.weekday
          ? 'the race today'
          : 'the race on ${weekdayWord(raceDay!)}',
      unit: unit,
    ),
    inAll: _inAll(
      ran: ranInIt,
      set: <double>[
        for (final session in week.runs)
          if (session.weekday != raceDay) session.distanceMeters,
      ],
      hasRace: raceDay != null,
      isOver: daysBetweenDates(monday, today) >= 7,
      unit: unit,
    ),
  );
}

String _soFar({
  required List<double> ran,
  required List<double> left,
  required String after,
  required String? race,
  required UnitSystem unit,
}) {
  final still = '${formatPrescribedTotal(left, unit)} is still set$after';
  return '${ran.isEmpty ? 'They have not run yet this week' : 'They have run ${coveredInAll(ran, unit)} this week'}, and '
      '${switch ((left.isEmpty, race)) {
        (true, null) => 'no more running is set$after',
        (true, final String race) => 'what is left$after is $race',
        (false, null) => still,
        (false, final String race) => '$still, as well as $race',
      }}.';
}

String _inAll({
  required List<double> ran,
  required List<double> set,
  required bool hasRace,
  required bool isOver,
  required UnitSystem unit,
}) {
  final distance = formatPrescribedTotal(set, unit);
  final verb = isOver ? 'was' : 'is';
  final asked = switch ((set.isEmpty, hasRace)) {
    (true, false) => 'no running $verb set',
    (true, true) => 'the race $verb all that $verb set',
    (false, false) => '$distance $verb set in all',
    (false, true) => '$distance $verb set, as well as the race',
  };
  if (!isOver) return '${asked[0].toUpperCase()}${asked.substring(1)}.';
  return '${ran.isEmpty ? 'They did not run that week' : 'They ran ${coveredInAll(ran, unit)} that week'}, and $asked.';
}

/// The [runs] on [date], earliest first.
List<RunSummary> runsOn(DateTime date, List<RunSummary> runs) => <RunSummary>[
  for (final run in runs)
    if (daysBetweenDates(run.startedAt, date) == 0) run,
]..sort((a, b) => a.startedAt.compareTo(b.startedAt));

/// Whether [splits] still describe [run].
///
/// Correcting a run changes its distance and time and leaves its splits as
/// the phone recorded them (ADR-0016). A 5 km corrected to 4 km would then
/// be given at one pace and split at another.
///
/// Within 2% on both, and never tighter than 100 m or 20 seconds. The run and
/// its splits come off one trace, so the distances agree but for fixes too
/// poor to count. The times differ by the wait for the first fix, by a gap in
/// the signal, and by up to a second a split from rounding down. A correction
/// smaller than that is not told apart from those, and the splits stay.
bool splitsFit(List<RunSplit> splits, RunSummary run) {
  var metres = 0.0;
  var seconds = 0;
  for (final s in splits) {
    metres += s.distanceMeters;
    seconds += s.duration.inSeconds;
  }
  return (metres - run.distanceMeters).abs() <=
          math.max(run.distanceMeters * 0.02, 100) &&
      (seconds - run.duration.inSeconds).abs() <=
          math.max(run.duration.inSeconds * 0.02, 20);
}

/// How the last run went, a split at a time, or null when there are not two
/// whole ones to compare.
///
/// The part of a split left over at the end is not given: a pace over a few
/// metres is mostly noise, and `RunNote` leaves it out for the same reason.
/// Past ten they are given in fives, so "what happened at 30 km" does not
/// depend on a model counting along a list.
String? splitsLine(List<RunSplit> splits, UnitSystem unit) {
  if (splits.isEmpty) return null;
  final ordered = <RunSplit>[...splits]
    ..sort((a, b) => a.index.compareTo(b.index));
  final length = ordered.first.distanceMeters;
  final whole = <RunSplit>[
    for (final s in ordered)
      if (s.distanceMeters >= length * 0.9) s,
  ];
  if (whole.length < 2) return null;
  if (whole.any((s) => s.distanceMeters <= 0 || s.duration.inSeconds <= 0)) {
    return null;
  }

  final paces = <String>[
    for (final s in whole)
      Pace.from(
        Distance.meters(s.distanceMeters),
        s.duration,
      ).format(unit).split(' ').first,
  ];
  // Always kilometres as they are stored, so for a runner in miles it is said
  // what each one is: 0.62 mi. Their own splits table is cut into miles.
  final each = unit.isMetric
      ? formatStepDistance(length, unit)
      : Distance.meters(length).format(unit);
  final opening =
      'Its splits, each $each and given as pace per ${unit.isMetric ? 'kilometre' : 'mile'}, were ';
  if (paces.length <= 10) return '$opening${listed(paces)}.';
  final fives = <String>[
    for (var i = 0; i < paces.length; i += 5)
      i + 1 == paces.length
          ? '${paces[i]} for number ${i + 1}'
          : '${paces.skip(i).take(5).join(', ')} for numbers ${i + 1} to '
                '${i + 5 < paces.length ? i + 5 : paces.length}',
  ];
  return '$opening${fives.join('; ')}.';
}

/// The phase as a word. Deliberately duplicated rather than imported from the
/// presentation layer's `phaseLabel` — the domain must not depend on the UI,
/// and the coach's phrasing ("a build week") is not the UI's ("Build").
String phaseWord(Phase phase) => switch (phase) {
  Phase.base => 'a base',
  Phase.build => 'a build',
  Phase.peak => 'a peak',
  Phase.taper => 'a taper',
};

/// Distances the way a person writes them: "5 km", not "5.0 km". A trailing
/// zero is a small thing that reads unmistakably machine-written.
String spokenDistance(Distance d, UnitSystem unit) {
  final value = d.inDisplayUnit(unit);
  final rounded = value.roundToDouble();
  final whole = (value - rounded).abs() < 0.05 || value >= 10;
  return d.format(unit, fractionDigits: whole ? 0 : 1);
}

/// A distance somebody ran, to a tenth. [spokenDistance] gives a whole number from
/// 10 up, which is how a race or a week is spoken of, and it would put 10.6 km
/// beside a time and a pace that say otherwise.
String covered(double meters, UnitSystem unit) =>
    coveredInAll(<double>[meters], unit);

/// Several of them together, **as the sum of what each one is written as**.
/// Adding first and rounding once can be a tenth away from the runs listed
/// above it, and a coach reading both has two answers.
String coveredInAll(Iterable<double> meters, UnitSystem unit) {
  var tenths = 0;
  for (final m in meters) {
    final shown = Distance.meters(m).inDisplayUnit(unit).toStringAsFixed(1);
    tenths += (double.parse(shown) * 10).round();
  }
  final figure = tenths % 10 == 0
      ? '${tenths ~/ 10}'
      : (tenths / 10).toStringAsFixed(1);
  return '$figure ${unit.distanceSuffix}';
}

String clockTime(Duration d) {
  final hours = d.inHours;
  final minutes = d.inMinutes.remainder(60);
  final seconds = d.inSeconds.remainder(60);
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}'
        ':${seconds.toString().padLeft(2, '0')}';
  }
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

Pace? paceOf(RunSummary run) {
  if (run.avgPaceSecondsPerKm != null) {
    return Pace.secondsPerKilometer(run.avgPaceSecondsPerKm!);
  }
  if (run.distanceMeters <= 0) return null;
  return Pace.from(Distance.meters(run.distanceMeters), run.duration);
}

String listed(List<String> items) => switch (items.length) {
  0 => 'not worth guessing at yet',
  1 => items.first,
  _ => '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}',
};
