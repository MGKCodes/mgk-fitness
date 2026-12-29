/// What a plan is built from, one answer at a time.
///
/// The setup conversation shows each answer as it is understood, and the
/// summary at its end lists them all. Both read them here, so an answer is
/// named, worded and judged once. Nothing here decides anything new: what is
/// needed and what is sane is [IntakeSlots]'s, and the six-week rule is
/// [raceTooCloseToPlan]'s.
library;

import 'package:flutter/foundation.dart' show setEquals;
import 'package:mgk_units/mgk_units.dart';

import '../domain/goal_draft.dart';
import '../domain/intake_slots.dart';
import '../domain/plan_builder.dart';
import '../domain/plan_shape.dart';
import '../domain/prescribed_distance.dart';
import '../domain/runner_profile.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import 'session_labels.dart';

/// One answer. [slot] is what [IntakeSlots] calls it.
enum PlanAnswer {
  kind('intent', 'Plan'),
  goal('goal', 'Goal'),
  race('event_date', 'Race day'),
  routine('rhythm', 'Every week'),
  weekly('weekly_volume', 'Weekly distance now'),
  longest('longest_run', 'Longest recent run'),
  days('days_per_week', 'Running days'),
  recentRace('time_trial', 'Recent race or time trial'),
  injuries('injury_notes', 'Injury notes');

  const PlanAnswer(this.slot, this.label);

  final String slot;
  final String label;
}

/// The distances most races are: on a button, and as a runner says them.
const List<({String label, String said, double meters})> raceDistances =
    <({String label, String said, double meters})>[
      (label: '5K', said: 'A 5K', meters: 5000),
      (label: '10K', said: 'A 10K', meters: 10000),
      (label: 'Half', said: 'A half marathon', meters: 21097.5),
      (label: 'Marathon', said: 'A marathon', meters: 42195),
    ];

// ---- one answer in the slots ------------------------------------------------

/// The slots [answer] is made of, for comparing.
List<Object?> _parts(PlanAnswer answer, IntakeSlots s) => switch (answer) {
  PlanAnswer.kind => <Object?>[s.shape],
  PlanAnswer.goal => <Object?>[s.goalDistanceMeters],
  PlanAnswer.race => <Object?>[s.eventDate],
  PlanAnswer.routine => <Object?>[s.commitments],
  PlanAnswer.weekly => <Object?>[s.currentWeeklyMeters],
  PlanAnswer.longest => <Object?>[s.longestRecentMeters],
  PlanAnswer.days => <Object?>[s.daysPerWeek, s.availableWeekdays],
  PlanAnswer.recentRace => <Object?>[
    s.timeTrialDistanceMeters,
    s.timeTrialDuration,
  ],
  PlanAnswer.injuries => <Object?>[s.injuryNotes],
};

/// Whether two values of one slot say the same thing.
bool sameSlotValue(Object? a, Object? b) => switch ((a, b)) {
  (final Set<int> a, final Set<int> b) => setEquals(a, b),
  (final List<PlanCommitment> a, final List<PlanCommitment> b) =>
    encodeCommitments(a) == encodeCommitments(b),
  _ => a == b,
};

/// The answers that are not the same in [after] as they were in [before].
Set<PlanAnswer> answersChanged(IntakeSlots before, IntakeSlots after) =>
    <PlanAnswer>{
      for (final PlanAnswer answer in PlanAnswer.values)
        if (_differs(_parts(answer, before), _parts(answer, after))) answer,
    };

bool _differs(List<Object?> a, List<Object?> b) {
  for (int i = 0; i < a.length; i++) {
    if (!sameSlotValue(a[i], b[i])) return true;
  }
  return false;
}

