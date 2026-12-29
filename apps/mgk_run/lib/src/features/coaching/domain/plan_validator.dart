import 'dart:math' as math;

import 'plan_builder.dart' show kMinPlanWeeks;
import 'plan_shape.dart';
import 'prescribed_distance.dart';
import 'runner_profile.dart';
import 'session_steps.dart';
import 'stored_plan.dart';
import 'training_plan.dart';
import 'week_progress.dart';

/// A single broken invariant.
class Violation {
  const Violation(this.code, this.message);

  /// Stable machine code (e.g. `volume_ramp`) — fed back to the model on a
  /// regeneration attempt, and asserted in tests.
  final String code;
  final String message;

  @override
  String toString() => '[$code] $message';
}

/// The outcome of validating a skeleton or a week.
class ValidationResult {
  const ValidationResult(this.violations);

  final List<Violation> violations;

  bool get isValid => violations.isEmpty;

  bool has(String code) => violations.any((v) => v.code == code);
}

/// Tunable thresholds for the plan invariants. Precision isn't the point —
/// structure is — so these have generous tolerances.
class PlanRules {
  const PlanRules({
    this.maxWeeklyRampFraction = 0.10,
    this.deloadMaxFraction = 0.75,
    this.maxWeeksBetweenDeloads = 4,
    this.longRunMaxFraction = 0.40,
    this.longRunCeilingMeters = 38000,
    this.week1Tolerance = 0.20,
    this.weekVolumeTolerance = 0.15,
    this.longRunTolerance = 0.05,
    this.requireExactSessionCount = true,
    this.requireTaper = true,
    this.requireDeloadCadence = true,
    this.rejectPastDays = true,
    this.keepBaseWeeksEasy = true,
  });

  /// Whether a base week ahead of the build ([SkeletonWeek.easyOnly]) must be
  /// easy running only.
  ///
  /// True for a week being generated. False for one being adjusted: a runner
  /// who asks for something quicker in one is allowed it.
  final bool keepBaseWeeksEasy;

  /// Whether a session may fall on a day that has already gone.
  ///
  /// True while a plan is being *generated*, false while a runner is adapting
  /// one they are already living in. See [PlanRules.adaptation].
  final bool rejectPastDays;

  /// The rules for a change the **runner asked for**.
  ///
  /// The tight tolerances exist to catch a model that quietly ignored the plan.
  /// They are wrong for a runner who is deviating on purpose — a sore calf is a
  /// better reason to cut a long run than the plan is to keep it, and refusing
  /// that would make the coach useless exactly when it matters.
  ///
  /// So a sanctioned deviation still has to be a *structurally sound week* —
  /// no back-to-back hard days, nothing on an unavailable day, no long run over
  /// the ceiling — but it is allowed to depart from the slot it came from.
  /// Everything that protects the runner stays; only the fidelity-to-plan
  /// checks relax.
  const PlanRules.adaptation()
    : maxWeeklyRampFraction = 0.10,
      deloadMaxFraction = 0.75,
      maxWeeksBetweenDeloads = 4,
      longRunMaxFraction = 0.40,
      longRunCeilingMeters = 38000,
      week1Tolerance = 0.20,
      // A runner cutting a session should not be told their week no longer
      // matches a plan they are deliberately changing.
      weekVolumeTolerance = 0.60,
      longRunTolerance = 0.60,
      // Dropping a session is the runner's call — "I can only get out three
      // times this week" is a fact, not a violation. Adding one they have no
      // day for still is, so the check becomes a ceiling rather than an equals.
      requireExactSessionCount = false,
      requireTaper = true,
      requireDeloadCadence = true,
      // **Off for an adaptation, and this is load-bearing.** A runner adjusting
      // on Thursday is holding a week that already contains Monday, and telling
      // them Monday is in the past would refuse every mid-week change they
      // could possibly make.
      rejectPastDays = false,
      keepBaseWeeksEasy = false;

