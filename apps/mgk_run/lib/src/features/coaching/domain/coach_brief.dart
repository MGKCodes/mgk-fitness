import 'dart:math' as math;

import 'package:mgk_units/mgk_units.dart';
import '../../recording/domain/run_split.dart';
import '../../recording/domain/run_summary.dart';
import '../presentation/session_labels.dart' show kindLabel;
// The words and figures the runner sees on the screen, so the coach cannot
// give a rep or a range in different ones.
import '../presentation/session_steps_table.dart'
    show formatPaceRange, formatStepDistance, repeatLabel;
import 'coach_memory.dart';
import 'pace_model.dart';
import 'prescribed_distance.dart';
import 'race_day.dart' show raceWeekdayIn;
import 'runner_profile.dart';
import 'plan_history.dart';
import 'plan_shape.dart';
import 'readiness.dart';
import 'session_effort.dart';
import 'stored_plan.dart';
import 'training_plan.dart';
import 'week_progress.dart';

/// The longest brief the app writes, in the units `String.length` counts.
///
/// The server keeps the first 8,000 (`MAX_BRIEF_CHARS` in
/// `supabase/functions/coach/surfaces.ts`) and cuts the rest off mid-word, from
/// the end. So the brief is made to fit here, where what goes can be chosen:
/// see [CoachBrief.write].
const int maxCoachBriefChars = 7800;

/// Turns what the app knows about a runner into **prose the coach reads**.
///
/// This is the product surface, not a serialiser. A model given
/// `{"availableWeekdays":[1,2,4,6,7],"soreness":[...]}` recites it — *"I see you
/// have soreness recorded on 26 July"* — because a struct in a prompt reads as a
/// record to be quoted, while a paragraph reads as knowledge to be used. Models
/// are trained overwhelmingly on prose; give them prose.
///
/// So the app stores typed state (the plan builder needs a `Set<int>`, not a
/// sentence) and renders it here. The model never sees the struct, so it cannot
/// quote one.
///
/// Two rules shape everything below.
///
/// **Say what changed, not what is true.** Re-establishing the whole picture
/// every turn is the loudest tell of a machine. A sore calf mentioned yesterday
/// is worth a line; the same line in message six is uncanny.
///
/// **Never put a number here the app cannot defend.** Every figure rendered is
/// computed from stored runs and the validated plan. The model phrases; Dart
/// counts.
///
/// One section is deliberately not that, and is fenced off because of it. The
/// recollections paragraph carries the runner's own past words, which are
/// evidence rather than fact — they are rendered dated, attributed, and under a
/// sentence saying they are not the current picture. A number that appears
/// there is something the runner once said, never something the app is standing
/// behind, and the paragraph tells the coach so.
class CoachBrief {
  const CoachBrief._(this.text);

  /// The rendered brief, ready to drop into the system prompt.
  final String text;

  // **The runner's name is deliberately absent from this file, and there is no
  // parameter to pass one.**
  //
  // There was: `_calledLine(name)` rendered `The runner is called <name>.` and
  // led the brief, on the reasoning that a coach told a name and not using it
  // is worse than one that never asked. That reasoning is fine and it was
  // overruled by a sentence we had already published.
  //
  // `docs/privacy-policy.md`, live at mgkfitness.mgkcodes.com/run/privacy and
  // pinned by CI, says without qualification:
  //
  // > We never send your **name, email, or account identifier**
  //
  // `legal_copy.dart` says the same thing to the runner in Settings. The brief
  // goes into the system prompt verbatim (`surfaces.ts`), so every coach turn
  // made that sentence false, for a first name the runner gave at sign-up.
  //
  // **Removed rather than made conditional, and the parameter removed with
  // it.** A `name` argument that must never be supplied is a loaded gun: the
  // next person to want a warmer opener passes it, analyze stays green, tests
  // stay green, and a published privacy promise breaks silently. The only way
  // to make the guarantee structural is for there to be nothing to pass.
  //
  // **What this does NOT cover**, and is worth knowing before anyone claims
  // the policy is now true end to end:
  //
  //   * The last twenty conversation turns go verbatim, so a runner who types
  //     their own name has sent it. The policy discloses that explicitly —
  //     "your last twenty messages, as you wrote them" — so it is disclosed
  //     rather than contradicted.
  //   * `rollingSummary` is model-written prose from earlier turns. Summaries
  //     written BEFORE this change may contain a name, and they persist in
  //     `coach.summaries` and are re-sent on every turn. Code cannot undo
  //     that; it needs a decision about existing rows.
  //
  // If a name is ever wanted here again, the policy and `legal_copy.dart` have
  // to change first — in that order, and with the site redeployed, because the
  // published page is the artefact CI pins.

  @override
  String toString() => text;