/// [s] with [answer] taken from [from], a blank included: `IntakeSlots.merge`
/// cannot take an answer away.
IntakeSlots withAnswer(IntakeSlots s, PlanAnswer answer, IntakeSlots from) {
  IntakeSlots of(PlanAnswer a) => a == answer ? from : s;
  return IntakeSlots(
    shape: of(PlanAnswer.kind).shape,
    goalDistanceMeters: of(PlanAnswer.goal).goalDistanceMeters,
    eventDate: of(PlanAnswer.race).eventDate,
    commitments: of(PlanAnswer.routine).commitments,
    currentWeeklyMeters: of(PlanAnswer.weekly).currentWeeklyMeters,
    longestRecentMeters: of(PlanAnswer.longest).longestRecentMeters,
    daysPerWeek: of(PlanAnswer.days).daysPerWeek,
    availableWeekdays: of(PlanAnswer.days).availableWeekdays,
    timeTrialDistanceMeters: of(PlanAnswer.recentRace).timeTrialDistanceMeters,
    timeTrialDuration: of(PlanAnswer.recentRace).timeTrialDuration,
    injuryNotes: of(PlanAnswer.injuries).injuryNotes,
  );
}

/// [s] as a plan of [shape], without the answers that would make it another.
///
/// A plan's shape is read off what it is built from ([shapeOf]), so a routine
/// with a race date still on it would be built as a race plan.
IntakeSlots asShape(IntakeSlots s, PlanShape shape) {
  const IntakeSlots blank = IntakeSlots();
  IntakeSlots out = withAnswer(s, PlanAnswer.kind, IntakeSlots(shape: shape));
  for (final PlanAnswer gone in switch (shape) {
    PlanShape.block => const <PlanAnswer>[],
    PlanShape.horizon => const <PlanAnswer>[PlanAnswer.race],
    PlanShape.rhythm => const <PlanAnswer>[PlanAnswer.goal, PlanAnswer.race],
    PlanShape.log => const <PlanAnswer>[
      PlanAnswer.goal,
      PlanAnswer.race,
      PlanAnswer.routine,
      PlanAnswer.days,
    ],
  }) {
    out = withAnswer(out, gone, blank);
  }
  return out;
}

// ---- what a plan is built from ----------------------------------------------

/// [s] as a plan is built from it: distances to a tenth of a kilometre.
///
/// The form the summary replaced held its distances as text with one decimal,
/// so that is what every plan has been built from: a marathon as 42.2 km. Kept,
/// so the same answers go on making the same plan.
IntakeSlots asBuilt(IntakeSlots s) => IntakeSlots(
  shape: s.shape,
  commitments: (s.commitments?.isEmpty ?? true) ? null : s.commitments,
  goalDistanceMeters: _tenth(s.goalDistanceMeters),
  eventDate: s.eventDate,
  currentWeeklyMeters: _tenth(s.currentWeeklyMeters),
  longestRecentMeters: _tenth(s.longestRecentMeters),
  daysPerWeek: s.daysPerWeek,
  availableWeekdays: (s.availableWeekdays?.isEmpty ?? true)
      ? null
      : s.availableWeekdays,
  timeTrialDistanceMeters: _tenth(s.timeTrialDistanceMeters),
  timeTrialDuration: s.timeTrialDuration == null
      ? null
      : Duration(seconds: s.timeTrialDuration!.inSeconds),
  injuryNotes: (s.injuryNotes?.trim().isEmpty ?? true)
      ? null
      : s.injuryNotes!.trim(),
);

double? _tenth(double? meters) => meters == null
    ? null
    : double.parse((meters / 1000).toStringAsFixed(1)) * 1000;

/// No stated constraint on which days they can run. Not a guess about the
/// runner: saying nothing about the days restricts none of them.
const Set<int> _anyDay = <int>{1, 2, 3, 4, 5, 6, 7};

/// The profile the plan is built from.
///
/// Null is a real answer for the goal, the race and the recent race
/// (ADR-0011). The other blanks get honest defaults, because they are blank in
/// ordinary use: nothing requires the weekdays, and a runner who only wants
/// their runs recorded is asked for no volume at all.
RunnerProfile profileFrom(IntakeSlots slots) {
  final IntakeSlots s = asBuilt(slots);
  return RunnerProfile(
    goalDistanceMeters: s.goalDistanceMeters,
    eventDate: s.eventDate,
    currentWeeklyMeters: s.currentWeeklyMeters ?? 0,
    longestRecentMeters: s.longestRecentMeters ?? 0,
    daysPerWeek: s.daysPerWeek ?? 0,
    availableWeekdays: s.availableWeekdays ?? _anyDay,
    commitments: s.commitments ?? const <PlanCommitment>[],
    timeTrialDistanceMeters: s.timeTrialDistanceMeters,
    timeTrialDuration: s.timeTrialDuration,
    injuryNotes: s.injuryNotes,
  );
}