  /// The rules for a plan that **holds a level** rather than climbing to one —
  /// a [PlanShape.rhythm].
  ///
  /// Almost every invariant in this file is about progression: ramp caps,
  /// deload cadence, a taper at the end. None of them mean anything for "5 km
  /// every Saturday", and applied to it they reject a perfectly good plan —
  /// there is no peak to deload from and no date to taper into. What survives
  /// is what protects the runner: the long run stays a sane fraction of the
  /// week, sessions land on days they are free, hard days do not stack.
  const PlanRules.rhythm()
    : maxWeeklyRampFraction = 0.10,
      deloadMaxFraction = 0.75,
      maxWeeksBetweenDeloads = 4,
      longRunMaxFraction = 0.40,
      longRunCeilingMeters = 38000,
      week1Tolerance = 0.20,
      weekVolumeTolerance = 0.25,
      longRunTolerance = 0.40,
      requireExactSessionCount = false,
      requireTaper = false,
      requireDeloadCadence = false,
      rejectPastDays = true,
      keepBaseWeeksEasy = true;

  /// The rules for a [PlanShape.horizon] — ramps like a block, with nothing to
  /// taper into.
  const PlanRules.horizon()
    : maxWeeklyRampFraction = 0.10,
      deloadMaxFraction = 0.75,
      maxWeeksBetweenDeloads = 4,
      longRunMaxFraction = 0.40,
      longRunCeilingMeters = 38000,
      week1Tolerance = 0.20,
      weekVolumeTolerance = 0.15,
      longRunTolerance = 0.05,
      requireExactSessionCount = true,
      requireTaper = false,
      requireDeloadCadence = true,
      rejectPastDays = true,
      keepBaseWeeksEasy = true;

  /// The rule set for [shape]. The one place the mapping lives, so a new shape
  /// is a compile error here rather than a silently-wrong validation.
  factory PlanRules.forShape(PlanShape shape) => switch (shape) {
    PlanShape.block => const PlanRules(),
    PlanShape.horizon => const PlanRules.horizon(),
    PlanShape.rhythm || PlanShape.log => const PlanRules.rhythm(),
  };

  final double maxWeeklyRampFraction;
  final double deloadMaxFraction;
  final int maxWeeksBetweenDeloads;
  final double longRunMaxFraction;
  final double longRunCeilingMeters;
  final double week1Tolerance;
  final double weekVolumeTolerance;

  /// Whether a week must contain exactly [RunnerProfile.daysPerWeek] sessions.
  ///
  /// True when generating: a plan that quietly drops a day is a broken plan.
  /// False when adapting: the runner is allowed to do less than they planned.
  final bool requireExactSessionCount;

  /// How far a generated week's long run may drift from the long run its
  /// skeleton slot declares. Tighter than [weekVolumeTolerance] because the
  /// slot's long run is shown to the runner on the plan arc as a single number,
  /// so drift here reads as two screens contradicting each other. Floored at
  /// [prescribedGridSlackMeters] where it is applied, since the week rounds to
  /// whole kilometres and the slot does not.
  final double longRunTolerance;

  /// Whether the final week must be a taper below peak. Only a block has an
  /// endpoint; a taper without a date is a guess about a race nobody entered.
  final bool requireTaper;

  /// Whether a deload is required every [maxWeeksBetweenDeloads] weeks. A plan
  /// that never climbs has nothing to back off from.
  final bool requireDeloadCadence;
}

