import 'package:meta/meta.dart';
import 'package:mgk_units/mgk_units.dart';

import 'session.dart';

/// What the app decided about a movement for next time.
enum ProgressionCall {
  /// Never done with a weight on it: nothing to go on.
  first,

  /// Every set reached the target last time, so the weight goes up a step.
  up,

  /// Not every set got there. The same weight, and the reps are the work.
  hold,

  /// Every set got there, but the next weight up is a big jump. The same
  /// weight for a couple more reps first.
  reps,

  /// The first set came up well short twice running. A step lighter.
  back,

  /// Long enough away that last time's weight is not today's. A step lighter.
  returning,

  /// No weight to move, so the reps are what there is to say.
  bodyweight,

  /// Timed or measured in distance. Opened as it was done last time.
  asBefore,
}

/// A movement's opening sets, and why they are what they are.
@immutable
class NextSets {
  const NextSets({
    required this.sets,
    required this.call,
    this.weight,
    this.from,
    this.target,
    this.lastReps = const <int>[],
    this.weeksAway,
    this.then,
    this.feel,
  });

  /// One per set the workout asks for. A zero weight is a blank field.
  final List<({int reps, double weightKg})> sets;

  final ProgressionCall call;

  /// What every set opens at. Null when there is no weight to give.
  final Mass? weight;

  /// What it was done at last time, when that differs from [weight].
  final Mass? from;

  /// The reps every set is asked for, and what moves the weight when all of
  /// them get there. Null when the workout names none and there is no history.
  final int? target;

  /// The reps done at the working weight last time, in the order done.
  final List<int> lastReps;

  /// Whole weeks since the movement was last done. Only for [returning].
  final int? weeksAway;

  /// The weight the extra reps are earning. Only for [ProgressionCall.reps].
  final Mass? then;

  /// The lifter's answer to "How did it feel?", when it is what made this
  /// differ from the plain rule: [SessionFeel.allOut] on a rise that was held,
  /// [SessionFeel.easy] on one that took two steps. Null otherwise, whatever
  /// they answered.
  final SessionFeel? feel;
}

/// Decides what a movement opens with, from what was actually lifted.
///
/// ## One rule for every way a session starts
///
/// There were two, and neither learned much. A session from a saved workout
/// copied last time set for set, so a weight never moved unless the lifter
/// moved it, and a set that went badly was handed back as the plan: in four
/// months of one real log, half of all sessions of a lift repeated the one
/// before exactly, and a third set of four reps was asked for at the same
/// weight for ten, six sessions running. A session from a coach's plan added
/// weight whenever the heaviest set beat the heaviest set before it, and a
/// heavier set for fewer reps beats a lighter one for more, so missing the reps
/// at a new weight earned another increase.
///
/// This is the rule both use.
///
/// ## The rule: reps first, then weight
///
/// A movement has a number of sets and a rep target. **The weight goes up when
/// every set reached the target, and not before.** Until then it stays, and
/// getting the later sets up to the target is the progress. Both halves are
/// progressive overload (c5-progressive-overload: adding reps at a fixed load
/// and adding load at fixed reps both work), and tying the increase to the
/// whole prescription is what stops the weight running ahead of the lifter.
///
/// The exceptions are the two cases where last time's weight is the wrong
/// place to start: the first set came up well short two sessions running, or
/// the movement has not been done for [gapWeeks] weeks.
///
/// ## A big jump is earned with reps
///
/// The next dumbbell up from 9 kg is 10, which is 11% heavier, and that is why
/// a lateral raise sits at one weight for months: ten reps at 9 does not mean
/// ten at 10. When the step is more than [bigJump] of the weight, every set
/// has to beat the target by [extraReps] before the weight moves. The 2 to 10%
/// band is the old ACSM guidance (c17-when-to-add-weight), which is a
/// convention and not a finding, and so is this.
///
/// ## How the session felt tempers the rise it earned
///
/// Asked when a session ends, and only ever about a rise (decision 0014).
/// **All out** holds it: the same weight once more, and getting there again
/// earns it as usual. **Easy** makes it two steps, as long as the two together
/// are no big jump; past [bigJump] it is one. Any other answer, or none, is
/// the rule as it stands. So is a weight that did not earn a rise, one that is
/// coming down, and a return after [gapWeeks] weeks: how a session felt a
/// month ago says nothing about today.
///
/// ## The target, when the workout names none
///
/// A workout saved from a session carries set counts and no rep target, so
/// most movements arrive here without one. The target is then the reps this
/// lifter usually opens the movement with: the commonest first set of their
/// recent sessions. Last time's best would do for one session and then drift:
/// seven reps at a new weight would become the target, and the weight would
/// climb while the reps fell.
///
/// ## The working weight, not the heaviest
///
/// A session's weight for a movement is the one most of its sets were done at.
/// One heavier set tried for six does not make that the weight, and a lighter
/// opener does not hold the rest back. Every set opens at it: a set that
/// dipped last time is not next time's prescription. A pyramid, where no
/// weight was done twice, opens at its middle weight.
///
/// ## Steps come from the lifter's own log
///
/// A cable stack that goes 45, 49, 54, 59 and a rack of dumbbells that goes up
/// in twos are facts about one gym, and this app has no table of them. But the
/// lifter has typed them in: the next weight up is the next one they have
/// actually used on this movement, when there is one close enough, and
/// otherwise the size of their last step. Only a movement with one weight in
/// its history falls back to [defaultStep].
abstract final class Progression {
  /// Weeks away after which a movement comes back a step lighter.
  static const int gapWeeks = 4;