  /// Writes the brief for a runner.
  ///
  /// [recentRuns] should be newest-first. [now] is injected so the relative
  /// dates ("yesterday", "three days ago") are testable.
  /// [recalled] is the on-demand tier of the coach's memory: a few turns from
  /// past conversations that matched what is being asked now. They are rendered
  /// **dated and attributed**, never as facts — see [_recollections].
  ///
  /// [week] is the plan week the runner is in, or the plan's first one while it
  /// is still ahead. [lastRunSplits] and [lastRunEffort] (1 to 10) belong to the
  /// newest of [recentRuns]. They are the only things about a run asked for
  /// beyond its summary, so there is no way to hand this a route or a heart
  /// rate and have it written down.
  ///
  /// **When it is all too long for [maxCoachBriefChars]**, it is written again
  /// with less, one thing at a time and in this order, until it fits:
  ///
  ///  1. the steps of days already gone, oldest first. What was asked and what
  ///     was run stay. The day of the last run keeps its steps for now;
  ///  2. the recollections, least relevant first;
  ///  3. the steps of days still to come, furthest first, then today's, then
  ///     the last run's day;
  ///  4. the last run's splits;
  ///  5. the end of the rolling summary, back to a whole sentence.
  ///
  /// The plan, the days they can run, each session and its distance, and what
  /// was run are never dropped.
  factory CoachBrief.write({
    required List<RunSummary> recentRuns,
    StoredPlan? plan,
    RunnerProfile? profile,
    String? rollingSummary,
    List<LabelledPlan> history = const <LabelledPlan>[],
    List<CoachTurn> recalled = const <CoachTurn>[],
    TrainingWeek? week,
    List<RunSplit> lastRunSplits = const <RunSplit>[],
    int? lastRunEffort,
    UnitSystem unit = UnitSystem.metric,
    DateTime? now,
  }) {
    final today = now ?? DateTime.now();
    final steplessDays = <int>{};
    var recollections = recalled;
    var splits = lastRunSplits;
    var summary = rollingSummary;

    String compose() => _compose(
      recentRuns: recentRuns,
      plan: plan,
      profile: profile,
      rollingSummary: summary,
      history: history,
      recalled: recollections,
      week: week,
      steplessDays: steplessDays,
      lastRunSplits: splits,
      lastRunEffort: lastRunEffort,
      unit: unit,
      today: today,
    );

    var text = compose();
    if (text.length <= maxCoachBriefChars) return CoachBrief._(text);

    final (:gone, :ahead) = _stepsToDrop(plan, week, recentRuns, today);
    final cuts = <void Function()>[
      for (final day in gone) () => steplessDays.add(day),
      for (var keep = recalled.length - 1; keep >= 0; keep--)
        () => recollections = recalled.take(keep).toList(),
      for (final day in ahead) () => steplessDays.add(day),
      () => splits = const <RunSplit>[],
    ];
    for (final cut in cuts) {
      cut();
      text = compose();
      if (text.length <= maxCoachBriefChars) return CoachBrief._(text);
    }

    final whole = rollingSummary?.trim() ?? '';
    summary = _wholeSentences(
      whole,
      whole.length - (text.length - maxCoachBriefChars),
    );
    return CoachBrief._(compose());
  }

  /// The weekdays of [week] in the order their steps are given up: the days
  /// [gone], and then the ones [ahead] with the last run's own day at the end.
  static ({List<int> gone, List<int> ahead}) _stepsToDrop(
    StoredPlan? plan,
    TrainingWeek? week,
    List<RunSummary> runs,
    DateTime today,
  ) {
    if (plan == null || week == null) {
      return (gone: const <int>[], ahead: const <int>[]);
    }
    final monday = _weekStart(plan, today);
    // 1 to 7 inside the week, and less than 1 while it is still ahead.
    final now = daysBetweenDates(monday, today) + 1;
    final lastRun = runs.isEmpty
        ? null
        : daysBetweenDates(monday, runs.first.startedAt) + 1;
    return (
      gone: <int>[
        for (var day = 1; day <= 7; day++)
          if (day < now && day != lastRun) day,
      ],
      ahead: <int>[
        for (var day = 7; day >= 1; day--)
          if (day >= now && day != lastRun) day,
        if (lastRun != null && lastRun >= 1 && lastRun <= 7) lastRun,
      ],
    );
  }

  /// As many whole sentences of [text] as fit in [room], which may be none.
  static String _wholeSentences(String text, int room) {
    if (room <= 0) return '';
    if (text.length <= room) return text;
    // Looked for in the whole text and not in the part that fits, or the point
    // in "12.5 km" would pass for a full stop when the room ran out after it.
    final end = text.lastIndexOf(RegExp(r'[.!?](?=\s|$)'), room - 1);
    return end < 0 ? '' : text.substring(0, end + 1);
  }