/// Validates the skeleton (the arc) against the runner's profile.
///
/// **The model proposes, the validator disposes** — long-horizon generation
/// degrades structurally in ways invisible on inspection, so every invariant is
/// checked here.
ValidationResult validateSkeleton(
  PlanSkeleton skeleton,
  RunnerProfile profile, {
  PlanRules rules = const PlanRules(),
  // Opt-in for the same reason validateWeek's date rules are (see its own
  // doc): the skeleton itself carries no calendar, only whoever holds the
  // plan's start date does. [PlanRepository.create] is the caller that has
  // one, and is the gate everything reaching disk passes through either way
  // (EDGE-18).
  DateTime? startDate,
}) {
  final v = <Violation>[];
  final weeks = skeleton.weeks;
  if (weeks.isEmpty) {
    return const ValidationResult(<Violation>[
      Violation('empty', 'skeleton has no weeks'),
    ]);
  }

  // Week 1 close to the runner's stated current volume.
  final week1 = weeks.first.volumeMeters;
  if ((week1 - profile.currentWeeklyMeters).abs() >
      profile.currentWeeklyMeters * rules.week1Tolerance) {
    v.add(
      Violation(
        'week1_volume',
        'week 1 (${week1.round()} m) is not within '
            '${(rules.week1Tolerance * 100).round()}% of current '
            '${profile.currentWeeklyMeters.round()} m',
      ),
    );
  }

  for (var i = 1; i < weeks.length; i++) {
    final prev = weeks[i - 1];
    final cur = weeks[i];

    // Deload weeks drop volume rather than ramp.
    if (cur.isDeload) {
      if (cur.volumeMeters > prev.volumeMeters * rules.deloadMaxFraction) {
        v.add(
          Violation(
            'deload_volume',
            'deload week ${cur.index} (${cur.volumeMeters.round()} m) is not '
                '<= ${(rules.deloadMaxFraction * 100).round()}% of the prior '
                '${prev.volumeMeters.round()} m',
          ),
        );
      }
      continue;
    }

    // The first week back from a deload may jump back up.
    if (prev.isDeload) continue;

    // Otherwise the weekly ramp is capped (a small absolute slack avoids
    // false positives on rounding).
    if (cur.volumeMeters >
        prev.volumeMeters * (1 + rules.maxWeeklyRampFraction) + 1) {
      v.add(
        Violation(
          'volume_ramp',
          'week ${cur.index} ramps > ${(rules.maxWeeklyRampFraction * 100).round()}% '
              '(${prev.volumeMeters.round()} -> ${cur.volumeMeters.round()} m)',
        ),
      );
    }
  }

  // A deload at least every N weeks (only meaningful for longer plans, and
  // only for plans that climb at all).
  if (rules.requireDeloadCadence &&
      weeks.length > rules.maxWeeksBetweenDeloads) {
    var sinceDeload = 0;
    for (final w in weeks) {
      sinceDeload = w.isDeload ? 0 : sinceDeload + 1;
      if (sinceDeload > rules.maxWeeksBetweenDeloads) {
        v.add(
          Violation(
            'deload_cadence',
            'more than ${rules.maxWeeksBetweenDeloads} weeks without a deload by '
                'week ${w.index}',
          ),
        );
        break;
      }
    }
  }

  // A taper at the end: the final week is a taper phase, below peak volume.
  // Skipped where there is nothing to taper into.
  if (rules.requireTaper) {
    final peak = weeks
        .map((w) => w.volumeMeters)
        .reduce((a, b) => a > b ? a : b);
    final last = weeks.last;
    if (last.phase != Phase.taper) {
      v.add(
        Violation(
          'taper_missing',
          'final week ${last.index} is ${last.phase.name}, not a taper',
        ),
      );
    }
    if (last.volumeMeters >= peak) {
      v.add(
        Violation(
          'taper_volume',
          'final week (${last.volumeMeters.round()} m) is not below peak '
              '(${peak.round()} m)',
        ),
      );
    }
  }

  _checkLongRuns(weeks, rules, v, runs: runsAWeek(profile));

  // Race day must fall in the final week (EDGE-18, ADR-0052). A plan that ends
  // the week before leaves the runner a long run on race day; one that ends
  // after it schedules the taper for when the race is over.
  //
  // Asked only where a new plan is made, because only those callers pass a
  // [startDate]. A plan already on the phone may end a week early, from when
  // one week was allowed, and nothing that loads, adapts or restores it comes
  // through here.
  if (startDate != null && profile.eventDate != null) {
    final int raceWeek = planWeeksTo(startDate, profile.eventDate!);
    // A race already behind the plan's own start is a stale profile, not a
    // short block — a different question, and not this function's to ask
    // (GoalDraft.issues refuses it long before a skeleton is built from
    // one). Asking it here as well would turn a profile carrying last
    // year's race into a skeleton failure instead of the plan simply
    // ignoring a date that is not its concern.
    if (raceWeek >= 1 && raceWeek != weeks.length) {
      v.add(
        Violation(
          'race_day_outside_final_week',
          'race day falls in week $raceWeek of ${weeks.length}, not the '
              'final week',
        ),
      );
      // Said as well when the race left room for a plan, so the fault is the
      // plan's length and not the date. It tells the model what to fix, and
      // stops a screen calling a far race too close.
      if (raceWeek >= kMinPlanWeeks) {
        v.add(
          Violation(
            'plan_length',
            'the plan must have exactly $raceWeek weeks to end in race week, '
                'and has ${weeks.length}',
          ),
        );
      }
    }
  }

  return ValidationResult(v);
}