  /// How far short of the target the first set has to fall, twice running, for
  /// the weight to come down. The first set is the fresh one: later sets
  /// falling away is fatigue or short rest, and holding the weight answers it.
  static const int shortBy = 2;

  /// A step bigger than this share of the weight is a big jump.
  static const double bigJump = 0.10;

  /// How far past the target every set has to go to earn a big jump.
  static const int extraReps = 2;

  /// How many sessions back the usual reps are read from.
  static const int _usualOver = 8;

  /// The furthest a step may reach, as a share of the weight. Past it, a
  /// heavier weight in the log is a different thing (another machine, a typo)
  /// and not the next rung.
  static const double _reach = 0.25;

  static NextSets next({
    required String movement,
    required int sets,
    required List<Session> log,
    required DateTime now,
    int? repTarget,
    String? equipment,
    MassUnit unit = MassUnit.kilograms,
    String? excludeSessionId,
  }) {
    final count = sets.clamp(1, SessionLimits.setsPerMovement);
    final history = _history(log, movement, excludeSessionId);

    List<({int reps, double weightKg})> open(double kg, int reps) =>
        List<({int reps, double weightKg})>.filled(count, (
          reps: reps.clamp(0, SessionLimits.maxReps),
          weightKg: kg.clamp(0, SessionLimits.maxWeightKg).toDouble(),
        ));

    if (history.isEmpty) {
      return NextSets(
        sets: open(0, repTarget ?? 0),
        call: ProgressionCall.first,
        target: repTarget,
      );
    }

    final last = history.first;

    // Time and distance are not reps and load. Opened as it was done.
    if (last.reps.isEmpty) {
      return NextSets(
        sets: <({int reps, double weightKg})>[
          for (var i = 0; i < count; i++)
            (
              reps: repTarget ?? 0,
              weightKg: last
                  .raw[i < last.raw.length ? i : last.raw.length - 1]
                  .weightKg,
            ),
        ],
        call: ProgressionCall.asBefore,
        target: repTarget,
      );
    }

    final target = repTarget ?? _usual(history);

    if (last.kg <= 0) {
      return NextSets(
        sets: open(0, target),
        call: ProgressionCall.bodyweight,
        target: target,
        lastReps: last.reps,
      );
    }

    final ladder = _ladder(history);
    final step = _step(ladder, last.kg, equipment, unit);
    final weeks = now.difference(last.on).inDays ~/ 7;

    NextSets at(double kg, ProgressionCall call, {SessionFeel? feel}) =>
        NextSets(
          sets: open(kg, target),
          call: call,
          feel: feel,
          weight: Mass.kilograms(kg),
          from: (kg - last.kg).abs() < _gram ? null : Mass.kilograms(last.kg),
          target: target,
          lastReps: last.reps,
          weeksAway: call == ProgressionCall.returning ? weeks : null,
        );

    // A step down with nowhere to go (the lightest weight there is) is the
    // same weight, and is said as one.
    final lower = _down(ladder, last.kg, step);
    final canDrop = lower < last.kg - _gram;

    if (weeks >= gapWeeks && canDrop) {
      return at(lower, ProgressionCall.returning);
    }

    final reached = last.reps.where((r) => r >= target).length;
    if (reached >= count) {
      final higher = _up(ladder, last.kg, step);
      final more = (target + extraReps).clamp(1, SessionLimits.maxReps);
      final big = higher > last.kg * (1 + bigJump) + _gram;
      if (big && last.reps.where((r) => r >= more).length < count) {
        return NextSets(
          sets: open(last.kg, more),
          call: ProgressionCall.reps,
          weight: Mass.kilograms(last.kg),
          target: more,
          lastReps: last.reps,
          then: Mass.kilograms(higher),
        );
      }
      final feel = weeks >= gapWeeks ? null : last.feel;
      if (feel == SessionFeel.allOut) {
        // The reps that earned it, so the same session again earns it again.
        final reps = big ? more : target;
        return NextSets(
          sets: open(last.kg, reps),
          call: ProgressionCall.hold,
          weight: Mass.kilograms(last.kg),
          target: reps,
          lastReps: last.reps,
          feel: feel,
        );
      }
      if (feel == SessionFeel.easy) {
        final further = _up(
          ladder,
          higher,
          _step(ladder, higher, equipment, unit),
        );
        if (further <= last.kg * (1 + bigJump) + _gram) {
          return at(further, ProgressionCall.up, feel: feel);
        }
      }
      return at(higher, ProgressionCall.up);
    }

    // Short on the fresh set, at this weight, two sessions running.
    bool short(_Performance p) =>
        (p.kg - last.kg).abs() < _gram && p.reps.first <= target - shortBy;
    if (canDrop && history.length >= 2 && short(last) && short(history[1])) {
      return at(lower, ProgressionCall.back);
    }

    return at(last.kg, ProgressionCall.hold);
  }