  static String _compose({
    required List<RunSummary> recentRuns,
    required StoredPlan? plan,
    required RunnerProfile? profile,
    required String? rollingSummary,
    required List<LabelledPlan> history,
    required List<CoachTurn> recalled,
    required TrainingWeek? week,
    required Set<int> steplessDays,
    required List<RunSplit> lastRunSplits,
    required int? lastRunEffort,
    required UnitSystem unit,
    required DateTime today,
  }) {
    // Computed here rather than passed in, so every caller gets the same answer
    // and none of them can forget. Null for the shapes with nothing to be ready
    // for.
    final readiness = runnerProfileOf(plan, profile) == null
        ? null
        : assessReadiness(
            runnerProfileOf(plan, profile)!,
            recentRuns,
            now: today,
          );
    final runner = profile ?? plan?.profile;

    // First contact: nothing known at all. Said before anything else, because
    // "they have not logged any runs yet" on its own reads as a shrug rather
    // than as an opening.
    if (runner == null && plan == null && recentRuns.isEmpty) {
      final opening = rollingSummary?.trim();
      final first = <String>[
        opening == null || opening.isEmpty
            ? 'You have not coached this runner before and they have '
                  'not logged any runs yet. Find out what they want from their '
                  'running before suggesting anything.'
            : 'You have not coached this runner before and they have '
                  'not logged any runs yet.\n\n$opening',
        // The refusal goes in even here, where there is least to invent. It is
        // the *first* conversation that is most likely to be asked "what did I
        // run last week", and least likely to have an answer.
        _emptyLogRefusal,
      ];
      final remembered = _recollections(recalled, today);
      if (remembered != null) first.add(remembered);
      return first.join('\n\n');
    }

    final paragraphs = <String>[];

    final training = _training(plan, runner, today, unit, readiness);
    if (training != null) paragraphs.add(training);

    final days = _availableDays(runner);
    if (days != null) paragraphs.add(days);

    final thisWeek = _week(plan, week, recentRuns, today, unit, steplessDays);
    if (thisWeek != null) paragraphs.add(thisWeek);

    // What they have tried before. Placed after the current block and before
    // the recent runs, because it is context for the plan rather than news: a
    // runner who has abandoned two marathon blocks at week nine is a different
    // runner to coach than one who has finished three, and the coach had no way
    // to know either.
    final past = planHistoryLine(
      history,
      distance: (m) => _distance(Distance.meters(m), unit),
    );
    if (past != null) paragraphs.add(past);

    final recent = _recent(
      recentRuns,
      today,
      unit,
      splits: lastRunSplits,
      effort: lastRunEffort,
    );
    if (recent != null) paragraphs.add(recent);

    final fitness = _fitness(runner, unit);
    if (fitness != null) paragraphs.add(fitness);

    // The rolling summary goes last and in the runner's own terms — it carries
    // the things no schema holds: what they are anxious about, how they talk
    // about their training, what they have already tried.
    final summary = rollingSummary?.trim();
    if (summary != null && summary.isNotEmpty) paragraphs.add(summary);

    // Recall goes after everything the app can prove, because it is the one
    // section that is *not* proof. Anything it carries is something the runner
    // said once, and the paragraph says so at length.
    final remembered = _recollections(recalled, today);
    if (remembered != null) paragraphs.add(remembered);

    if (paragraphs.isEmpty) {
      return 'You have not coached this runner before and they have not logged '
          'any runs yet. Find out what they want from their running before '
          'suggesting anything.\n\n$_emptyLogRefusal';
    }
    return paragraphs.join('\n\n');
  }

  /// What they are training for and where they are in it.
  static String? _training(
    StoredPlan? plan,
    RunnerProfile? profile,
    DateTime today,
    UnitSystem unit,
    Readiness? readiness,
  ) {
    if (plan == null) {
      if (profile == null) return null;
      final goalMeters = profile.goalDistanceMeters;
      if (goalMeters == null) return null;
      final goal = Distance.meters(goalMeters);
      return 'They are aiming at ${_distance(goal, unit)} but have no plan in '
          'place — they are logging runs and training by feel.';
    }

    // **Before the plan's first Monday its week 1 is ahead, not current**
    // (ADR-0034). `weekIndexOn(today)` answers 1 for a block on those days, so
    // the coach was told the runner was "in week 1 of 16" on a Wednesday when
    // week 1 began the following Monday, and would talk about "this week's"
    // sessions that were next week's. Read the week off the start instead, and
    // say plainly that it has not begun.
    final started = plan.hasStartedBy(today);
    final anchor = started ? today : plan.startDate;
    final notStarted = started ? '' : '${_notStarted(plan, today)} ';
    final week = plan.weekIndexOn(anchor);
    final total = plan.skeleton.weeks.length;
    final slot = plan.weekOn(anchor);
    final volume = _distance(Distance.meters(slot.volumeMeters), unit);
    final goalMeters = plan.profile.goalDistanceMeters;
    final goal = goalMeters == null
        ? null
        : _distance(Distance.meters(goalMeters), unit);

    final phase = slot.isDeload
        ? 'a deload week'
        : '${_phaseWord(slot.phase)} week';

    // The shape decides the sentence, because the shapes are different training
    // situations and a coach told the wrong one gives the wrong advice. Telling
    // a parkrun regular they are "in week 3 of 12 of a block" would invent a
    // race, a taper and a deadline none of which exist.
    switch (shapeOf(plan.profile)) {
      case PlanShape.block:
        final days = daysBetweenDates(today, plan.profile.eventDate!);
        // **Race day is not "-2 days out from the event".** The countdown
        // reads perfectly well until it goes negative, at which point it is
        // arithmetic rather than a sentence, and a coach handed it will
        // cheerfully tell somebody their marathon is in minus two days. The
        // three cases below are the three things a block can be doing, and the
        // last one is the coach's cue to ask a question the app cannot answer
        // for itself.
        final where = switch (days) {
          0 =>
            'Today is race day. There is nothing left to coach — wish them '
                'well, keep it short, and answer what they ask.',
          < 0 =>
            'Race day was ${-days} ${days == -1 ? 'day' : 'days'} ago and they '
                'have not told you how it went. Ask, once, and let them answer '
                'before you say anything about what comes next.',
          _ => 'They are $days days out from the event.',
        };
        if (!started) {
          return '${notStarted}It is a $total-week $goal block. $where '
              'Its first week is $phase of about $volume.';
        }
        return 'They are in week $week of $total of a $goal block. $where '
            'This is $phase of about $volume.';

      case PlanShape.horizon:
        final assessment = readiness;
        final standing = assessment == null
            ? ''
            : assessment.isReady
            ? ' On the numbers they could cover the distance now — their long '
                  'run and their weekly volume are both where they need to be. '
                  'Tell them, and ask whether they want to find a race. That '
                  'decision is theirs, but they cannot make it without knowing.'
            : ' On the numbers they are ${assessment.summary}: they would want '
                  'a longest run around '
                  '${_distance(Distance.meters(assessment.longestNeededMeters), unit)} '
                  'and about '
                  '${_distance(Distance.meters(assessment.weeklyNeededMeters), unit)} '
                  'a week. Do not tell them they are ready before that.';
        return 'They are working toward being able to run $goal, with no race '
            'entered — so there is no date to plan back from and nothing to '
            'taper into. '
            '${started ? 'They are $week weeks in. This is $phase of about $volume.' : '${notStarted}Its first week is $phase of about $volume.'}'
            '$standing';

      case PlanShape.rhythm:
        final commitments = plan.profile.commitments;
        final rhythm = commitments.isEmpty
            ? 'They run ${plan.profile.daysPerWeek} times a week'
            : 'They run ${plan.profile.daysPerWeek} times a week, including '
                  '${_commitmentPhrase(commitments, unit)}';
        return '$rhythm. There is no race and no block — the plan is to keep '
            'turning up, and about $volume a week is what that looks like. '
            '${notStarted}Do not push them toward a goal race unless they '
            'raise it; consistency is what they came for.';

      case PlanShape.log:
        return 'They have not told you what they are training for. They are '
            'logging runs. Find out what they want from their running before '
            'suggesting a plan.';
    }
  }

