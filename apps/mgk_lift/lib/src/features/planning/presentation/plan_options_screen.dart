import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../../coaching/presentation/coach_conversation.dart';
import '../../tracking/domain/workout_library.dart';
import '../../tracking/presentation/today_words.dart';
import '../domain/coach_planner.dart';
import '../domain/plan_builder.dart';
import '../domain/standing_plan.dart';
import '../domain/week_of_workouts.dart';

/// What somebody chose on [PlanOptionsScreen].
sealed class PlanPick {
  const PlanPick();
}

/// Their own routine, as it is.
class PickRoutine extends PlanPick {
  const PickRoutine(this.week);
  final Map<int, DayChoice> week;
}

/// A plan the coach wrote. [overWorkouts] is the one built from their
/// routine: its days are their saved workouts, changed.
class PickCoach extends PlanPick {
  const PickCoach(this.built, {required this.overWorkouts});
  final BuiltPlan built;
  final bool overWorkouts;
}

/// Asks the coach for a plan: one coaching request. See [CoachPlanner.plan].
typedef AskCoach = Future<BuiltPlan> Function({required bool different});

/// The plans on offer to somebody who already has a routine.
///
/// **Why there is a choice at all.** *Build a plan* used to ask four
/// questions and save whatever the coach wrote, over the top of whatever the
/// lifter was doing. Somebody who trains push, pull and legs from their own
/// workouts was handed an upper / lower with no say in it. Here their own
/// routine is the first thing on the screen, ready to use, and the coach is
/// asked only if they want it asked.
///
/// **Why the coach is asked on a tap.** Each ask is a coaching request (two,
/// when the first plan is sent back by the checks), and the lifter who only
/// wants their week on the Plan tab should not spend one to get it.
///
/// **Why the changes are worked out here.** The coach says what it changed
/// and why, in words. What is listed under each day is the difference
/// between its day and the saved workout, taken by the app, so nothing
/// changes that is not on the screen.
class PlanOptionsScreen extends StatefulWidget {
  const PlanOptionsScreen({
    super.key,
    required this.routine,
    required this.saved,
    required this.ask,
    this.lookedOver,
    this.different,
  });

  /// Answers already in hand, as if each had been asked for. For previews and
  /// the screen board: the app itself always opens with neither.
  final BuiltPlan? lookedOver;
  final BuiltPlan? different;

  /// Their routine, by weekday: see `routineWeek`.
  final Map<int, DayChoice> routine;

  final List<SavedWorkout> saved;

  final AskCoach ask;

  static Future<PlanPick?> open(
    BuildContext context, {
    required Map<int, DayChoice> routine,
    required List<SavedWorkout> saved,
    required AskCoach ask,
  }) => Navigator.of(context).push<PlanPick>(
    MaterialPageRoute<PlanPick>(
      builder: (_) =>
          PlanOptionsScreen(routine: routine, saved: saved, ask: ask),
    ),
  );

  @override
  State<PlanOptionsScreen> createState() => _PlanOptionsScreenState();
}

/// One ask of the coach: not made, waiting, answered or failed.
class _Ask {
  bool waiting = false;
  BuiltPlan? built;
  String? failure;
}

class _PlanOptionsScreenState extends State<PlanOptionsScreen> {
  late final _Ask _lookedOver = _Ask()..built = widget.lookedOver;
  late final _Ask _different = _Ask()..built = widget.different;

  Future<void> _askFor(_Ask ask, {required bool different}) async {
    setState(() {
      ask.waiting = true;
      ask.failure = null;
    });
    BuiltPlan? built;
    String? failure;
    try {
      final answer = await widget.ask(different: different);
      if (answer.fromCoach) {
        built = answer;
      } else {
        // The builder's standard week is what somebody with no plan is given
        // when the coach cannot write one. Here they have a plan to fall back
        // on already, their own, so a failure is said and not papered over.
        failure =
            answer.coachFailure?.message ??
            'Your coach could not write a plan that passed its checks. '
                'Ask again, or keep your routine.';
      }
    } on PlanException catch (e) {
      failure = e.failure.message;
    } on Object {
      failure = PlanFailure.unavailable.message;
    }
    if (!mounted) return;
    setState(() {
      ask.waiting = false;
      ask.built = built;
      ask.failure = failure;
    });
  }

  void _pick(PlanPick pick) => Navigator.of(context).pop(pick);