/// The shape of the plan these answers make, or of the one still being asked
/// about while something it needs is missing.
PlanShape shapeAsAnswered(IntakeSlots s) => s.missingRequired.isEmpty
    ? shapeOf(profileFrom(s))
    : s.shape ?? s.resolvedShape;

/// Whether the race is too close to build a block for, counted as the builder
/// counts it.
///
/// Said here as well as by the builder, because this is where it can still be
/// changed (test sheet D18). Not a slot sanity check: those decide when the
/// conversation is finished, and a coach that went on asking about a date it had
/// been given would be worse than a screen saying why.
///
/// A distance and a date are built as a race plan whatever the model called
/// them ([shapeOf]). One it did not call a race gets the last week the builder
/// allows as well ([kMinPlanWeeks]), which is what it has always had. A date
/// already gone has its own line.
bool raceIsTooClose(IntakeSlots s, DateTime now) {
  final DateTime? date = s.eventDate;
  if (date == null || s.goalDistanceMeters == null) return false;
  if (!date.isAfter(now)) return false;
  return s.resolvedShape == PlanShape.block
      ? raceTooCloseToPlan(date, now)
      : planWeeksTo(comingMondayFrom(now), date) < kMinPlanWeeks;
}

/// Whether a plan can be built from [slots] as they are.
bool canBuildFrom(IntakeSlots slots, DateTime now) {
  final IntakeSlots s = asBuilt(slots);
  return s.isComplete(now) && !raceIsTooClose(s, now);
}

// ---- in words ---------------------------------------------------------------

/// The answers to list for this runner. Only what they were asked, or have
/// said: a runner with a routine is not shown an empty race day (ADR-0011).
List<PlanAnswer> answersFor(IntakeSlots s, {bool raceRemoved = false}) {
  final PlanShape shape = shapeAsAnswered(s);
  bool said(PlanAnswer a) => answerValue(a, s) != null;
  final bool plans = shape.hasWeeks;
  return <PlanAnswer>[
    PlanAnswer.kind,
    if (shape.progresses || said(PlanAnswer.goal)) PlanAnswer.goal,
    if (shape == PlanShape.block || raceRemoved || said(PlanAnswer.race))
      PlanAnswer.race,
    if (shape == PlanShape.rhythm || said(PlanAnswer.routine))
      PlanAnswer.routine,
    for (final PlanAnswer a in const <PlanAnswer>[
      PlanAnswer.weekly,
      PlanAnswer.longest,
      PlanAnswer.days,
      PlanAnswer.recentRace,
      PlanAnswer.injuries,
    ])
      if (plans || said(a)) a,
  ];
}

/// [answer] as the runner reads it, or null when there is none.
String? answerValue(
  PlanAnswer answer,
  IntakeSlots s, {
  UnitSystem unit = UnitSystem.metric,
}) {
  switch (answer) {
    case PlanAnswer.kind:
      return switch (shapeAsAnswered(s)) {
        PlanShape.block => 'For a race',
        PlanShape.horizon => 'Toward a distance',
        PlanShape.rhythm => 'A routine',
        PlanShape.log => 'Runs only, no plan',
      };
    case PlanAnswer.goal:
      final double? far = s.goalDistanceMeters;
      return far == null ? null : distanceSaid(far, unit);
    case PlanAnswer.race:
      final DateTime? day = s.eventDate;
      return day == null ? null : raceDaySaid(day);
    case PlanAnswer.routine:
      final List<PlanCommitment> all =
          s.commitments ?? const <PlanCommitment>[];
      return all.isEmpty
          ? null
          : all.map((c) => commitmentSaid(c, unit)).join('\n');
    case PlanAnswer.weekly:
      final double? far = s.currentWeeklyMeters;
      return far == null ? null : farSaid(far, unit);
    case PlanAnswer.longest:
      final double? far = s.longestRecentMeters;
      return far == null ? null : farSaid(far, unit);
    case PlanAnswer.days:
      final List<int> on =
          (s.availableWeekdays ?? const <int>{})
              .where((d) => d >= 1 && d <= 7)
              .toList()
            ..sort();
      final String named = on.map(weekdayName).join(', ');
      final int? count = s.daysPerWeek;
      if (count == null) return on.isEmpty ? null : named;
      return on.isEmpty || on.length == 7
          ? '$count a week, any day'
          : '$count a week: $named';
    case PlanAnswer.recentRace:
      final double? far = s.timeTrialDistanceMeters;
      final Duration? time = s.timeTrialDuration;
      return switch ((far, time)) {
        (final double far, final Duration time) =>
          '${distanceSaid(far, unit)} in ${timeSaid(time)}',
        (final double far, null) => '${distanceSaid(far, unit)}, no time yet',
        (null, final Duration time) => '${timeSaid(time)}, no distance yet',
        _ => null,
      };
    case PlanAnswer.injuries:
      final String said = s.injuryNotes?.trim() ?? '';
      return said.isEmpty ? null : said;
  }
}

