import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/core/database/app_database.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/home/domain/lift_tab.dart';
import 'package:mgk_lift/src/features/home/presentation/lift_shell.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan_store.dart';
import 'package:mgk_lift/src/features/planning/domain/week_of_workouts.dart';
import 'package:mgk_lift/src/features/planning/presentation/week_editor_screen.dart';
import 'package:mgk_lift/src/features/stats/data/drift_session_history.dart';
import 'package:mgk_lift/src/features/tracking/data/drift_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';
import 'package:mgk_lift/src/features/tracking/presentation/active_session_screen.dart';
import 'package:mgk_lift/src/features/tracking/presentation/workout_editor_screen.dart';

/// A plan's day is a saved workout: set from the workouts, started as the
/// workout, and changed by changing the workout.

SavedWorkout _workout(String id, String name, List<TemplateMovement> m) =>
    SavedWorkout(id: id, name: name, movements: m, savedAt: DateTime(2026, 12));

final _push = _workout('w-push', 'Push', const <TemplateMovement>[
  TemplateMovement('Bench Press', sets: 4, repTarget: 6),
  TemplateMovement('Dips'),
]);
final _pull = _workout('w-pull', 'Pull', const <TemplateMovement>[
  TemplateMovement('Barbell Row', sets: 3, repTarget: 8),
]);

/// What a coach built before a day could be a workout.
const _coachPlan = StandingPlan(
  id: 'plan-1',
  name: 'Upper / Lower',
  dayOrder: <String>['Upper', 'Lower'],
  weekdays: <int>[DateTime.monday, DateTime.thursday],
  rationale: 'Two days, everything twice.',
  slots: <String, List<MovementSlot>>{
    'Upper': <MovementSlot>[
      MovementSlot(
        id: 'plan-1-0',
        role: 'horizontal push',
        movement: 'Bench Press',
        isMain: true,
        sets: 4,
        reps: 6,
      ),
    ],
    'Lower': <MovementSlot>[
      MovementSlot(
        id: 'plan-1-1',
        role: 'squat',
        movement: 'Barbell Back Squat',
        isMain: true,
        sets: 4,
        reps: 6,
      ),
    ],
  },
);