/// Validates a generated week against its skeleton [slot] and the profile.
///
/// [soFar] is what has already happened in the week, when the caller knows. It
/// is opt-in for the same reason [weekStart] is — most callers have no log to
/// offer and generation has nothing to compare against at all — and it turns on
/// the one rule about the past, plus the correction to the long-run share that
/// rule makes necessary.
ValidationResult validateWeek(
  TrainingWeek week,
  SkeletonWeek slot,
  RunnerProfile profile, {
  PlanRules rules = const PlanRules(),
  DateTime? weekStart,
  DateTime? now,
  WeekAsRun? soFar,
}) {
  final v = <Violation>[];
  final runs = week.runs.toList();

  // Session count against the runner's stated days per week. Exact when
  // generating; a ceiling when the runner is adapting their own week.
  final tooMany = runs.length > profile.daysPerWeek;
  if (rules.requireExactSessionCount
      ? runs.length != profile.daysPerWeek
      : tooMany) {
    v.add(
      Violation(
        'session_count',
        '${runs.length} run days '
            '${tooMany ? 'exceeds' : 'does not match'} '
            'the ${profile.daysPerWeek} available',
      ),
    );
  }

  // Sessions only on days the runner said they're available. Every session, not
  // just the runs: a strength day the runner cannot make is as wrong as a run
  // they cannot make.
  for (final s in week.sessions) {
    if (s.kind == SessionKind.rest) continue;
    if (!profile.availableWeekdays.contains(s.weekday)) {
      v.add(
        Violation(
          'unavailable_day',
          'a session falls on weekday ${s.weekday}, which is not available',
        ),
      );
    }
  }

  // **The two date rules, and the only ones in this file.**
  //
  // Everything else here is about shape -- volume, ramp, spacing -- and none of
  // it has ever needed a calendar. That was the gap: a plan generated on a
  // Friday put the current week's sessions on the Tuesday, Wednesday and
  // Thursday that had already gone, and the final week prescribed a 5 km run on
  // race day itself. Both passed every check, because no check could see a
  // date.
  //
  // They are opt-in through [weekStart] rather than mandatory, because the plan
  // model deliberately carries no dates at all -- a [PlannedSession] knows only
  // its weekday, and dates are reattached by [StoredPlan] at read time. The
  // caller that has the calendar passes it; the many that do not are unchanged.
  // Whether this is the week the race is in. Known only to a caller with a
  // calendar, like the date rules below, and it changes what the week is
  // measured against (ADR-0044).
  var raceWeek = false;
  if (weekStart != null) {
    final DateTime start = DateTime(
      weekStart.year,
      weekStart.month,
      weekStart.day,
    );
    final DateTime? today = now == null
        ? null
        : DateTime(now.year, now.month, now.day);
    final DateTime? race = profile.eventDate == null
        ? null
        : DateTime(
            profile.eventDate!.year,
            profile.eventDate!.month,
            profile.eventDate!.day,
          );

    raceWeek =
        race != null &&
        !race.isBefore(start) &&
        daysBetweenDates(start, race) < 7;

    // **The race is the long run in race week.** A second one, the day before
    // or any other day, is the one thing a week cannot ask for and still be
    // the week of a race. One already run is a matter of record and stands.
    if (raceWeek) {
      final settled = soFar?.settledWeekdays ?? const <int>{};
      if (week.sessions.any(
        (s) => s.kind == SessionKind.long && !settled.contains(s.weekday),
      )) {
        v.add(
          const Violation(
            'long_run_in_race_week',
            'a long run is scheduled in the week of the race',
          ),
        );
      }
    }

    for (final s in week.sessions) {
      if (s.kind == SessionKind.rest) continue;
      // Not `start.add(Duration(days:))`: a duration is absolute time, so a
      // week spanning a daylight-saving change would land on 23:00 or 01:00
      // on the day after the one it meant, and the exact-midnight equality
      // check below (and the `session_in_the_past` day count) would miss.
      // `addDays` is `stored_plan.dart`'s DST-safe day arithmetic, the same
      // used to turn every other week index into a calendar date.
      final DateTime on = addDays(start, s.weekday - 1);

      // A day that has gone cannot be trained, and a plan that opens by
      // prescribing three of them starts life owing the runner an apology.
      if (rules.rejectPastDays && today != null && on.isBefore(today)) {
        v.add(
          Violation(
            'session_in_the_past',
            'a session falls on weekday ${s.weekday}, which was '
                '${daysBetweenDates(on, today)} day(s) ago',
          ),
        );
      }

      // **Race day is the event, not a training day** (ADR-0027). The whole
      // block is built to arrive at it, and the deterministic builder puts the
      // long run on the latest available weekday -- which in the final week is
      // usually the Sunday the race is on.
      if (race != null && on.isAtSameMomentAs(race)) {
        v.add(
          Violation(
            'session_on_race_day',
            'a ${s.kind.name} session falls on race day, which is the event',
          ),
        );
      }
    }
  }

  // **The third date rule, and the only one about the past.**
  //
  // A session the runner has already been out and run is not up for
  // negotiation. The revision may do what it likes with the days ahead; the
  // days behind are a matter of record.
  //
  // This exists because `adapt` is the one surface handed a week the runner is
  // living *inside*. Asked to rebalance on a Thursday, the model is looking at
  // three days it can tidy up, and tidying Monday means the runner is shown a
  // diff reading "Monday: 8 km easy — removed" for a run they did. The plan
  // stops describing their week and starts contradicting it, and Home, which
  // derives completion from the log rather than storing it (ADR-0017), then
  // reads a day that was done as a day that was never asked for.
  //
  // **Why a rule and not just the prompt.** The prompt carries the same
  // instruction (`ADAPT_INSTRUCTIONS` in supabase/functions/coach/surfaces.ts)
  // and it earns its place: a model told what happened gets it right first time,
  // and a refusal the model cannot act on only burns the attempt. But telling
  // is not the same as enforcing. The house rule is that the model proposes and
  // the validator disposes, and of everything a model can be wrong about, a
  // claim about what the runner did last Monday is the last one to take on
  // trust — it is the only claim here the app can check against something that
  // actually happened. The prompt makes it likely; this makes it true.
  //
  // Note what it does **not** do. It adds no fidelity-to-plan requirement to any
  // day still ahead: [PlanRules.adaptation] deliberately lets a runner drop
  // sessions and move volume around, and every one of those relaxations is
  // untouched. The past is pinned, the future is as free as it ever was — which
  // is the difference between a runner deviating on purpose and a model
  // rewriting their history.
  if (soFar != null) {
    for (final day in soFar.done) {
      final ran = day.prescribed!;
      final kept = week.runOn(day.weekday);
      // Same day, same kind, same distance. The tolerance is the prescribed
      // grid's own slack: both numbers are prescriptions on the whole-kilometre
      // grid, so anything inside half a kilometre is the same session written
      // twice, and refusing on it would be refusing on our own arithmetic.
      final unchanged =
          kept != null &&
          kept.kind == ran.kind &&
          (kept.distanceMeters - ran.distanceMeters).abs() <=
              prescribedGridSlackMeters;
      if (!unchanged) {
        v.add(
          Violation(
            'session_already_done',
            'weekday ${day.weekday} was already run and the revision '
                '${kept == null ? 'drops it' : 'changes it'}',
          ),
        );
      }
    }
  }

  // Strength is a session, not a run. A distance on one would land in the weekly
  // total and could be picked as the long run — so it is refused rather than
  // quietly zeroed, because a model that put 8 km on a gym session has
  // misunderstood the week, not made a typo.
  final strength = week.support.toList();
  for (final s in strength) {
    if (s.distanceMeters > 0) {
      v.add(
        Violation(
          'strength_distance',
          'a strength session carries ${s.distanceMeters.round()} m; strength '
              'work adds no running volume',
        ),
      );
      break;
    }
  }
  if (strength.length > profile.strengthDaysPerWeek) {
    v.add(
      Violation(
        'strength_count',
        '${strength.length} strength days exceeds the '
            '${profile.strengthDaysPerWeek} the runner asked for',
      ),
    );
  }

  // The steps are ours, not the model's, and are checked all the same: they
  // are what the runner is told to do rep by rep. A session with none passes,
  // which is every session the model writes: its steps are derived after this,
  // so it is never refused for, or told about, something it did not write.
  for (final s in week.sessions) {
    v.addAll(stepFaults(s));
  }

  // The weeks ahead of the build are easy running (ADR-0053).
  if (rules.keepBaseWeeksEasy && slot.easyOnly) {
    for (final s in runs) {
      if (!s.kind.isHard && s.kind != SessionKind.marathonPace) continue;
      v.add(
        Violation(
          'quality_in_base_week',
          'a ${s.kind.name} session on weekday ${s.weekday}, in a base week, '
              'which has only easy, recovery and long runs',
        ),
      );
    }
  }

  // Never two hard sessions on consecutive days.
  final hardDays = <int>[
    for (final s in runs)
      if (s.kind.isHard) s.weekday,
  ]..sort();
  for (var i = 1; i < hardDays.length; i++) {
    if (hardDays[i] - hardDays[i - 1] == 1) {
      v.add(
        Violation(
          'back_to_back_hard',
          'hard sessions on consecutive days (${hardDays[i - 1]} & ${hardDays[i]})',
        ),
      );
      break;
    }
  }

  // Long run within a sane fraction of the week.
  //
  // **This rule is about what is being asked for, measured against what will be
  // run**, and both halves of that move once [soFar] is in play — because after
  // a refit most of the week is history rather than prescription, and a rule
  // that cannot tell the two apart starts objecting to the runner's own log.
  //
  // The numerator skips a long run that has already happened. There is nothing
  // the runner could change to satisfy it: they went out on Saturday and ran
  // 17 km, and refusing the week for it would leave them holding a refusal with
  // no action in it.
  //
  // The denominator adds back the metres run on days the plan asked nothing of.
  // A refit credits an unplanned 12 km Wednesday by prescribing 12 km *less*, so
  // the week the runner actually runs is unchanged while the number this divides
  // by is 12 km smaller — and a long run that is 34% of their week gets reported
  // as 45% of it. Only the unplanned metres are added: the days the plan did ask
  // for are already in [TrainingWeek.volumeMeters], and counting them twice
  // would make the week look bigger than it is.
  //
  // The ceiling below stays on the week's actual longest run, unconditionally.
  // That one is not about balance, it is about what a body can be asked for, and
  // it applies whether or not the run has happened.
  final judgedLongRun = soFar == null
      ? week.longRunMeters
      : _longRunAhead(week, soFar);
  final judgedVolume = week.volumeMeters + (soFar?.unplannedMeters ?? 0);
  // Not asked of race week. It has no long run, and with two or three short
  // runs the longest of them is half the week by arithmetic alone.
  //
  // **The same arithmetic holds for a runner who goes out once or twice a
  // week, every week.** Held to 40%, no week they could be set passed: not the
  // coach's, on either try, and not the app's own. So the share allowed goes
  // with the number of runs, and for one or two it is given the grid's slack,
  // because 3 km over two runs can only be prescribed as 2 km and 1 km.
  //
  // The runs the runner does, not the runs in this week: a four-day runner
  // whose week has come down to two is still held to what four days allow.
  final runCount = runsAWeek(profile);
  final longRunCap = longRunShareCap(runCount, rules.longRunMaxFraction);
  final longRunSlack = runCount <= 2 ? prescribedGridSlackMeters : 1.0;
  if (!raceWeek && judgedLongRun > judgedVolume * longRunCap + longRunSlack) {
    v.add(
      Violation(
        'long_run_fraction',
        'long run (${judgedLongRun.round()} m) exceeds '
            '${(longRunCap * 100).round()}% of weekly volume',
      ),
    );
  }
  if (week.longRunMeters > rules.longRunCeilingMeters) {
    v.add(
      Violation(
        'long_run_ceiling',
        'long run (${week.longRunMeters.round()} m) exceeds the ceiling',
      ),
    );
  }

  // Weekly volume tracks the skeleton slot it was generated for. In race week
  // that is the slot less its long run, which the race replaces.
  final double slotVolume = raceWeek
      ? slot.beforeRaceMeters
      : slot.volumeMeters;
  if (slotVolume > 0 &&
      (week.volumeMeters - slotVolume).abs() >
          slotVolume * rules.weekVolumeTolerance) {
    v.add(
      Violation(
        'week_volume',
        'week volume (${week.volumeMeters.round()} m) is not within '
            '${(rules.weekVolumeTolerance * 100).round()}% of the slot '
            '(${slotVolume.round()} m)',
      ),
    );
  }

  // The long run tracks the slot's too. The plan arc shows the slot's long run,
  // so a week that quietly picks its own contradicts what the runner was shown
  // for that very week — checked separately from the fraction/ceiling bounds
  // above, which a divergent long run can satisfy perfectly well.
  //
  // Floored at half a kilometre because the week prescribes on the whole-
  // kilometre grid while the slot keeps the plan's exact working, so the two
  // legitimately differ by up to that much. Without the floor a 5.7 km slot
  // prescribed as 6 km is 330 m out against a 285 m band, and the app rejects
  // its own arithmetic — a rounding reported as a contradiction.
  final longRunBand = math.max(
    slot.longRunMeters * rules.longRunTolerance,
    prescribedGridSlackMeters,
  );
  if (!raceWeek &&
      slot.longRunMeters > 0 &&
      (week.longRunMeters - slot.longRunMeters).abs() > longRunBand) {
    v.add(
      Violation(
        'long_run_slot',
        'long run (${week.longRunMeters.round()} m) is not within '
            '${(rules.longRunTolerance * 100).round()}% of the slot '
            '(${slot.longRunMeters.round()} m)',
      ),
    );
  }

  return ValidationResult(v);
}