  /// "parkrun most Saturdays" — the commitments in the runner's own words.
  static String _commitmentPhrase(
    List<PlanCommitment> commitments,
    UnitSystem unit,
  ) {
    final parts = <String>[
      for (final c in commitments)
        <String>[
          c.label == null ? 'a run' : _shortLabel(c.label!),
          if (c.distanceMeters != null)
            'of ${_distance(Distance.meters(c.distanceMeters!), unit)}',
          'on ${_weekdayWord(c.weekday)}s',
          if (c.timed) '(they time it)',
        ].join(' '),
    ];
    if (parts.length == 1) return parts.single;
    return '${parts.sublist(0, parts.length - 1).join(', ')} and ${parts.last}';
  }

  /// The longest a runner's own name for a run is written.
  ///
  /// The field has no limit, and it sits in a paragraph that is never dropped,
  /// so one pasted essay would push the brief past what the server keeps.
  static const int _maxLabelChars = 60;

  /// [label] on one line, cut at a word when it is longer than anybody's name
  /// for a run.
  static String _shortLabel(String label) {
    final line = _oneLine(label);
    if (line.length <= _maxLabelChars) return line;
    final space = line.lastIndexOf(' ', _maxLabelChars);
    if (space > 0) return line.substring(0, space);
    // One long word. Not through the middle of an emoji, which is two units.
    final half = line.codeUnitAt(_maxLabelChars - 1) & 0xFC00 == 0xD800;
    return line.substring(0, _maxLabelChars - (half ? 1 : 0));
  }

  /// The days they said they could run, and the ones they said they could not.
  ///
  /// Here because of a change the coach agreed to and could not make. Asked to
  /// move a session to a Friday the runner had ruled out, it said *"I can
  /// certainly move that for you"* and produced a week with the session simply
  /// deleted — the validator refused the result, and the runner was told about
  /// a knock-on effect on their long run rather than about Friday.
  ///
  /// The model was not wrong so much as uninformed: nothing in the brief said
  /// which days were available, so the only way to find out was to propose
  /// something impossible and be refused. A constraint the coach is held to is
  /// a constraint the coach has to be told.
  ///
  /// Both halves are said. "They run Monday, Tuesday and Saturday" leaves the
  /// rest ambiguous between *cannot* and *not scheduled yet*, and it is the
  /// cannot that has to survive.
  static String? _availableDays(RunnerProfile? profile) {
    final available = profile?.availableWeekdays;
    if (available == null || available.isEmpty || available.length == 7) {
      return null; // nothing to warn about when every day is fair game
    }
    final free = available.toList()..sort();
    final busy = <int>[
      for (var d = 1; d <= 7; d++)
        if (!available.contains(d)) d,
    ];
    return 'They can run on ${_dayList(free)}. They have said they cannot run '
        'on ${_dayList(busy)}, so do not offer to move a session onto '
        '${busy.length == 1 ? 'that day' : 'those days'} — say plainly that it '
        'is not one of their days and ask which of theirs to use instead.';
  }

  /// "Monday, Tuesday and Saturday" — days in the runner's language.
  static String _dayList(List<int> weekdays) {
    final words = weekdays.map(_weekdayWord).toList();
    if (words.length == 1) return words.single;
    return '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}';
  }