  /// The step used for a movement with no second weight in its history.
  ///
  /// A guess at a gym, and deliberately a small one: an increase that turns
  /// out to be loadable and light costs a session, one that is too big costs
  /// the set. Matched on the catalogue's equipment; a movement somebody typed
  /// themselves has none and takes the barbell's.
  static double defaultStep(String? equipment, double kg, MassUnit unit) {
    final kind = (equipment ?? '').toLowerCase();
    if (unit.isMetric) {
      if (kind == 'dumbbell') return kg < 10 ? 1 : 2;
      if (kind == 'machine' || kind == 'cable') return 5;
      return 2.5;
    }
    final pounds = switch (kind) {
      'dumbbell' => kg < 10 ? 2.5 : 5.0,
      'machine' || 'cable' => 10.0,
      _ => 5.0,
    };
    return pounds * kilogramsPerPound;
  }

  static const double _gram = 0.001;

  /// The reps this lifter usually opens the movement with: the commonest
  /// first set of their last [_usualOver] sessions of it, and the lower of two
  /// as common, so a session of extra reps asked for by a big jump does not
  /// become the new target.
  static int _usual(List<_Performance> history) {
    final firsts = <int>[
      for (final p in history.take(_usualOver))
        if (p.reps.isNotEmpty) p.reps.first,
    ];
    var usual = firsts.first;
    var most = 0;
    for (final r in firsts) {
      final n = firsts.where((o) => o == r).length;
      if (n > most || (n == most && r < usual)) {
        most = n;
        usual = r;
      }
    }
    return usual;
  }

  /// Every finished session of [movement] with a counted set, newest first.
  static List<_Performance> _history(
    List<Session> log,
    String movement,
    String? excludeSessionId,
  ) {
    final name = movement.trim().toLowerCase();
    final out = <_Performance>[];
    for (final session in log) {
      if (session.isInProgress || session.id == excludeSessionId) continue;
      final raw = <SessionSet>[
        for (final e in session.exercises)
          if (e.name.trim().toLowerCase() == name)
            // Something was done: reps, or time, or distance. A row ticked
            // with nothing in it is in older logs and is not a set.
            for (final s in e.workingSets)
              if (s.reps >= 1 ||
                  (s.durationS ?? 0) > 0 ||
                  (s.distanceM ?? 0) > 0)
                s,
      ];
      if (raw.isEmpty) continue;
      out.add(_Performance.of(session.startedAt, raw, session.feel));
    }
    return out..sort((a, b) => b.on.compareTo(a.on));
  }

  /// Every weight this lifter has used on the movement, lightest first.
  static List<double> _ladder(List<_Performance> history) {
    final rungs = <double>[];
    for (final p in history) {
      for (final s in p.raw) {
        if (s.reps < 1 || s.weightKg <= 0) continue;
        if (!rungs.any((r) => (r - s.weightKg).abs() < _gram)) {
          rungs.add(s.weightKg);
        }
      }
    }
    return rungs..sort();
  }

  /// The size of one step at [kg].
  ///
  /// The gap to the nearest weight the lifter has used either side of it, when
  /// there is one in reach, and [defaultStep] when [kg] is the only weight
  /// they have used.
  ///
  /// **Never bigger than the default on plates and dumbbells.** Those go up in
  /// known sizes, so a gap wider than that is somebody skipping a pair, and
  /// 26 then 30 is not a rack that goes up in fours. A stack is the opposite
  /// case: nobody but the lifter knows what its plates weigh, so there the gap
  /// they have actually used is the best information there is.
  static double _step(
    List<double> ladder,
    double kg,
    String? equipment,
    MassUnit unit,
  ) {
    final fallback = defaultStep(equipment, kg, unit);
    double? nearest;
    for (final rung in ladder) {
      final gap = (rung - kg).abs();
      if (gap < _gram || gap > kg * _reach) continue;
      if (nearest == null || gap < nearest) nearest = gap;
    }
    if (nearest == null) return fallback;
    final kind = (equipment ?? '').toLowerCase();
    final stack = kind == 'machine' || kind == 'cable';
    return stack || nearest < fallback ? nearest : fallback;
  }