/// What is wrong with the steps of [session], or nothing.
///
/// A session with no steps has nothing wrong with it: a rest day, a strength
/// day and anything stored before 2.0.0 are all like that.
///
/// Reports the first kind of fault it meets, in the order that makes the next
/// question worth asking: steps that belong here, steps that each make sense,
/// steps in the right order, steps that fit the kind, steps that add up.
///
/// **It takes no paces, on purpose.** Each timed step carries the ground it was
/// counted as when it was derived, so a day that was right when it was stored
/// stays right after the runner gets faster or the rules in `session_steps.dart`
/// change. Measured again at today's pace, a stored day could fail and have a
/// whole refit refused over a session already run.
List<Violation> stepFaults(PlannedSession session) {
  final steps = session.steps;
  if (steps.isEmpty) return const <Violation>[];
  final where =
      'the ${session.kind.name} session on weekday ${session.weekday}';

  if (!session.kind.isRun) {
    return <Violation>[
      Violation('steps_without_a_run', '$where is not a run and has steps'),
    ];
  }
  if (!steps.every(_isWellFormed)) {
    return <Violation>[
      Violation(
        'step_malformed',
        '$where has a step with no length, no running effort, a pace range the '
            'wrong way round, or a repeat of fewer than two',
      ),
    ];
  }
  if (!_inOrder(steps)) {
    return <Violation>[
      Violation(
        'step_order',
        '$where is not one steady block, nor work with at most a warm-up '
            'before it and a cool-down after it',
      ),
    ];
  }
  if (!_fitKind(session.kind, steps)) {
    return <Violation>[
      Violation('step_kind', '$where has steps of another kind of session'),
    ];
  }
  final total = estimatedStepsMeters(steps);
  if ((total - session.distanceMeters).abs() > stepsToleranceMeters) {
    return <Violation>[
      Violation(
        'steps_total',
        'the steps of $where come to ${total.round()} m, not within '
            '${stepsToleranceMeters.round()} m of its '
            '${session.distanceMeters.round()} m',
      ),
    ];
  }
  return const <Violation>[];
}