/// "18 km", "12.5 mi": a distance the runner gave, so it keeps its decimal.
String farSaid(double meters, UnitSystem unit) =>
    '${figureOf(meters, unit)} ${unit.distanceSuffix}';

/// The figure alone, as it is typed: "18", "12.5".
String figureOf(double meters, UnitSystem unit) {
  final String one = Distance.meters(
    meters,
  ).inDisplayUnit(unit).toStringAsFixed(1);
  return one.endsWith('.0') ? one.substring(0, one.length - 2) : one;
}

/// The name of a distance that has one, or its figure.
String distanceSaid(double meters, UnitSystem unit) =>
    raceName(meters) ?? farSaid(meters, unit);

/// "Sun 7 Mar 2027". The weekday is how a date heard wrong gets noticed.
String raceDaySaid(DateTime day) =>
    '${weekdayName(day.weekday)} ${day.day} ${monthShortName(day.month)} '
    '${day.year}';

/// "22:00", or "1:45:00" past an hour.
String timeSaid(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final int minutes = d.inMinutes % 60;
  final String seconds = two(d.inSeconds % 60);
  return d.inHours > 0
      ? '${d.inHours}:${two(minutes)}:$seconds'
      : '$minutes:$seconds';
}

/// "parkrun, Saturdays, 5 km, timed". Their word for it first.
String commitmentSaid(PlanCommitment c, UnitSystem unit) => <String>[
  if (c.label?.trim() case final String name when name.isNotEmpty) name,
  if (c.weekday >= 1 && c.weekday <= 7) '${weekdayLongName(c.weekday)}s',
  if (c.distanceMeters case final double far) farSaid(far, unit),
  if (c.timed) 'timed',
].join(', ');

/// What is wrong with [answer], or null.
///
/// Every check is one the answer already had to pass: the slots' own, and the
/// six-week rule. The words are written here, for the runner. The check's own
/// are for whoever reads a log ("weekly volume (2 km) is outside a plausible
/// range"), and always in kilometres.
String? answerProblem(
  PlanAnswer answer,
  IntakeSlots s,
  DateTime now, {
  required UnitSystem unit,
}) {
  if (s.sanityIssues(now).any((i) => i.slot == answer.slot)) {
    return _whatToChange(answer, s, unit) ?? kUnexplainedAnswer;
  }
  return answer == PlanAnswer.race && raceIsTooClose(s, now)
      ? kRaceTooCloseMessage
      : null;
}

/// For an answer that was refused for a reason with no sentence of its own.
const String kUnexplainedAnswer =
    'A plan cannot be built from this answer. Check it and change it.';

