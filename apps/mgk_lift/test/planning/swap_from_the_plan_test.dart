import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/preview/fakes.dart' show FakeHistory;
import 'package:mgk_lift/src/features/auth/data/fake_auth.dart';
import 'package:mgk_lift/src/features/auth/domain/account.dart';
import 'package:mgk_lift/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_lift/src/features/coaching/presentation/ai_consent_sheet.dart';
import 'package:mgk_lift/src/features/home/domain/lift_tab.dart';
import 'package:mgk_lift/src/features/home/presentation/lift_shell.dart';
import 'package:mgk_lift/src/features/legal/domain/disclaimer_store.dart';
import 'package:mgk_lift/src/features/legal/presentation/medical_disclaimer_screen.dart';
import 'package:mgk_lift/src/features/planning/domain/coach_planner.dart';
import 'package:mgk_lift/src/features/planning/domain/intake_flow.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_builder.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_intake.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_proposal.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan_store.dart';
import 'package:mgk_lift/src/features/planning/domain/week_of_workouts.dart';
import 'package:mgk_lift/src/features/planning/presentation/swap_sheet.dart';
import 'package:mgk_lift/src/features/settings/domain/coach_preference.dart';
import 'package:mgk_lift/src/features/tracking/data/in_memory_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';

/// Swapping a lift that has gone stale, from Plan: the coach is asked, and
/// what the lifter picks takes the lift's place in the day.

/// Offers one lift, and keeps what it was sent.
class _Planner implements CoachPlanner {
  final List<({String message, Session session, bool fromPlan})> sent =
      <({String message, Session session, bool fromPlan})>[];

  @override
  Future<SwapProposal> swap({
    required String message,
    required Session session,
    bool fromPlan = false,
  }) async {
    sent.add((message: message, session: session, fromPlan: fromPlan));
    return const SwapProposal(
      reply: 'Dips keep the press.',
      replaces: 'Cable Fly',
      options: <SwapOption>[
        SwapOption(name: 'Chest Dips', sets: 4, reps: 10, why: ''),
      ],
    );
  }

  @override
  Future<IntakeTurn> intake({
    required IntakeProgress progress,
    required List<PlannerTurn> history,
  }) => throw UnimplementedError();

  @override
  Future<PlanProposal> plan({
    required PlanIntake intake,
    required List<int> weekdays,
    required List<String> catalogue,
    List<String> violations = const <String>[],
    bool different = false,
  }) => throw UnimplementedError();
}

// A Monday.
final DateTime _monday = DateTime(2026, 12, 21, 18);

final SavedWorkout _push = SavedWorkout(
  id: 'w-push',
  name: 'Push',
  movements: const <TemplateMovement>[
    TemplateMovement('Barbell Bench Press', sets: 4, repTarget: 6),
    TemplateMovement('Cable Fly', sets: 3, repTarget: 12),
  ],
  savedAt: DateTime(2026, 10),
);

/// The same day as a coach wrote it, twice a week, with a main lift in it.
const StandingPlan _coachPlan = StandingPlan(
  id: 'plan-1',
  name: 'Press twice',
  dayOrder: <String>['Push', 'Push'],
  weekdays: <int>[DateTime.monday, DateTime.thursday],
  rationale: 'Everything twice.',
  slots: <String, List<MovementSlot>>{
    'Push': <MovementSlot>[
      MovementSlot(
        id: 'plan-1-0',
        role: 'horizontal push',
        movement: 'Barbell Bench Press',
        isMain: true,
        sets: 4,
        reps: 6,
      ),
      MovementSlot(
        id: 'plan-1-1',
        role: 'chest isolation',
        movement: 'Cable Fly',
        sets: 3,
        reps: 12,
      ),
    ],
  },
);

/// Eight weeks of Push, the bench going up and the fly never moving.
final List<Session> _log = <Session>[
  for (var week = 8; week > 0; week--)
    Session(
      id: 's-$week',
      name: 'Push',
      templateId: 'w-push',
      startedAt: _monday.subtract(Duration(days: 7 * week)),
      endedAt: _monday.subtract(Duration(days: 7 * week, hours: -1)),
      exercises: <SessionExercise>[
        for (final (i, name, kg, reps) in <(int, String, double, int)>[
          (0, 'Barbell Bench Press', 100 - 2.5 * week, 6),
          (1, 'Cable Fly', 15, 11),
        ])
          SessionExercise(
            id: 'e-$week-$i',
            name: name,
            orderIndex: i,
            sets: <SessionSet>[
              SessionSet(
                id: 'x-$week-$i',
                setNumber: 1,
                reps: reps,
                weightKg: kg,
                isCompleted: true,
              ),
            ],
          ),
      ],
    ),
];