bool _isWellFormed(SessionStep step) => switch (step) {
  RepeatStep() =>
    step.count >= 2 && _isWellFormed(step.work) && _isWellFormed(step.recovery),
  SingleStep(:final duration, :final countedMeters, :final pace) =>
    step.effort.isRun &&
        countedMeters.isFinite &&
        countedMeters > 0 &&
        (duration == null || duration > Duration.zero) &&
        (pace == null ||
            (pace.fast.secondsPerKilometer > 0 &&
                pace.fast.secondsPerKilometer <=
                    pace.slow.secondsPerKilometer)),
};

bool _inOrder(List<SessionStep> steps) {
  bool has(SessionStep step, StepRole role) =>
      step is SingleStep && step.role == role;

  if (steps.length == 1 && has(steps.single, StepRole.steady)) return true;
  final from = has(steps.first, StepRole.warmUp) ? 1 : 0;
  final to = steps.length - (has(steps.last, StepRole.coolDown) ? 1 : 0);
  if (from >= to) return false;
  return steps
      .sublist(from, to)
      .every(
        (s) => switch (s) {
          SingleStep() => s.role == StepRole.work,
          RepeatStep() =>
            s.work.role == StepRole.work &&
                s.recovery.role == StepRole.recovery,
        },
      );
}