void main() {
  late AppDatabase db;
  late DriftSessionRecorder recorder;
  late InMemoryWorkoutLibrary library;

  // A Monday.
  final monday = DateTime(2026, 12, 21, 18);

  setUp(() {
    db = AppDatabase.memory();
    var n = 0;
    recorder = DriftSessionRecorder(db, idFactory: () => 'r-${++n}');
    library = InMemoryWorkoutLibrary(<SavedWorkout>[_push, _pull]);
  });
  tearDown(() async => db.close());

  Future<void> pumpShell(
    WidgetTester tester,
    InMemoryStandingPlanStore plans, {
    LiftTab tab = LiftTab.plan,
  }) async {
    tester.view.physicalSize = const Size(430 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: LiftShell(
          recorder: recorder,
          history: DriftSessionHistory(db),
          library: library,
          plans: plans,
          isEntitled: true,
          today: monday,
          initialTab: tab,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The tag for [choice] on [weekday]'s row of the week editor.
  Finder chip(String weekday, String choice) => find.descendant(
    of: find.byKey(ValueKey<String>('week-$weekday')),
    matching: find.widgetWithText(ChoiceTag, choice),
  );

  StandingPlan weekOfPushPull() => weekOfWorkouts(
    id: 'plan-w',
    byWeekday: <int, SavedWorkout>{
      DateTime.monday: _push,
      DateTime.wednesday: _pull,
    },
  );

  testWidgets('with no plan, the week is made from the saved workouts', (
    tester,
  ) async {
    final plans = InMemoryStandingPlanStore();
    await pumpShell(tester, plans);

    await tester.tap(find.text('Use my own workouts'));
    await tester.pumpAndSettle();
    expect(find.byType(WeekEditorScreen), findsOneWidget);
    // Nothing to save until a day is picked.
    expect(find.text('PICK AT LEAST ONE DAY'), findsOneWidget);

    await tester.tap(chip('Monday', 'Push'));
    await tester.tap(chip('Wednesday', 'Pull'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SAVE 2 DAYS A WEEK'));
    await tester.pumpAndSettle();

    final plan = (await plans.active())!;
    expect(plan.weekdays, <int>[DateTime.monday, DateTime.wednesday]);
    expect(plan.workoutIds, <String?>['w-push', 'w-pull']);
    // No intake: nothing was asked, and nothing was sent to a coach.
    expect(plans.intake, isNull);

    // And it is the plan on the screen, today's day open.
    expect(find.byType(WeekEditorScreen), findsNothing);
    expect(find.text('Push / Pull'), findsOneWidget);
    expect(find.text('Bench Press'), findsOneWidget);
    final lines = tester.widget<SetSheet>(find.byType(SetSheet)).lines;
    expect(lines.first.squares.map((s) => s.text), <String>[
      for (var i = 0; i < 4; i++) '6',
    ]);
    // Dips has no rep target on the workout, and is not given one here.
    expect(lines.last.squares.map((s) => s.text), <String>['', '', '']);
  });

  testWidgets('a day starts as its workout', (tester) async {
    await pumpShell(
      tester,
      InMemoryStandingPlanStore(weekOfPushPull()),
      tab: LiftTab.today,
    );

    await tester.tap(find.text('START SESSION'));
    await tester.pumpAndSettle();
    expect(find.byType(ActiveSessionScreen), findsOneWidget);

    final open = (await recorder.current())!;
    // The session knows the workout it came from, which is what lets Finish
    // offer to save what changed back to it.
    expect(open.templateId, 'w-push');
    expect(open.name, 'Push');
    expect(open.exercises.map((e) => e.name), <String>['Bench Press', 'Dips']);
    expect(open.exercises.first.sets, hasLength(4));
  });

  testWidgets('the day is done by a session from its workout, renamed or not', (
    tester,
  ) async {
    await recorder.start(name: 'Push', at: DateTime(2026, 12, 21, 7));
    final filled = await recorder.fillFromLibrary(
      workoutId: 'w-push',
      name: 'Chest and a bit',
      movements: const <SeededMovement>[],
      snapshot: TemplateMovement.encode(_push.movements),
    );
    expect(filled.templateId, 'w-push');
    final added = await recorder.addExercise('Bench Press');
    final set = await recorder.addSet(
      added.exercises.single.id,
      reps: 6,
      weightKg: 80,
    );
    await recorder.updateSet(
      set.exercises.single.sets.last.id,
      isCompleted: true,
    );
    await recorder.finish(at: DateTime(2026, 12, 21, 8));

    await pumpShell(
      tester,
      InMemoryStandingPlanStore(weekOfPushPull()),
      tab: LiftTab.today,
    );

    expect(find.text('START SESSION'), findsNothing);
    expect(find.text('START ANOTHER SESSION'), findsOneWidget);
  });

  testWidgets("You outlines the week's days still to do", (tester) async {
    await pumpShell(
      tester,
      InMemoryStandingPlanStore(weekOfPushPull()),
      tab: LiftTab.you,
    );
    Finder day(String label) => find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == label,
    );
    expect(day('Monday 21 December, today, planned'), findsOneWidget);
    expect(day('Tuesday 22 December, still to come'), findsOneWidget);
    expect(day('Wednesday 23 December, planned'), findsOneWidget);
  });

  testWidgets('changing the workout changes the day', (tester) async {
    final plans = InMemoryStandingPlanStore(weekOfPushPull());
    await pumpShell(tester, plans);
    expect(find.text('Bench Press'), findsOneWidget);

    await library.update(
      _workout('w-push', 'Push', const <TemplateMovement>[
        TemplateMovement('Incline Dumbbell Press', sets: 3, repTarget: 10),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Incline Dumbbell Press'), findsOneWidget);
    expect(find.text('Bench Press'), findsNothing);
    // Nothing was written to the plan for it.
    expect(plans.calls.where((c) => c.startsWith('replace')), isEmpty);
  });

  testWidgets('Edit opens the workout behind the day', (tester) async {
    await pumpShell(tester, InMemoryStandingPlanStore(weekOfPushPull()));

    await tester.tap(find.text('Edit Push'));
    await tester.pumpAndSettle();

    final editor = tester.widget<WorkoutEditorScreen>(
      find.byType(WorkoutEditorScreen),
    );
    expect(editor.workout.id, 'w-push');
  });

  testWidgets("editing a coach's day makes it a workout of the lifter's", (
    tester,
  ) async {
    final plans = InMemoryStandingPlanStore(_coachPlan);
    await pumpShell(tester, plans);

    await tester.tap(find.text('Edit Upper'));
    await tester.pumpAndSettle();

    // Saved under the day's name, with the day's movements.
    final upper = (await library.all()).firstWhere((w) => w.name == 'Upper');
    expect(upper.movements.single.name, 'Bench Press');
    expect(upper.movements.single.sets, 4);
    expect(upper.movements.single.repTarget, 6);

    // The plan points at it, and is still the coach's plan otherwise.
    final plan = (await plans.active())!;
    expect(plan.workoutIds, <String?>[upper.id, null]);
    expect(plan.dayOrder, <String>['Upper', 'Lower']);
    expect(plan.name, 'Upper / Lower');
    expect(plan.rationale, 'Two days, everything twice.');
    expect(plan.slots['Upper']!.single.isMain, isTrue);

    // And its editor is open.
    final editor = tester.widget<WorkoutEditorScreen>(
      find.byType(WorkoutEditorScreen),
    );
    expect(editor.workout.id, upper.id);
  });

  testWidgets("a coach's day can be moved without being lost", (tester) async {
    final plans = InMemoryStandingPlanStore(_coachPlan);
    await pumpShell(tester, plans);

    await tester.tap(find.text('EDIT THE WEEK'));
    await tester.pumpAndSettle();
    // Lower is on Thursday, and on offer everywhere beside the workouts.
    await tester.tap(chip('Thursday', 'Rest'));
    await tester.tap(chip('Friday', 'Lower'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SAVE 2 DAYS A WEEK'));
    await tester.pumpAndSettle();

    final plan = (await plans.active())!;
    expect(plan.weekdays, <int>[DateTime.monday, DateTime.friday]);
    expect(plan.dayOrder, <String>['Upper', 'Lower']);
    expect(plan.slots['Lower']!.single.movement, 'Barbell Back Squat');
    expect(plan.rationale, 'Two days, everything twice.');
    // Nothing was added to the workouts for it.
    expect(await library.all(), hasLength(2));
  });

  testWidgets('a week that was not changed cannot be saved', (tester) async {
    await pumpShell(tester, InMemoryStandingPlanStore(weekOfPushPull()));

    await tester.tap(find.text('EDIT THE WEEK'));
    await tester.pumpAndSettle();

    final save = tester.widget<SlabButton>(
      find.widgetWithText(SlabButton, 'SAVE 2 DAYS A WEEK'),
    );
    expect(save.label, 'Save 2 days a week');
    expect(save.onPressed, isNull);
  });
}