  @override
  Widget build(BuildContext context) {
    final days = widget.routine.keys.toList()..sort();
    return Scaffold(
      backgroundColor: AppColors.ground,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const PageHead('Your plan'),
            Expanded(
              // Built whole, so what is read out and what is found does not
              // depend on how far down the page somebody is.
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.sm,
                  AppSpacing.screen,
                  AppSpacing.xxl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'You already train from your own workouts, so that is '
                      'where this starts. Keep it as it is, or ask your coach.',
                      style: LiftType.text(
                        16,
                        color: AppColors.textBody,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // ---- 1. theirs, as it is ----------------------------
                    _Option(
                      title: 'Your routine',
                      body:
                          'The workouts you already do, on the days you gave. '
                          'Nothing in them changes.',
                      children: <Widget>[
                        _Days(<_Day>[
                          for (final d in days)
                            _Day(
                              weekday: d,
                              name: widget.routine[d]!.label,
                              lifts: widget.routine[d]!.movementCount,
                            ),
                        ]),
                        const SizedBox(height: AppSpacing.lg),
                        // The filled one: it is ready, and costs nothing.
                        SlabButton(
                          label: 'Keep my routine',
                          onPressed: () => _pick(PickRoutine(widget.routine)),
                        ),
                      ],
                    ),

                    // ---- 2. theirs, looked over -------------------------
                    _Option(
                      title: 'Your routine, looked over',
                      body:
                          'Your coach reads the same workouts and your log, '
                          'and changes only what it can give a reason for.',
                      children: _asked(
                        _lookedOver,
                        different: false,
                        waiting:
                            'Your coach is reading your routine. This can '
                            'take a minute.',
                        answered: (built) => _lookedOverDays(built.plan),
                      ),
                    ),

                    // ---- 3. not theirs ----------------------------------
                    _Option(
                      title: 'Something different',
                      body:
                          'Another way of dividing the same days, built from '
                          'what you have been lifting.',
                      children: _asked(
                        _different,
                        different: true,
                        waiting:
                            'Your coach is writing it. This can take a '
                            'minute.',
                        answered: (built) => <Widget>[
                          _Days(<_Day>[
                            for (final (i, day) in built.plan.dayOrder.indexed)
                              if (i < built.plan.weekdays.length)
                                _Day(
                                  weekday: built.plan.weekdays[i],
                                  name: day,
                                  lifts: built.plan.slots[day]?.length ?? 0,
                                  under: <String>[
                                    (built.plan.slots[day] ??
                                            const <MovementSlot>[])
                                        .map((s) => s.movement)
                                        .join(', '),
                                  ],
                                ),
                          ]),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// What an option that needs the coach shows: the button to ask, the wait,
  /// the failure with a way to ask again, or the answer.
  List<Widget> _asked(
    _Ask ask, {
    required bool different,
    required String waiting,
    required List<Widget> Function(BuiltPlan built) answered,
  }) {
    if (ask.waiting) return <Widget>[ConversationWait(words: waiting)];
    if (ask.built case final built?) {
      return <Widget>[
        if (built.plan.rationale case final String why when why.isNotEmpty) ...[
          CoachFrame(line: why),
          const SizedBox(height: AppSpacing.lg),
        ],
        ...answered(built),
        const SizedBox(height: AppSpacing.lg),
        SlabButton(
          label: 'Use this',
          filled: false,
          onPressed: () => _pick(PickCoach(built, overWorkouts: !different)),
        ),
      ];
    }
    // One at a time: two asks at once are two requests and one of them is
    // being waited for on a card nobody is looking at.
    final busy = _lookedOver.waiting || _different.waiting;
    return <Widget>[
      if (ask.failure case final String failure) ...<Widget>[
        ConversationFailure(message: failure),
        const SizedBox(height: AppSpacing.sm),
      ],
      SlabButton(
        label: ask.failure == null ? 'Ask the coach' : 'Ask again',
        filled: false,
        compact: true,
        onPressed: busy ? null : () => _askFor(ask, different: different),
      ),
      const SizedBox(height: AppSpacing.sm),
      // Not "one request": a plan the checks send back is asked for again.
      Text(
        "Counts towards today's coaching.",
        style: LiftType.text(14, color: AppColors.textLabel, height: 1.4),
      ),
    ];
  }

  /// The coach's version of the routine, a day at a time, with what choosing
  /// it would change in the saved workout of that name.
  List<Widget> _lookedOverDays(StandingPlan plan) {
    final days = <_Day>[];
    var changesSomething = false;
    for (final (i, day) in plan.dayOrder.indexed) {
      if (i >= plan.weekdays.length) continue;
      final slots = plan.slots[day] ?? const <MovementSlot>[];
      final mine = workoutNamed(widget.saved, day);
      final List<String> under;
      if (mine == null) {
        under = <String>[
          'A new day: ${slots.map((s) => s.movement).join(', ')}',
        ];
      } else {
        final changes = changesTo(mine, slots);
        if (!changes.isEmpty) changesSomething = true;
        under = changes.isEmpty
            ? const <String>['No changes']
            : <String>[
                for (final name in changes.added) 'Adds $name',
                for (final name in changes.removed) 'Drops $name',
                for (final c in changes.changed)
                  '${c.name}: ${_inWords(c.from)} to ${_inWords(c.to)}',
                if (changes.reordered) 'Changes the order',
              ];
      }
      days.add(
        _Day(
          weekday: plan.weekdays[i],
          name: day,
          lifts: slots.length,
          under: under,
        ),
      );
    }
    return <Widget>[
      _Days(days),
      if (changesSomething) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        Text(
          'Using this changes those saved workouts to match.',
          style: LiftType.text(15, color: AppColors.textBody, height: 1.4),
        ),
      ],
    ];
  }
}

/// `3 × 8` as `3 sets of 8`. A prescription with no reps, `3 sets`, is words
/// already.
String _inWords(String prescription) => prescription.replaceAllMapped(
  RegExp(r'(\d+) × (\d+)'),
  (m) => '${countOf(int.parse(m[1]!), 'set')} of ${m[2]}',
);

/// One of the plans on offer, under a rule of its own.
class _Option extends StatelessWidget {
  const _Option({
    required this.title,
    required this.body,
    required this.children,
  });

  final String title;
  final String body;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(top: AppSpacing.xl, bottom: 36),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              title,
              style: LiftType.text(
                26,
                weight: LiftType.heavy,
                spacing: -0.5,
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            body,
            style: LiftType.text(15, color: AppColors.textBody, height: 1.4),
          ),
          const SizedBox(height: AppSpacing.lg),
          ...children,
        ],
      ),
    );
  }
}

/// A day of an option: when, what it is called, how many lifts are in it, and
/// anything to say under it.
@immutable
class _Day {
  const _Day({
    required this.weekday,
    required this.name,
    required this.lifts,
    this.under = const <String>[],
  });

  final int weekday;
  final String name;
  final int lifts;
  final List<String> under;
}

/// An option's days as a small sheet, headed as the week on Plan is.
class _Days extends StatelessWidget {
  const _Days(this.days);

  final List<_Day> days;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      ExcludeSemantics(
        child: Row(
          children: <Widget>[
            Expanded(child: CapLabel(countOf(days.length, 'day'))),
            const CapLabel('Lifts'),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      for (final day in days) _DayRow(day),
      const SizedBox(height: 1, child: ColoredBox(color: AppColors.hairline)),
    ],
  );
}

class _DayRow extends StatelessWidget {
  const _DayRow(this.day);

  final _Day day;

  @override
  Widget build(BuildContext context) {
    final large = isLargeText(context);
    final weekday = kWeekdays[day.weekday - 1];
    final when = Text(
      weekday.substring(0, 3),
      style: LiftType.text(
        14,
        weight: LiftType.medium,
        color: AppColors.textLabel,
        height: 1.4,
      ),
    );
    final lifts = Text(
      '${day.lifts}',
      style: LiftType.text(17, weight: LiftType.heavy, height: 1.2),
    );
    final what = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          day.name,
          style: LiftType.text(17, weight: LiftType.semi, height: 1.2),
        ),
        for (final line in day.under)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              line,
              style: LiftType.text(14, color: AppColors.textBody, height: 1.35),
            ),
          ),
      ],
    );
    return Semantics(
      container: true,
      label: <String>[
        weekday,
        day.name,
        countOf(day.lifts, 'lift'),
        ...day.under,
      ].join(', '),
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.hairline)),
        ),
        // At a large text size the day goes above the name, as it does on
        // Plan.
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(child: when),
                      lifts,
                    ],
                  ),
                  what,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SizedBox(
                    width: MediaQuery.textScalerOf(context).scale(46),
                    child: when,
                  ),
                  Expanded(child: what),
                  const SizedBox(width: AppSpacing.md),
                  lifts,
                ],
              ),
      ),
    );
  }
}