/// Whether [steps] are the ones a [kind] session may have.
///
/// Easy, long and recovery runs and time trials are one block at their own
/// effort. Steady, threshold and interval sessions may also be work at their own
/// effort, between easy running, with recovery jogs. Assumes [_inOrder].
bool _fitKind(SessionKind kind, List<SessionStep> steps) {
  final hasWork =
      kind == SessionKind.marathonPace ||
      kind == SessionKind.threshold ||
      kind == SessionKind.interval;
  return steps.every(
    (s) => switch (s) {
      RepeatStep() =>
        hasWork &&
            s.work.effort == kind &&
            s.recovery.effort == SessionKind.recovery,
      SingleStep(role: StepRole.steady) => s.effort == kind,
      SingleStep(role: StepRole.work) => hasWork && s.effort == kind,
      SingleStep() => hasWork && s.effort == SessionKind.easy,
    },
  );
}

/// The longest run in [week] that has **not** already been run.
///
/// Zero when everything left in the week is behind the runner, which is the
/// right answer: a week with nothing still to do cannot be asking too much of
/// them.
double _longRunAhead(TrainingWeek week, WeekAsRun soFar) {
  final settled = soFar.settledWeekdays;
  var longest = 0.0;
  for (final s in week.runs) {
    if (settled.contains(s.weekday)) continue;
    if (s.distanceMeters > longest) longest = s.distanceMeters;
  }
  return longest;
}

