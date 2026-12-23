import 'package:mgk_units/mgk_units.dart';

import '../../recording/domain/race_breakdown.dart';
import '../../recording/domain/run_split.dart';
import '../../recording/domain/run_summary.dart';
import '../../recording/domain/shown_splits.dart' show splitMetersFor;
import 'drawn_week.dart';
import 'plan_shape.dart';
import 'race_day.dart' show raceWeekdayIn;
import 'race_finish.dart';
import 'run_note.dart';
import 'screen_words.dart';
import 'stored_plan.dart';
import 'training_plan.dart';
import 'training_prose.dart';

// **What is sent for the words on Run's screens**, written from the same
// functions the conversation's brief is (`training_prose.dart`), so the coach
// never reads one run put two ways.
//
// What goes into one goes to the AI provider, so it is a fixed list: a run's
// day, distance, time, average pace, split paces, effort out of 10, that it was
// a race and its official time; the plan's sessions, volumes, phase and week
// number. Never a note, a name the runner typed, a route, a place, a heart
// rate, a climb, calories, cadence or a device. `RunSummary` carries several of
// those, and `the_screens_send_a_fixed_list_test.dart` fills them all in and
// looks.

/// What is said of a run set beside its session, in place of [distanceOnly].
/// That one ends "so ask", and nobody can be asked on these screens.
const String stepsNotKnown = 'Whether they ran the steps as set is not known.';

/// The review of [run].
///
/// [session] is the one the run was for, or null when it answered none.
ScreenRequest runReviewRequest(
  RunSummary run, {
  List<RunSummary> history = const <RunSummary>[],
  List<RunSplit> splits = const <RunSplit>[],
  int? effort,
  PlannedSession? session,
  UnitSystem unit = UnitSystem.metric,
}) {
  final facts = <String>[
    'They ran ${runProse(run, unit)}.',
    ?_remarkOn(run, history, session, unit),
  ].join(' ');
  final paces = splitsFit(splits, run) ? splitsLine(splits, unit) : null;
  // A race is not the day's training, whatever the plan had for the day.
  final asked = run.race == null ? session : null;
  return ScreenRequest(ScreenSurface.runReview, <String, String>{
    'facts': wholeSentences(facts, ScreenRoom.facts),
    ..._field('splits', paces ?? '', ScreenRoom.splits),
    ..._field('effort', _effortSaid(effort) ?? '', ScreenRoom.effort),
    if (asked != null)
      ..._field(
        'session',
        <String>[
          sessionProse(asked, unit, withSteps: true),
          ?matchProse(<RunSummary>[run], asked, unit, soFar: false),
          stepsNotKnown,
        ].join(' '),
        ScreenRoom.session,
      ),
  });
}

/// What the app itself found to say about the run.
///
/// **Not when it came from heart rate or from climb.** Those two are left out
/// whole, and nothing is looked for in their place.
String? _remarkOn(
  RunSummary run,
  List<RunSummary> history,
  PlannedSession? session,
  UnitSystem unit,
) {
  final race = run.race;
  if (race != null) {
    final breakdown = raceBreakdownFor(
      run.splits,
      race.distanceMeters,
      splitMeters: splitMetersFor(unit),
    );
    if (breakdown != null) {
      final note = raceNoteFor(breakdown, unit: unit);
      return 'The app said of it: ${note.headline} ${note.detail}';
    }
  }
  final note = RunNote.forRun(
    run,
    history: history,
    planned: race == null ? session : null,
    unit: unit,
  );
  return switch (note?.kind) {
    null || RunNoteKind.effort || RunNoteKind.terrain => null,
    _ => 'The app said of it: ${note!.headline} ${note.detail}',
  };
}

