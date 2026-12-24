import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/core/database/app_database.dart';
import 'package:mgk_lift/src/features/home/domain/lift_tab.dart';
import 'package:mgk_lift/src/features/home/presentation/lift_shell.dart';
import 'package:mgk_lift/src/features/planning/domain/coach_planner.dart';
import 'package:mgk_lift/src/features/planning/domain/intake_flow.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_builder.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_intake.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_proposal.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan_store.dart';
import 'package:mgk_lift/src/features/planning/domain/week_of_workouts.dart';
import 'package:mgk_lift/src/features/planning/presentation/plan_options_screen.dart';
import 'package:mgk_lift/src/features/stats/data/drift_session_history.dart';
import 'package:mgk_lift/src/features/tracking/data/drift_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';

/// Somebody who already trains from their own workouts asks for a plan: their
/// routine is offered first, and the coach is asked only when they ask.

SavedWorkout _workout(String id, String name, List<TemplateMovement> m) =>
    SavedWorkout(id: id, name: name, movements: m, savedAt: DateTime(2026, 11));

final _push = _workout('w-push', 'Push', const <TemplateMovement>[
  TemplateMovement('Barbell Bench Press', sets: 4, repTarget: 6),
  TemplateMovement('Chest Dips'),
]);
final _pull = _workout('w-pull', 'Pull', const <TemplateMovement>[
  TemplateMovement('Barbell Row', sets: 3, repTarget: 8),
]);
final _legs = _workout('w-legs', 'Legs', const <TemplateMovement>[
  TemplateMovement('Barbell Back Squat', sets: 3, repTarget: 5),
]);

ProposedSlot _slot(String movement, int sets, int reps, {bool main = false}) =>
    ProposedSlot(
      role: 'r',
      movement: movement,
      isMain: main,
      sets: sets,
      reps: reps,
    );

/// The routine with one change: a fourth set of rows.
final _lookedOver = PlanProposal(
  reply: 'I gave your rows a fourth set, because your back has room for it.',
  name: 'Push / Pull / Legs',
  days: <ProposedDay>[
    ProposedDay(
      day: 'Push',
      movements: <ProposedSlot>[
        _slot('Barbell Bench Press', 4, 6, main: true),
        _slot('Chest Dips', 3, 10),
      ],
    ),
    ProposedDay(
      day: 'Pull',
      movements: <ProposedSlot>[_slot('Barbell Row', 4, 8, main: true)],
    ),
    ProposedDay(
      day: 'Legs',
      movements: <ProposedSlot>[_slot('Barbell Back Squat', 3, 5, main: true)],
    ),
  ],
);

/// Not the routine.
final _different = PlanProposal(
  reply: 'Three full-body days hit everything three times a week.',
  name: 'Full body',
  days: <ProposedDay>[
    for (final day in const <String>['Day A', 'Day B', 'Day C'])
      ProposedDay(
        day: day,
        movements: <ProposedSlot>[
          _slot('Barbell Back Squat', 3, 5, main: true),
          _slot('Barbell Bench Press', 3, 6),
          _slot('Barbell Row', 3, 8),
        ],
      ),
  ],
);

class _Planner implements CoachPlanner {
  /// Whether each `plan` call asked for something different, in order.
  final List<bool> asked = <bool>[];

  /// Thrown by the next `plan` call, once.
  PlanException? failNext;

  @override
  Future<IntakeTurn> intake({
    required IntakeProgress progress,
    required List<PlannerTurn> history,
  }) async => const IntakeTurn(
    reply: 'Noted.',
    extracted: PlanIntake(
      daysPerWeek: 3,
      availableWeekdays: <int>[1, 3, 5],
      equipment: 'A full gym',
      injuryNotes: 'none',
      goal: 'Build muscle',
    ),
  );

  @override
  Future<PlanProposal> plan({
    required PlanIntake intake,
    required List<int> weekdays,
    required List<String> catalogue,
    List<String> violations = const <String>[],
    bool different = false,
  }) async {
    asked.add(different);
    if (failNext case final e?) {
      failNext = null;
      throw e;
    }
    return different ? _different : _lookedOver;
  }