void main() {
  late _Planner planner;
  late InMemoryWorkoutLibrary library;

  setUp(() {
    planner = _Planner();
    library = InMemoryWorkoutLibrary(<SavedWorkout>[_push]);
  });

  Future<void> pumpShell(
    WidgetTester tester,
    InMemoryStandingPlanStore plans, {
    AiConsentStore? consent,
    DisclaimerStore? disclaimers,
    bool coachOn = true,
  }) async {
    tester.view.physicalSize = const Size(430 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: LiftShell(
          recorder: InMemorySessionRecorder(),
          history: FakeHistory(_log),
          library: library,
          plans: plans,
          planner: planner,
          auth: FakeAuth(
            account: const Account(id: 'u', email: 'a@b.com'),
          ),
          aiConsent: consent,
          disclaimers: disclaimers,
          coachPreference: InMemoryCoachPreference(enabled: coachOn),
          isEntitled: true,
          today: _monday,
          initialTab: LiftTab.plan,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  InMemoryStandingPlanStore ownWeek() => InMemoryStandingPlanStore(
    weekOfWorkouts(
      id: 'plan-w',
      byWeekday: <int, SavedWorkout>{DateTime.monday: _push},
    ),
  );

  final swap = find.text('Swap Cable Fly');

  testWidgets('the coach is asked about the day, and the pick changes the '
      'workout behind it', (tester) async {
    final plans = ownWeek();
    await pumpShell(tester, plans);
    // The bench is moving, so only the fly offers a way out.
    expect(find.textContaining('Swap '), findsOneWidget);

    await tester.tap(swap);
    await tester.pumpAndSettle();
    expect(find.byType(SwapSheet), findsOneWidget);
    expect(planner.sent.single.message, 'I want to swap out Cable Fly.');
    // The coach is told nobody is training, or it answers as if they were.
    expect(planner.sent.single.fromPlan, isTrue);
    final sent = planner.sent.single.session.exercises;
    expect(sent.map((e) => e.name), <String>[
      'Barbell Bench Press',
      'Cable Fly',
    ]);
    // Nothing has been done, and nothing says it has.
    expect(sent.map((e) => e.sets.length), <int>[4, 3]);
    expect(sent.expand((e) => e.sets).any((s) => s.isCompleted), isFalse);
    // And nothing changes until one is picked.
    expect((await library.byId('w-push'))!.movements, _push.movements);

    await tester.tap(find.text('Chest Dips'));
    await tester.pumpAndSettle();
    expect((await library.byId('w-push'))!.movements, const <TemplateMovement>[
      TemplateMovement('Barbell Bench Press', sets: 4, repTarget: 6),
      TemplateMovement('Chest Dips', sets: 4, repTarget: 10),
    ]);
    // The plan is read from the workout, so nothing was written to it.
    expect(plans.calls.where((c) => c.startsWith('replace')), isEmpty);
    expect(find.text('Chest Dips'), findsOneWidget);
    expect(find.text('Cable Fly'), findsNothing);
    expect(swap, findsNothing);
  });

  testWidgets("a day of the coach's own stays the coach's, with one lift "
      'changed', (tester) async {
    final plans = InMemoryStandingPlanStore(_coachPlan);
    await pumpShell(tester, plans);
    await tester.tap(swap);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chest Dips'));
    await tester.pumpAndSettle();

    final plan = (await plans.active())!;
    expect(plan.name, 'Press twice');
    expect(plan.rationale, 'Everything twice.');
    expect(plan.weekdays, _coachPlan.weekdays);
    expect(plan.dayOrder, _coachPlan.dayOrder);
    expect(plan.workoutIds, everyElement(isNull));
    final slots = plan.slots['Push']!;
    expect(slots.map((s) => s.movement), <String>[
      'Barbell Bench Press',
      'Chest Dips',
    ]);
    expect(slots.first.isMain, isTrue);
    expect(slots.last.role, 'chest isolation');
    expect(slots.last.isMain, isFalse);
    expect((slots.last.sets, slots.last.reps), (4, 10));
    // No workout was made of it, and the one of that name is untouched.
    expect((await library.all()).single.movements, _push.movements);
  });

  testWidgets('backing out changes nothing', (tester) async {
    final plans = ownWeek();
    await pumpShell(tester, plans);
    await tester.tap(swap);
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(SwapSheet))).pop();
    await tester.pumpAndSettle();
    expect((await library.byId('w-push'))!.movements, _push.movements);
    expect(plans.calls.where((c) => c.startsWith('replace')), isEmpty);
    expect(swap, findsOneWidget);
  });

  testWidgets('with the coach off there is no Swap, and the lift still says '
      'it has not moved', (tester) async {
    await pumpShell(tester, ownWeek(), coachOn: false);
    expect(find.textContaining('Cable Fly has not moved'), findsOneWidget);
    expect(swap, findsNothing);
  });

  testWidgets('permission is asked first, and "Not now" sends nothing', (
    tester,
  ) async {
    await pumpShell(tester, ownWeek(), consent: InMemoryAiConsentStore());
    await tester.tap(swap);
    await tester.pumpAndSettle();
    expect(find.byType(AiConsentSheet), findsOneWidget);
    expect(planner.sent, isEmpty);

    await tester.tap(find.text(AiConsentSheet.notNowLabel));
    await tester.pumpAndSettle();
    expect(find.byType(SwapSheet), findsNothing);
    expect(planner.sent, isEmpty);

    await tester.tap(swap);
    await tester.pumpAndSettle();
    await tester.tap(find.text(AiConsentSheet.agreeLabel));
    await tester.pumpAndSettle();
    expect(find.byType(SwapSheet), findsOneWidget);
    expect(planner.sent, hasLength(1));
  });

  testWidgets('the medical disclaimer comes before it too', (tester) async {
    await pumpShell(tester, ownWeek(), disclaimers: InMemoryDisclaimerStore());
    await tester.tap(swap);
    await tester.pumpAndSettle();
    expect(find.byType(MedicalDisclaimerScreen), findsOneWidget);
    expect(planner.sent, isEmpty);
  });
}