void _checkLongRuns(
  List<SkeletonWeek> weeks,
  PlanRules rules,
  List<Violation> v, {
  required int runs,
}) {
  final cap = longRunShareCap(runs, rules.longRunMaxFraction);
  for (final w in weeks) {
    if (w.longRunMeters > w.volumeMeters * cap + 1) {
      v.add(
        Violation(
          'long_run_fraction',
          'week ${w.index} long run (${w.longRunMeters.round()} m) exceeds '
              '${(cap * 100).round()}% of volume',
        ),
      );
    }
    // A long run no week of one or two runs could have. The week's longest run
    // has to sit beside the slot's, and its runs have to come to the slot's
    // volume: with two runs the longest is at least half of that, so an outline
    // that gives them a third has every one of its weeks refused later.
    final reach =
        w.longRunMeters +
        math.max(
          w.longRunMeters * rules.longRunTolerance,
          prescribedGridSlackMeters,
        );
    final least = w.volumeMeters * (1 - rules.weekVolumeTolerance) / runs;
    if (runs <= 2 && w.longRunMeters > 0 && reach < least) {
      v.add(
        Violation(
          'long_run_too_short',
          'week ${w.index} long run (${w.longRunMeters.round()} m) is too '
              'short: with $runs runs a week the longest is at least '
              '${least.round()} m',
        ),
      );
    }
    if (w.longRunMeters > rules.longRunCeilingMeters) {
      v.add(
        Violation(
          'long_run_ceiling',
          'week ${w.index} long run (${w.longRunMeters.round()} m) exceeds the '
              'ceiling',
        ),
      );
    }
  }
}