/// What a kept review was written about: the figures a correction or a race
/// changes, as they are stored. **Not a sentence**, which a later version may
/// word differently, nor a day, which moves with the phone's time zone: either
/// would hide every review kept so far, and ask for each of them again.
///
/// Not the effort: answering "How did it feel?" is not correcting a run.
String reviewedRun(RunSummary run) => <Object>[
  run.startedAt.millisecondsSinceEpoch ~/ 1000,
  run.duration.inSeconds,
  run.distanceMeters.toStringAsFixed(1),
  run.race?.distanceMeters.toStringAsFixed(1) ?? '-',
  run.race?.officialTime?.inSeconds ?? '-',
].join(' ');

/// The line on Today about [session], or about a day with none.
///
/// [strength] is that the day has strength set. [efforts] is out of 10, by run
/// id.
ScreenRequest todayLineRequest({
  required PlannedSession? session,
  required bool strength,
  required List<RunSummary> runs,
  required DateTime today,
  Map<String, int> efforts = const <String, int>{},
  UnitSystem unit = UnitSystem.metric,
}) => ScreenRequest(ScreenSurface.todayLine, <String, String>{
  'session': wholeSentences(
    _todayAsks(session, strength, unit),
    ScreenRoom.session,
  ),
  ..._field(
    'recent',
    _recent(runs, today, efforts, unit) ?? '',
    ScreenRoom.recent,
  ),
});

/// What Today's line was written about: the day's session, and nothing of the
/// days before it.
String todayAskedFor(PlannedSession? session, {required bool strength}) =>
    _todayAsks(session, strength, UnitSystem.metric);

String _todayAsks(PlannedSession? session, bool strength, UnitSystem unit) =>
    <String>[
      if (session != null)
        sessionProse(session, unit, withSteps: true)
      else if (!strength)
        'Nothing is set for today.',
      if (strength)
        session == null
            ? 'Strength is set for today, and no run.'
            : 'Strength as well.',
    ].join(' ');

/// The four days before today, latest first. Null for a log with nothing before
/// them either: "they did not run" is not worth saying of somebody who has only
/// just started keeping one.
String? _recent(
  List<RunSummary> runs,
  DateTime today,
  Map<String, int> efforts,
  UnitSystem unit,
) {
  final before = runs.where((r) => daysBetweenDates(r.startedAt, today) > 0);
  if (before.isEmpty) return null;
  final quiet = <String>[];
  final said = <String>[];
  for (var back = 1; back <= 4; back++) {
    final date = addDays(today, -back);
    final when = back == 1 ? 'yesterday' : 'on ${weekdayWord(date.weekday)}';
    final ran = runsOn(date, runs);
    if (ran.isEmpty) {
      quiet.add(when);
      continue;
    }
    final efforted = ran.length == 1 ? _outOfTen(efforts[ran.single.id]) : null;
    said.add(
      '${_capital(when)} they ran '
      '${listed(<String>[for (final run in ran) runProse(run, unit)])}'
      '${efforted == null ? '' : ', and put the effort at $efforted out of 10'}.',
    );
  }
  return <String>[
    ...said,
    if (quiet.isNotEmpty) 'They did not run ${_orList(quiet)}.',
  ].join(' ');
}

/// The line on Plan about the week [today] is in, or null when there is no
/// such week: a plan not started, or one that is over.
ScreenRequest? planLineRequest({
  required StoredPlan plan,
  required TrainingWeek week,
  required List<RunSummary> runs,
  required DateTime today,
  UnitSystem unit = UnitSystem.metric,
}) {
  if (!plan.hasStartedBy(today) || plan.hasEndedBy(today)) return null;
  final slot = plan.weekOn(today);
  final volume = weekAsDrawn(plan, slot, stored: week, unit: unit).volumeMeters;
  final prose = weekProse(
    plan: plan,
    slot: slot,
    week: week,
    monday: mondayOf(today),
    runs: runs,
    today: today,
    unit: unit,
    steplessDays: _everyDay,
  );
  final goal = plan.profile.goalDistanceMeters;
  final number = 'week ${slot.index} of ${plan.skeleton.weeks.length}';
  final text = <String>[
    switch (shapeOf(plan.profile)) {
      PlanShape.block when goal != null =>
        'They are in $number of a '
            '${spokenDistance(Distance.meters(goal), unit)} block.',
      PlanShape.block || PlanShape.horizon => 'They are in $number.',
      PlanShape.rhythm ||
      PlanShape.log => 'Their plan is the same shape every week, with no race.',
    },
    'This is ${_kindOfWeek(slot)} of about '
        '${spokenDistance(Distance.meters(volume), unit)}.',
    prose.soFar,
  ].join(' ');
  return ScreenRequest(ScreenSurface.planLine, <String, String>{
    'week': wholeSentences(text, ScreenRoom.week),
  });
}