  @override
  Future<SwapProposal> swap({
    required String message,
    required Session session,
  }) => throw UnimplementedError();
}

void main() {
  late AppDatabase db;
  late DriftSessionRecorder recorder;
  late InMemoryWorkoutLibrary library;
  late InMemoryStandingPlanStore plans;
  late _Planner planner;

  // A Monday.
  final monday = DateTime(2026, 12, 21, 12);

  setUp(() {
    db = AppDatabase.memory();
    var n = 0;
    recorder = DriftSessionRecorder(db, idFactory: () => 'r-${++n}');
    library = InMemoryWorkoutLibrary(<SavedWorkout>[_push, _pull, _legs]);
    plans = InMemoryStandingPlanStore();
    planner = _Planner();
  });
  tearDown(() async => db.close());

  /// One finished session started from [workout].
  Future<void> train(SavedWorkout workout, DateTime at) async {
    await recorder.start(name: workout.name, at: at);
    await recorder.fillFromLibrary(
      workoutId: workout.id,
      name: workout.name,
      movements: const <SeededMovement>[],
      snapshot: TemplateMovement.encode(workout.movements),
    );
    final added = await recorder.addExercise(workout.movements.first.name);
    final set = await recorder.addSet(
      added.exercises.single.id,
      reps: 6,
      weightKg: 60,
    );
    await recorder.updateSet(
      set.exercises.single.sets.last.id,
      isCompleted: true,
    );
    await recorder.finish(at: at.add(const Duration(hours: 1)));
  }

  /// Push, pull, legs on Monday, Wednesday, Friday of last week.
  Future<void> lastWeek() async {
    await train(_push, DateTime(2026, 12, 14, 18));
    await train(_pull, DateTime(2026, 12, 16, 18));
    await train(_legs, DateTime(2026, 12, 18, 18));
  }

  Future<void> pumpShell(WidgetTester tester) async {
    tester.view.physicalSize = const Size(430 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: LiftShell(
          recorder: recorder,
          history: DriftSessionHistory(db),
          library: library,
          plans: plans,
          planner: planner,
          isEntitled: true,
          today: monday,
          initialTab: LiftTab.plan,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Through the questions to whatever comes after them.
  Future<void> answerIntake(WidgetTester tester) async {
    await tester.tap(find.text('BUILD A PLAN'));
    await tester.pumpAndSettle();
    // One tap answers the first question, and the coach's reply to it
    // carries the rest.
    await tester.tap(find.text('4 days'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Build my plan'));
    await tester.pumpAndSettle();
  }

  testWidgets('their routine is offered first, and no coach is asked', (
    tester,
  ) async {
    await lastWeek();
    await pumpShell(tester);
    await answerIntake(tester);

    expect(find.byType(PlanOptionsScreen), findsOneWidget);
    expect(find.text('Your routine'), findsOneWidget);
    expect(find.text('Your routine, looked over'), findsOneWidget);
    expect(find.text('Something different'), findsOneWidget);
    expect(planner.asked, isEmpty, reason: 'nothing is spent to look');
    expect(plans.calls, isEmpty, reason: 'and nothing is saved to look');

    await tester.tap(find.text('Keep my routine'));
    await tester.pumpAndSettle();

    final plan = (await plans.active())!;
    expect(plan.weekdays, <int>[1, 3, 5]);
    expect(plan.workoutIds, <String?>['w-push', 'w-pull', 'w-legs']);
    expect(plan.name, 'Push / Pull / Legs');
    // What they told the coach is kept with it, for the coach.
    expect(plans.intake?.goal, 'Build muscle');
    expect(planner.asked, isEmpty);
    // And it is the plan on the screen.
    expect(find.byType(PlanOptionsScreen), findsNothing);
    expect(find.text('Push / Pull / Legs'), findsOneWidget);
  });

  testWidgets("the coach's look names every change, and using it makes them", (
    tester,
  ) async {
    await lastWeek();
    await pumpShell(tester);
    await answerIntake(tester);

    await tester.tap(find.text('Ask the coach').first);
    await tester.pumpAndSettle();

    expect(planner.asked, <bool>[false]);
    expect(find.textContaining('a fourth set'), findsOneWidget);
    // Worked out by the app from the two, not taken from the reply.
    expect(find.text('Barbell Row: 3 × 8 to 4 × 8'), findsOneWidget);
    // Push and legs are as they were. Dips was given reps only because the
    // coach must write some, and that is not a change.
    expect(find.text('No changes'), findsNWidgets(2));
    expect(
      find.text('Using this changes those saved workouts to match.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Use this'));
    await tester.pumpAndSettle();

    final plan = (await plans.active())!;
    expect(plan.workoutIds, <String?>['w-push', 'w-pull', 'w-legs']);
    expect(plan.rationale, contains('a fourth set'));
    // The workout itself has the change, so the next Pull has four sets.
    expect((await library.byId('w-pull'))!.movements.single.sets, 4);
    // And what was not changed was not touched.
    final push = (await library.byId('w-push'))!;
    expect(push.movements.last.name, 'Chest Dips');
    expect(push.movements.last.repTarget, isNull);
    expect(plans.intake?.goal, 'Build muscle');
  });

  testWidgets('something different is the coach\'s own days', (tester) async {
    await lastWeek();
    await pumpShell(tester);
    await answerIntake(tester);

    await tester.tap(find.text('Ask the coach').last);
    await tester.pumpAndSettle();

    expect(planner.asked, <bool>[true]);
    expect(find.textContaining('three times a week'), findsOneWidget);
    expect(find.text('Day A'), findsOneWidget);

    await tester.tap(find.text('Use this'));
    await tester.pumpAndSettle();

    final plan = (await plans.active())!;
    expect(plan.dayOrder, <String>['Day A', 'Day B', 'Day C']);
    expect(plan.hasWorkouts, isFalse);
    // Their workouts are as they were.
    expect((await library.byId('w-pull'))!.movements.single.sets, 3);
    expect(await library.all(), hasLength(3));
  });

  testWidgets('a coach that cannot answer says so, and can be asked again', (
    tester,
  ) async {
    await lastWeek();
    await pumpShell(tester);
    await answerIntake(tester);

    planner.failNext = const PlanException(PlanFailure.limitReached);
    await tester.tap(find.text('Ask the coach').first);
    await tester.pumpAndSettle();

    // No standard week in its place: they have a plan to fall back on, theirs.
    expect(find.text(PlanFailure.limitReached.message), findsOneWidget);
    expect(find.text('Use this'), findsNothing);
    expect(find.text('Keep my routine'), findsOneWidget);

    await tester.tap(find.text('Ask again'));
    await tester.pumpAndSettle();
    expect(find.text('Use this'), findsOneWidget);
  });

  testWidgets('leaving the options saves nothing and keeps the answers', (
    tester,
  ) async {
    await lastWeek();
    await pumpShell(tester);
    await answerIntake(tester);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(plans.calls, isEmpty);

    // Back in: the questions are not asked again.
    await tester.tap(find.text('BUILD A PLAN'));
    await tester.pumpAndSettle();
    expect(find.text('Build my plan'), findsOneWidget);
  });

  testWidgets('with no routine, the coach builds as it always did', (
    tester,
  ) async {
    // Saved workouts, never trained from.
    await pumpShell(tester);
    await answerIntake(tester);

    expect(find.byType(PlanOptionsScreen), findsNothing);
    expect(planner.asked, <bool>[false]);
    expect((await plans.active())!.name, 'Push / Pull / Legs');
  });

  test('a pick of the coach\'s says which of the two it was', () {
    const built = BuiltPlan(
      plan: StandingPlan(
        id: 'p',
        name: 'n',
        dayOrder: <String>[],
        weekdays: <int>[],
        slots: <String, List<MovementSlot>>{},
      ),
      fromCoach: true,
    );
    expect(const PickCoach(built, overWorkouts: true).overWorkouts, isTrue);
    expect(const PickRoutine(<int, DayChoice>{}).week, isEmpty);
  });
}