  static double _up(List<double> ladder, double kg, double step) {
    for (final rung in ladder) {
      if (rung > kg + _gram && rung <= kg * (1 + _reach)) return rung;
    }
    return kg + step;
  }

  static double _down(List<double> ladder, double kg, double step) {
    for (final rung in ladder.reversed) {
      if (rung < kg - _gram && rung >= kg * (1 - _reach)) return rung;
    }
    final lower = kg - step;
    return lower > 0 ? lower : kg;
  }
}

/// One session's work on a movement.
class _Performance {
  const _Performance({
    required this.on,
    required this.raw,
    required this.kg,
    required this.reps,
    required this.feel,
  });

  factory _Performance.of(
    DateTime on,
    List<SessionSet> raw,
    SessionFeel? feel,
  ) {
    final counted = <SessionSet>[
      for (final s in raw)
        if (s.reps >= 1) s,
    ];
    if (counted.isEmpty) {
      return _Performance(
        on: on,
        raw: raw,
        kg: 0,
        reps: const <int>[],
        feel: feel,
      );
    }
    // The weight most sets were done at. When several are as common, the
    // middle one, and the lower of two: after 80, 85 and 90 the session opens
    // at 85. The heaviest would ask for every set at a weight that was done
    // once, and the lightest would throw away the ramp.
    int setsAt(double kg) => counted
        .where((o) => (o.weightKg - kg).abs() < Progression._gram)
        .length;
    final weights = <double>[];
    for (final s in counted) {
      if (!weights.any((w) => (w - s.weightKg).abs() < Progression._gram)) {
        weights.add(s.weightKg);
      }
    }
    weights.sort();
    final most = weights.map(setsAt).reduce((a, b) => a > b ? a : b);
    final common = <double>[
      for (final w in weights)
        if (setsAt(w) == most) w,
    ];
    final kg = common[(common.length - 1) ~/ 2];
    return _Performance(
      on: on,
      raw: raw,
      kg: kg,
      feel: feel,
      reps: <int>[
        for (final s in counted)
          // A heavier set counts toward the target at this weight: whoever did
          // ten at 75 could have done ten at 68.
          if (s.weightKg >= kg - Progression._gram) s.reps,
      ],
    );
  }

  final DateTime on;

  /// Every counted set, in the order done.
  final List<SessionSet> raw;

  /// The working weight. Zero for bodyweight.
  final double kg;

  /// Reps of the sets done at the working weight or above it, in order. Empty
  /// when nothing was counted in reps.
  final List<int> reps;

  /// How the session it was done in felt.
  final SessionFeel? feel;
}

/// The decision, said to a person.
extension NextSetsDisplay on NextSets {
  /// One line under the movement's name, or null when there is nothing worth
  /// saying. In the lifter's own unit.
  ///
  /// It does not repeat what was done last time: the card says that on the
  /// line above ("Last time · 12 Aug · 30 kg × 10, 10, 4"), and this is what
  /// the app made of it.
  String? reason(MassUnit unit) {
    final w = weight?.label(unit);
    final f = from?.label(unit);
    final n = sets.length;
    final all = n == 1 ? 'the set of $target' : 'all $n sets of $target';
    return switch (call) {
      ProgressionCall.first =>
        target == null
            ? null
            : 'Pick a weight you could do $target with comfortably, '
                  'and leave a couple in the tank.',
      ProgressionCall.up when feel == SessionFeel.easy =>
        'Up two steps to $w. You got $all at $f, and said it was easy.',
      ProgressionCall.up => 'Up to $w. You got $all at $f.',
      ProgressionCall.hold when feel == SessionFeel.allOut =>
        'Holding $w. You got every set, and said it was all out.',
      ProgressionCall.hold => '$w again. ${_capital(all)} moves it up.',
      ProgressionCall.reps =>
        '$w again, for $target this time. ${then?.label(unit)} is a big jump, '
            'so $all first.',
      ProgressionCall.back =>
        'Down to $w. The first set came up short twice at $f.',
      // The weight first, in every line: it is what the eye is after.
      ProgressionCall.returning =>
        '$w, a step lighter. $weeksAway weeks since you did this.',
      ProgressionCall.bodyweight || ProgressionCall.asBefore => null,
    };
  }
}

String _capital(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