  /// That the plan is still ahead, when it starts, and that nothing is asked
  /// of the days before: "Their plan has not started. It starts on Monday 5
  /// October, in 5 days, and nothing is set for the days before it."
  static String _notStarted(StoredPlan plan, DateTime today) {
    final start = plan.startDate;
    final days = daysBetweenDates(today, start);
    final when = days == 1 ? 'tomorrow' : 'in $days days';
    return 'Their plan has not started. It starts on '
        '${_weekdayWord(start.weekday)} ${start.day} ${_monthWord(start.month)}, '
        '$when, and nothing is set for the days before it.';
  }

  static String _monthWord(int month) => const <String>[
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

  static String _weekdayWord(int weekday) => const <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ][weekday - 1];

  /// The Monday of the plan week [today] is in, or of the plan's first week
  /// while that is still ahead.
  static DateTime _weekStart(StoredPlan plan, DateTime today) {
    final anchor = plan.hasStartedBy(today) ? today : plan.startDate;
    return plan.dateFor(
      weekIndex: plan.weekIndexOn(anchor),
      weekday: DateTime.monday,
      on: anchor,
    );
  }

  /// The week a day at a time: what was asked, step by step, and what was run.
  ///
  /// A sentence or two to a day, because "how did Tuesday go" and "what is
  /// tomorrow" are the questions a coach is asked most and neither could be
  /// answered from the week's total.
  ///
  /// **Whether a day answered its session is decided by [fulfils]**, which
  /// looks at the distance and nothing else. The paragraph says so: a coach
  /// told only "that was the session" would congratulate a runner on reps
  /// nobody saw them run.
  ///
  /// It is not always what Today shows. Today puts the newest run alone to
  /// [fulfils], and this puts the day to it, so two 5 km runs on a 10 km day
  /// are "Off the session" there and the distance asked for here. The sentence
  /// says what was added up, so the coach can tell the two apart.
  ///
  /// A session is named by its kind and never by the runner's own label for it,
  /// which can hold the name of a place.
  ///
  /// Null with no plan, and once the plan is over, when its last week is not
  /// this one.
  static String? _week(
    StoredPlan? plan,
    TrainingWeek? week,
    List<RunSummary> runs,
    DateTime today,
    UnitSystem unit,
    Set<int> steplessDays,
  ) {
    if (plan == null || week == null || plan.hasEndedBy(today)) return null;
    final started = plan.hasStartedBy(today);
    final monday = _weekStart(plan, today);
    final soFar = weekAsRun(
      week: week,
      weekStart: monday,
      now: today,
      runs: runs,
    );
    final raceDay = raceWeekdayIn(
      plan,
      plan.weekOn(started ? today : plan.startDate),
    );

    final lines = <String>[];
    final empty = <int>[];
    var compared = false;
    var shortToday = false;
    var raceToCome = false;
    for (final day in soFar.days) {
      final isRace = day.weekday == raceDay;
      final asked = isRace ? null : day.prescribed;
      final strength = week.support.any((s) => s.weekday == day.weekday);
      final ran = <RunSummary>[
        for (final run in runs.reversed)
          if (daysBetweenDates(run.startedAt, day.date) == 0) run,
      ];
      if (!isRace && asked == null && !strength && ran.isEmpty) {
        empty.add(day.weekday);
        continue;
      }

      final isToday = daysBetweenDates(today, day.date) == 0;
      if (isRace) raceToCome = ran.isEmpty && !day.hasPassed;
      final stillOut = isToday && asked != null && _isShortOf(asked, ran, unit);
      shortToday = shortToday || stillOut;
      final sentences = <String>[
        if (isRace) 'Race day.',
        if (asked != null)
          _session(asked, unit, withSteps: !steplessDays.contains(day.weekday)),
        if (strength)
          asked == null && !isRace ? 'Strength.' : 'Strength as well.',
        if (!isRace && asked == null && !strength) 'Nothing was set.',
        if (ran.isNotEmpty)
          _ranOn(ran, asked, unit, soFar: stillOut)
        else if ((asked != null || isRace) && day.hasPassed)
          'No run is logged for it.'
        else if ((asked != null || isRace) && isToday)
          'No run is logged for it yet.',
      ];
      compared =
          compared ||
          (asked != null && asked.distanceMeters > 0 && ran.isNotEmpty);
      lines.add(
        '${isToday ? 'Today, ' : ''}${_weekdayWord(day.weekday)}: '
        '${sentences.join(' ')}',
      );
    }
    if (lines.isEmpty) return null;

    if (empty.isNotEmpty) {
      lines.add('Nothing is set for ${_dayList(empty)}.');
    }
    if (started) {
      // Added up here because the coach is told not to add anything up itself.
      final left = <double>[
        for (final day in soFar.remaining)
          if (day.weekday != raceDay) day.prescribed!.distanceMeters,
      ];
      final ranThisWeek = <double>[
        for (final run in runs)
          if (soFar.days.any(
            (d) => daysBetweenDates(run.startedAt, d.date) == 0,
          ))
            run.distanceMeters,
      ];
      // A day with any run on it is settled everywhere in the app, so what is
      // left of a session cut short today is in no figure. Said, not changed.
      final after = shortToday ? ' after today' : '';
      final race = !raceToCome
          ? null
          : raceDay == today.weekday
          ? 'the race today'
          : 'the race on ${_weekdayWord(raceDay!)}';
      final still = '${formatPrescribedTotal(left, unit)} is still set$after';
      lines.add(
        '${ranThisWeek.isEmpty ? 'They have not run yet this week' : 'They have run ${_coveredInAll(ranThisWeek, unit)} this week'}, and '
        '${switch ((left.isEmpty, race)) {
          (true, null) => 'no more running is set$after',
          (true, final String race) => 'what is left$after is $race',
          (false, null) => still,
          (false, final String race) => '$still, as well as $race',
        }}.',
      );
    }

    return <String>[
      '${started ? 'This week' : "The plan's first week"}, day by day.'
          '${compared ? ' A run is checked against its session by distance only. Whether they ran the steps as set is not known, so ask.' : ''}',
      ...lines,
    ].join('\n');
  }

  /// What a day asked for: "Threshold run, 10 km. 2 km easy to warm up, then
  /// 5 × 1 km at 4:33 to 4:43 /km, and 90 seconds of jogging after each, then
  /// 1.5 km easy to cool down."
  ///
  /// A session of one step has its pace beside its distance and no second
  /// sentence. One with no steps, which is any stored before 2.0.0, is its name
  /// and its distance.
  static String _session(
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

  static String _step(SessionStep step, UnitSystem unit) => switch (step) {
    // An easy end gets no range. The app shows none either: it would be a
    // target nobody should be chasing.
    SingleStep(role: StepRole.warmUp) =>
      '${_length(step, unit)} easy to warm up',
    SingleStep(role: StepRole.coolDown) =>
      '${_length(step, unit)} easy to cool down',
    SingleStep() => '${_length(step, unit)}${_manner(step, unit)}',
    RepeatStep(:final work, :final recovery) =>
      '${repeatLabel(step, unit)}${_manner(work, unit)}, '
          'and ${_length(recovery, unit)} of jogging after each',
  };

  static String _length(SingleStep step, UnitSystem unit) {
    final time = step.duration;
    if (time == null) return formatStepDistance(step.distanceMeters!, unit);
    if (time.inSeconds < 120) return '${time.inSeconds} seconds';
    final seconds = time.inSeconds % 60;
    return '${time.inMinutes} minutes${seconds == 0 ? '' : ' $seconds'}';
  }

  /// The pace range where there is one, and the effort in words where the
  /// runner's paces are not known.
  static String _manner(SingleStep step, UnitSystem unit) {
    final pace = step.pace;
    return pace == null
        ? ', ${effortFor(step.effort).label.toLowerCase()}'
        : ' at ${_range(pace, unit)}';
  }

  static String _range(PaceBand band, UnitSystem unit) =>
      '${formatPaceRange(band, unit)} ${unit.paceSuffix}';

  /// Whether [ran] has made a start on [asked] and not got there.
  static bool _isShortOf(
    PlannedSession asked,
    List<RunSummary> ran,
    UnitSystem unit,
  ) {
    if (ran.isEmpty || asked.distanceMeters <= 0) return false;
    if (_answers(asked, ran, unit)) return false;
    return _metres(ran) < prescribedMeters(asked.distanceMeters, unit);
  }

  /// Whether a day's runs were the distance [asked] for, any one of them or all
  /// of them together.
  static bool _answers(
    PlannedSession asked,
    List<RunSummary> ran,
    UnitSystem unit,
  ) =>
      fulfils(asked, _metres(ran), unit: unit) ||
      ran.any((r) => fulfils(asked, r.distanceMeters, unit: unit));

  static double _metres(List<RunSummary> runs) =>
      runs.fold<double>(0, (sum, r) => sum + r.distanceMeters);

  /// What was run on a day, and whether it was the distance [asked] for.
  ///
  /// [soFar] is a day that is not over: a short run this morning may be the
  /// first of two, so it is a start and not a session missed.
  static String _ranOn(
    List<RunSummary> ran,
    PlannedSession? asked,
    UnitSystem unit, {
    required bool soFar,
  }) {
    final runs = _list(<String>[
      for (final run in ran)
        '${_covered(run.distanceMeters, unit)} in ${_duration(run.duration)}'
            '${_paceOf(run) == null ? '' : ' at ${_paceOf(run)!.format(unit)}'}',
    ]);
    if (asked == null || asked.distanceMeters <= 0) return 'They ran $runs.';

    final inAll = _coveredInAll(ran.map((r) => r.distanceMeters), unit);
    if (soFar) {
      return "They ran $runs. That is $inAll of today's "
          '${formatPrescribed(asked.distanceMeters, unit)} so far.';
    }
    final verdict = _answers(asked, ran, unit)
        ? 'counts as the distance asked for'
        : 'is off the distance asked for';
    if (ran.length == 1) return 'They ran $runs, which $verdict.';
    if (ran.any((r) => fulfils(asked, r.distanceMeters, unit: unit))) {
      return 'They ran $runs. One of those on its own $verdict.';
    }
    return 'They ran $runs. Their ${ran.length == 2 ? 'two' : ran.length} runs '
        'that day come to $inAll, which $verdict.';
  }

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
  static bool _splitsFit(List<RunSplit> splits, RunSummary run) {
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
  static String? _splitsLine(List<RunSplit> splits, UnitSystem unit) {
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
    // Always kilometres on the phone, so a runner in miles is told what each
    // one is: 0.62 mi, as their own splits table has it.
    final each = unit.isMetric
        ? formatStepDistance(length, unit)
        : Distance.meters(length).format(unit);
    final opening =
        'Its splits, each $each and given as pace per ${unit.isMetric ? 'kilometre' : 'mile'}, were ';
    if (paces.length <= 10) return '$opening${_list(paces)}.';
    final fives = <String>[
      for (var i = 0; i < paces.length; i += 5)
        i + 1 == paces.length
            ? '${paces[i]} for number ${i + 1}'
            : '${paces.skip(i).take(5).join(', ')} for numbers ${i + 1} to '
                  '${i + 5 < paces.length ? i + 5 : paces.length}',
    ];
    return '$opening${fives.join('; ')}.';
  }

  /// What they have actually been doing. Relative dates, because "26 July"
  /// means nothing to a reader who does not know today's date.
  ///
  /// **Every run named here carries its own date**, and the runs before the
  /// latest are named rather than only counted. That is the second half of the
  /// fix for the first field test's answer: asked to look at a previous run,
  /// the coach described one from a week earlier as "yesterday". Sessions stop
  /// week-old conversation being in front of the model at all; dating each run
  /// means that even when a recollection does surface, there is a dated log
  /// beside it to be checked against.
  static String? _recent(
    List<RunSummary> runs,
    DateTime today,
    UnitSystem unit, {
    required List<RunSplit> splits,
    required int? effort,
  }) {
    if (runs.isEmpty) {
      return 'They have not logged any runs yet. $_emptyLogRefusal';
    }

    final latest = runs.first;
    final when = _relativeDay(latest.startedAt, today);
    final pace = _paceOf(latest);

    // Today and the six days before it, by the calendar: a run is "a week ago"
    // on the seventh, whatever the hour.
    final lastWeek = runs
        .where((r) => daysBetweenDates(r.startedAt, today) < 7)
        .toList();

    // The handful before the latest, each dated. Bounded at four: this is the
    // "say what changed" section, and a runner's whole log recited back is the
    // record-in-a-prompt failure the class doc opens with.
    final earlier = <String>[
      for (final r in runs.skip(1).take(4))
        '${_covered(r.distanceMeters, unit)} '
            '${_relativeDay(r.startedAt, today)}',
    ];

    final sentences = <String>[
      'Their last run was $when: '
          '${_covered(latest.distanceMeters, unit)}'
          '${pace == null ? '' : ' at ${pace.format(unit)}'}.',
      if (_splitsFit(splits, latest)) ?_splitsLine(splits, unit),
      if (effort != null && effort >= 1 && effort <= 10)
        'They put the effort at $effort out of 10.',
      if (lastWeek.isEmpty)
        'They have not run in the past week.'
      else
        'Over the past seven days they have run ${lastWeek.length} '
            '${lastWeek.length == 1 ? 'time' : 'times'}, '
            '${_coveredInAll(lastWeek.map((r) => r.distanceMeters), unit)} in total.',
      if (earlier.isNotEmpty) 'Before that, ${_list(earlier)}.',
      // Deliberately "their most recent runs" rather than "the runs in their
      // log": this section shows at most five, and telling the coach it has the
      // whole log would have it assure a runner of forty runs that they have
      // done five. The claim being made is about the dates, which are exact.
      'Those are their most recent runs, and the dates are as given. Do not '
          'describe a run as more recent than its date here.',
    ];
    return sentences.join(' ');
  }

  /// What the coach must do when the log is empty and it is asked about a run.
  ///
  /// The failure this refuses is confabulation, and it is not hypothetical in
  /// spirit even though the field test's version of it was a true memory: with
  /// nothing to report, a model asked about "my previous run" will produce a
  /// plausible one. The instruction names the specific way a run can seem to
  /// exist without being in the log — it was mentioned in a conversation and
  /// never logged — because that is the case where declining feels wrong to the
  /// model and is nonetheless right.
  static const String _emptyLogRefusal =
      'If they ask about a run, say there is nothing in their log rather than '
      'describing one. A run they mentioned to you in conversation was never '
      'logged, and you must not report it as though it were.';

  /// The on-demand tier of the coach's memory: a few things the runner said in
  /// past conversations that matched what they are asking now.
  ///
  /// **Every line is dated, and the paragraph says what it is before it says
  /// any of it.** That ordering is the whole design. The bug this section
  /// exists to avoid is the one that produced it: undated past conversation
  /// sitting in the context reads as current, and the coach placed a week-old
  /// run "yesterday". Retrieval without a date is the same bug with fewer
  /// tokens.
  ///
  /// It is bounded by count rather than by length. The words are the runner's
  /// own and truncating them mid-sentence can change what they said, which is
  /// a worse failure than a slightly longer prompt; `recollectionsFrom` keeps
  /// the count at four.
  static String? _recollections(List<CoachTurn> turns, DateTime today) {
    if (turns.isEmpty) return null;

    final lines = <String>[
      for (final turn in turns)
        '${_relativeDay(turn.at, today)}, they said: ${_oneLine(turn.text)}',
    ];
    return 'Some things they have said to you before, each with when they said '
        'it. These are recollections of past conversations, not facts about '
        'their training — what is true now is above, in their plan and their '
        'log. Anything mentioned here happened on the date given and not more '
        'recently, and a run named in one of these lines is only a run they '
        'did if their log says so.\n\n${lines.join('\n')}';
  }

  /// One line of a stored turn. Whitespace is collapsed so a message the runner
  /// typed across three lines does not break the list it is rendered into.
  static String _oneLine(String text) =>
      text.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// What they are currently capable of, and what that projects to.
  ///
  /// Projections come from Riegel in Dart. The model must never estimate a race
  /// time itself — it would produce a plausible, confident, wrong number that
  /// the runner has no way to check.
  static String? _fitness(RunnerProfile? profile, UnitSystem unit) {
    final ttDistance = profile?.timeTrialDistanceMeters;
    final ttTime = profile?.timeTrialDuration;
    if (profile == null || ttDistance == null || ttTime == null) return null;

    final paces = pacesFor(profile);
    if (paces == null) return null;
    final from = Distance.meters(ttDistance);

    final projections = <String>[
      for (final target in _projectionTargets)
        if ((target.meters - from.meters).abs() > 100)
          '${_distance(target, unit)} in about '
              '${_duration(riegelPredict(from, ttTime, target))}'
              '${_isAStretch(from, target) ? ' if the endurance is there' : ''}',
    ];

    return 'Their reference effort is ${_distance(from, unit)} in '
        '${_duration(ttTime)}, which puts easy running around '
        '${paces.easy.format(unit)} and threshold around '
        '${paces.threshold.format(unit)}. On that form the projections are '
        '${_list(projections)}.';
  }

  /// The phase as a word. Deliberately duplicated rather than imported from the
  /// presentation layer's `phaseLabel` — the domain must not depend on the UI,
  /// and the coach's phrasing ("a build week") is not the UI's ("Build").
  static String _phaseWord(Phase phase) => switch (phase) {
    Phase.base => 'a base',
    Phase.build => 'a build',
    Phase.peak => 'a peak',
    Phase.taper => 'a taper',
  };

  static const List<Distance> _projectionTargets = <Distance>[
    Distance.meters(5000),
    Distance.meters(10000),
    Distance.meters(21097.5),
    Distance.meters(42195),
  ];

  /// Riegel holds up to roughly four times the reference distance and gets
  /// optimistic well past that, so only a genuine stretch is flagged.
  ///
  /// The threshold is deliberately high. Caveating both the half *and* the
  /// marathon off a 5 km puts "if the endurance is there" twice in one sentence,
  /// which reads as a template rather than as a coach hedging one number.
  static bool _isAStretch(Distance from, Distance to) =>
      to.meters / from.meters >= 5;

  /// Distances the way a person writes them: "5 km", not "5.0 km". A trailing
  /// zero is a small thing that reads unmistakably machine-written.
  static String _distance(Distance d, UnitSystem unit) {
    final value = d.inDisplayUnit(unit);
    final rounded = value.roundToDouble();
    final whole = (value - rounded).abs() < 0.05 || value >= 10;
    return d.format(unit, fractionDigits: whole ? 0 : 1);
  }

  /// A distance somebody ran, to a tenth. [_distance] gives a whole number from
  /// 10 up, which is how a race or a week is spoken of, and it would put 10.6 km
  /// beside a time and a pace that say otherwise.
  static String _covered(double meters, UnitSystem unit) =>
      _coveredInAll(<double>[meters], unit);

  /// Several of them together, **as the sum of what each one is written as**.
  /// Adding first and rounding once can be a tenth away from the runs listed
  /// above it, and a coach reading both has two answers.
  static String _coveredInAll(Iterable<double> meters, UnitSystem unit) {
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

  static String _duration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60);
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}'
          ':${seconds.toString().padLeft(2, '0')}';
    }
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  static Pace? _paceOf(RunSummary run) {
    if (run.avgPaceSecondsPerKm != null) {
      return Pace.secondsPerKilometer(run.avgPaceSecondsPerKm!);
    }
    if (run.distanceMeters <= 0) return null;
    return Pace.from(Distance.meters(run.distanceMeters), run.duration);
  }

  static String _relativeDay(DateTime at, DateTime today) {
    // DST-safe: see chat_widgets.dart's dayLabel for why a plain
    // `DateTime(...).difference(...).inDays` is wrong across a change, and
    // this one feeds the model — a brief that told the coach a run was
    // "today" when it was yesterday would have it respond as though the
    // runner had already gone out again.
    final days = daysBetweenDates(at, today);
    return switch (days) {
      <= 0 => 'today',
      1 => 'yesterday',
      < 7 => '$days days ago',
      < 14 => 'a week ago',
      < 31 => '${(days / 7).round()} weeks ago',
      _ => '${(days / 30).round()} months ago',
    };
  }

  static String _list(List<String> items) => switch (items.length) {
    0 => 'not worth guessing at yet',
    1 => items.first,
    _ => '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}',
  };
}

/// The profile a brief is written against: the one passed in, or the one the
/// plan was built for.
RunnerProfile? runnerProfileOf(StoredPlan? plan, RunnerProfile? profile) =>
    profile ?? plan?.profile;
