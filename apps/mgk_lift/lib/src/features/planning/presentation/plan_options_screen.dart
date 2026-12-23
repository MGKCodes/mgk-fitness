import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../tracking/domain/workout_library.dart';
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

  static const List<String> _short = <String>[
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = widget.routine.keys.toList()..sort();
    return Scaffold(
      backgroundColor: AppColors.bg,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        flexibleSpace: const GlassSurface.bar(child: SizedBox.expand()),
        leading: AppIconButton(
          icon: backIcon(context),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Your plan'),
      ),
      body: PhotoBackdrop(
        image: 'assets/images/backgrounds/hero_home.webp',
        scrim: ScrimStrength.quiet,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.xxl,
            ),
            children: <Widget>[
              Text(
                'You already train from your own workouts, so that is where '
                'this starts. Keep it as it is, or ask your coach.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // ---- 1. theirs, as it is --------------------------------
              _Option(
                title: 'Your routine',
                body:
                    'The workouts you already do, on the days you gave. '
                    'Nothing in them changes.',
                children: <Widget>[
                  for (final d in days)
                    _DayLine(
                      weekday: _short[d - 1],
                      name: widget.routine[d]!.label,
                      detail: _count(widget.routine[d]!.movementCount),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  PrimaryButton(
                    label: 'Keep my routine',
                    onPressed: () =>
                        Navigator.of(context).pop(PickRoutine(widget.routine)),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              // ---- 2. theirs, looked over ------------------------------
              _Option(
                title: 'Your routine, looked over',
                body:
                    'Your coach reads the same workouts and your log, and '
                    'changes only what it can give a reason for.',
                children: _asked(
                  _lookedOver,
                  different: false,
                  waiting:
                      'Your coach is reading your routine. This can '
                      'take a minute.',
                  answered: (built) => <Widget>[
                    ..._lookedOverDays(built.plan),
                    const SizedBox(height: AppSpacing.md),
                    PrimaryButton(
                      label: 'Use this',
                      onPressed: () => Navigator.of(
                        context,
                      ).pop(PickCoach(built, overWorkouts: true)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // ---- 3. not theirs ----------------------------------------
              _Option(
                title: 'Something different',
                body:
                    'Another way of dividing the same days, built from what '
                    'you have been lifting.',
                children: _asked(
                  _different,
                  different: true,
                  waiting:
                      'Your coach is writing it. This can take a '
                      'minute.',
                  answered: (built) => <Widget>[
                    for (final (i, day) in built.plan.dayOrder.indexed)
                      if (i < built.plan.weekdays.length)
                        _DayLine(
                          weekday: _short[built.plan.weekdays[i] - 1],
                          name: day,
                          detail: _count(built.plan.slots[day]?.length ?? 0),
                          under: <String>[
                            (built.plan.slots[day] ?? const <MovementSlot>[])
                                .map((s) => s.movement)
                                .join(', '),
                          ],
                        ),
                    const SizedBox(height: AppSpacing.md),
                    PrimaryButton(
                      label: 'Use this',
                      onPressed: () => Navigator.of(
                        context,
                      ).pop(PickCoach(built, overWorkouts: false)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _count(int movements) =>
      movements == 1 ? '1 movement' : '$movements movements';

  /// What an option that needs the coach shows: the button to ask, the wait,
  /// the failure with a way to ask again, or the answer.
  List<Widget> _asked(
    _Ask ask, {
    required bool different,
    required String waiting,
    required List<Widget> Function(BuiltPlan built) answered,
  }) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: AppColors.textSecondary,
      height: 1.4,
    );
    if (ask.waiting) {
      return <Widget>[
        const LinearProgressIndicator(),
        const SizedBox(height: AppSpacing.sm),
        Text(waiting, style: quiet),
      ];
    }
    if (ask.built case final built?) {
      return <Widget>[
        if (built.plan.rationale case final String why when why.isNotEmpty) ...[
          Text(why, style: theme.textTheme.bodyMedium?.copyWith(height: 1.45)),
          const SizedBox(height: AppSpacing.md),
        ],
        ...answered(built),
      ];
    }
    // One at a time: two asks at once are two requests and one of them is
    // being waited for on a card nobody is looking at.
    final busy = _lookedOver.waiting || _different.waiting;
    return <Widget>[
      if (ask.failure case final String failure) ...<Widget>[
        Text(failure, style: quiet),
        const SizedBox(height: AppSpacing.sm),
      ],
      AppOutlinedButton(
        label: ask.failure == null ? 'Ask the coach' : 'Ask again',
        expand: true,
        onPressed: busy ? null : () => _askFor(ask, different: different),
      ),
      const SizedBox(height: AppSpacing.xs),
      // Not "one request": a plan the checks send back is asked for again.
      Text("Counts towards today's coaching.", style: quiet),
    ];
  }

  /// The coach's version of the routine, a day at a time, with what choosing
  /// it would change in the saved workout of that name.
  List<Widget> _lookedOverDays(StandingPlan plan) {
    final lines = <Widget>[];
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
                  '${c.name}: ${c.from} to ${c.to}',
                if (changes.reordered) 'Changes the order',
              ];
      }
      lines.add(
        _DayLine(
          weekday: _short[plan.weekdays[i] - 1],
          name: day,
          detail: _count(slots.length),
          under: under,
        ),
      );
    }
    return <Widget>[
      ...lines,
      if (changesSomething) ...<Widget>[
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Using this changes those saved workouts to match.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.textTertiary),
        ),
      ],
    ];
  }
}

/// One of the plans on offer.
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
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            body,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          ...children,
        ],
      ),
    );
  }
}

/// A day of an option: when, what it is called, how much is in it, and
/// anything to say under it.
class _DayLine extends StatelessWidget {
  const _DayLine({
    required this.weekday,
    required this.name,
    required this.detail,
    this.under = const <String>[],
  });

  final String weekday;
  final String name;
  final String detail;
  final List<String> under;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 44,
            child: Text(
              weekday,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textTertiary,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(name, style: theme.textTheme.bodyLarge),
                    ),
                    Text(
                      detail,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
                for (final line in under)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      line,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