/// The check-in on the plan week that began on [monday] and is over.
///
/// [next] is the week [today] is in, or null when the plan has ended.
ScreenRequest checkInRequest({
  required StoredPlan plan,
  required DateTime monday,
  required TrainingWeek week,
  required TrainingWeek? next,
  required List<RunSummary> runs,
  required DateTime today,
  Map<String, int> efforts = const <String, int>{},
  UnitSystem unit = UnitSystem.metric,
}) {
  final slot = plan.weekOn(monday);
  final ended = weekProse(
    plan: plan,
    slot: slot,
    week: week,
    monday: monday,
    runs: runs,
    today: today,
    unit: unit,
    steplessDays: _everyDay,
  );
  final text = <String>[
    '${_weekNamed(plan, slot)} ${ended.inAll}',
    ...ended.lines,
    for (var day = 0; day < 7; day++)
      for (final run in runsOn(addDays(monday, day), runs))
        if (_outOfTen(efforts[run.id]) case final int effort)
          'On ${weekdayWord(day + 1)} they put the effort at $effort out of '
              '10.',
    if (ended.compared) stepsNotKnown,
  ].join('\n');

  String? ahead;
  if (next != null && !plan.hasEndedBy(today)) {
    final nextSlot = plan.weekOn(today);
    final prose = weekProse(
      plan: plan,
      slot: nextSlot,
      week: next,
      monday: mondayOf(today),
      runs: const <RunSummary>[],
      // The Monday, so that a check-in read on a Thursday is told of the week
      // and not of what is left of it.
      today: mondayOf(today),
      unit: unit,
      steplessDays: _everyDay,
    );
    ahead =
        '${_weekNamed(plan, nextSlot)} ${prose.inAll}'
        '${raceWeekdayIn(plan, nextSlot) == null ? '' : ' The race is in it.'}';
  }
  return ScreenRequest(ScreenSurface.checkIn, <String, String>{
    'week': wholeSentences(text, ScreenRoom.week),
    ..._field('next_week', ahead ?? '', ScreenRoom.week),
  });
}

const Set<int> _everyDay = <int>{1, 2, 3, 4, 5, 6, 7};

/// "Week 4 of 12, a build week."
String _weekNamed(StoredPlan plan, SkeletonWeek slot) =>
    shapeOf(plan.profile).progresses
    ? 'Week ${slot.index} of ${plan.skeleton.weeks.length}, '
          '${_kindOfWeek(slot)}.'
    : '${_capital(_kindOfWeek(slot))}.';

String _kindOfWeek(SkeletonWeek slot) =>
    slot.isDeload ? 'a deload week' : '${phaseWord(slot.phase)} week';

Map<String, String> _field(String key, String text, int room) {
  final fitted = wholeSentences(text, room);
  return fitted.isEmpty
      ? const <String, String>{}
      : <String, String>{key: fitted};
}

/// A score outside 1 to 10 is not one.
int? _outOfTen(int? effort) =>
    effort != null && effort >= 1 && effort <= 10 ? effort : null;

String? _effortSaid(int? effort) => _outOfTen(effort) == null
    ? null
    : 'They put the effort at $effort out of 10.';

String _orList(List<String> items) => items.length == 1
    ? items.single
    : '${items.sublist(0, items.length - 1).join(', ')} or ${items.last}';

String _capital(String text) => '${text[0].toUpperCase()}${text.substring(1)}';