/// What is wrong with a refused [answer] and what to do about it, or null for a
/// fault not known here.
///
/// The limits are [IntakeSlots.sanityIssues]'s, told apart in its order. In
/// miles they are rounded to the inside, so the figure quoted is one that is
/// taken.
String? _whatToChange(PlanAnswer answer, IntakeSlots s, UnitSystem unit) {
  String least(double meters) => _limit(meters, unit, up: true);
  String most(double meters) => _limit(meters, unit, up: false);
  switch (answer) {
    case PlanAnswer.race:
      return 'Race day has to be after today. Pick a later date.';
    case PlanAnswer.weekly:
      final double? far = s.currentWeeklyMeters;
      if (far == null) return null;
      return far < 5000
          ? 'A plan needs at least ${least(5000)} a week to build on. Check '
                'the figure, or come back when you are running that much.'
          : 'That is more than ${most(250000)} a week. Check the figure.';
    case PlanAnswer.longest:
      final double? far = s.longestRecentMeters;
      if (far == null) return null;
      if (far <= 0) return 'Give the distance of a run you have done.';
      if (far > 80000) {
        return 'That is more than ${most(80000)} in one run. Check the figure.';
      }
      final double? week = s.currentWeeklyMeters;
      return week == null
          ? null
          : 'That is further than the ${farSaid(week, unit)} you run in a '
                'week. Change this or your weekly distance.';
    case PlanAnswer.days:
      final int? count = s.daysPerWeek;
      if (count == null) return null;
      return count < 1 || count > 7
          ? 'Pick from 1 to 7 days a week.'
          : 'That is fewer days than the $count runs a week you chose. Pick '
                'more days or fewer runs.';
    case PlanAnswer.recentRace:
      final double? far = s.timeTrialDistanceMeters;
      final Duration? time = s.timeTrialDuration;
      if (far == null || time == null) return null;
      if (far <= 0 || time.inSeconds <= 0) {
        return 'The distance and the time both have to be more than zero.';
      }
      final double pace = time.inSeconds / (far / 1000);
      return 'That comes to ${Pace.secondsPerKilometer(pace).format(unit)}, '
          'which is too ${pace < 120 ? 'fast' : 'slow'} to set your paces '
          'from. Check the distance and the time.';
    case PlanAnswer.goal:
      return 'Pick a goal from ${least(1000)} to ${most(200000)}.';
    case PlanAnswer.routine:
      return (s.commitments ?? const <PlanCommitment>[]).any(
            (c) => c.weekday < 1 || c.weekday > 7,
          )
          ? 'Pick a day for each run you do every week.'
          : 'A run you do every week can be up to ${most(200000)}. Change its '
                'distance.';
    case PlanAnswer.kind || PlanAnswer.injuries:
      return null;
  }
}

/// A limit as a figure the runner can type: "5 km", "3.2 mi".
String _limit(double meters, UnitSystem unit, {required bool up}) {
  final double tenths = Distance.meters(meters).inDisplayUnit(unit) * 10;
  // A whole number of tenths can come out of the division a hair off one.
  final double near = tenths.roundToDouble();
  final double whole = (tenths - near).abs() < 1e-6
      ? near
      : up
      ? tenths.ceilToDouble()
      : tenths.floorToDouble();
  final String one = (whole / 10).toStringAsFixed(1);
  return '${one.endsWith('.0') ? one.substring(0, one.length - 2) : one} '
      '${unit.distanceSuffix}';
}

/// "Goal, Marathon.": an answer as it is read out.
String answerSpoken(
  PlanAnswer answer,
  IntakeSlots s,
  DateTime now, {
  UnitSystem unit = UnitSystem.metric,
}) {
  final String value = (answerValue(answer, s, unit: unit) ?? 'none')
      .replaceAll('\n', '. ');
  return <String>[
    '${answer.label}, $value.',
    ?answerProblem(answer, s, now, unit: unit),
  ].join(' ');
}

/// What a race further off than one build gets, in a sentence, or null for a
/// nearer one (ADR-0053).
String? farRaceLine(IntakeSlots s, DateTime now) {
  final DateTime? race = s.eventDate;
  if (race == null || s.goalDistanceMeters == null) return null;
  final int total = planWeeksTo(comingMondayFrom(now), race);
  final int base = baseWeeksIn(total);
  if (base == 0 || total > kMaxPlanWeeks) return null;
  return 'Your race is a long way off, so the plan is $total weeks: '
      '$base easy base ${base == 1 ? 'week' : 'weeks'}, then a '
      '${total - base}-week build.';
}
