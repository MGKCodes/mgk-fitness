/// The real screens behind Plan (piece L8 of docs/lift-3.0.0.md): the plans
/// on offer, the questions before one is built, the week's editor, and
/// swapping a lift. Every name and figure is made up.
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_plan_behind.dart
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/planning/domain/coach_planner.dart';
import 'package:mgk_lift/src/features/planning/domain/intake_flow.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_builder.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_intake.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_proposal.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan.dart';
import 'package:mgk_lift/src/features/planning/domain/week_of_workouts.dart';
import 'package:mgk_lift/src/features/planning/presentation/plan_intake_screen.dart';
import 'package:mgk_lift/src/features/planning/presentation/plan_options_screen.dart';
import 'package:mgk_lift/src/features/planning/presentation/swap_sheet.dart';
import 'package:mgk_lift/src/features/planning/presentation/week_editor_screen.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'plate.dart';

SavedWorkout _workout(String name, List<(String, int, int?)> lifts) =>
    SavedWorkout(
      id: name,
      name: name,
      movements: <TemplateMovement>[
        for (final (lift, sets, reps) in lifts)
          TemplateMovement(lift, sets: sets, repTarget: reps),
      ],
      savedAt: DateTime(2026, 11),
    );

final SavedWorkout _push = _workout('Push', <(String, int, int?)>[
  ('Barbell Bench Press', 3, 8),
  ('Incline Dumbbell Press', 3, 10),
  ('Dumbbell Shoulder Press', 3, 8),
  ('Cable Fly', 3, null),
]);
final SavedWorkout _pull = _workout('Pull', <(String, int, int?)>[
  ('Barbell Row', 3, 8),
  ('Pull-up', 3, 8),
  ('Hammer Curl', 3, 12),
]);
final SavedWorkout _legs = _workout('Legs', <(String, int, int?)>[
  ('Barbell Back Squat', 3, 5),
  ('Leg Press', 3, 10),
  ('Lying Leg Curl', 3, 12),
]);
final List<SavedWorkout> _saved = <SavedWorkout>[_push, _pull, _legs];

final Map<int, DayChoice> _week = <int, DayChoice>{
  1: DayChoice.workout(_push),
  3: DayChoice.workout(_pull),
  5: DayChoice.workout(_legs),
};

BuiltPlan _built(String why, Map<String, List<(String, int, int)>> days) =>
    BuiltPlan(
      plan: StandingPlan(
        id: 'p',
        name: days.keys.join(' / '),
        dayOrder: days.keys.toList(),
        weekdays: const <int>[1, 3, 5],
        rationale: why,
        slots: <String, List<MovementSlot>>{
          for (final MapEntry(key: day, value: lifts) in days.entries)
            day: <MovementSlot>[
              for (final (lift, sets, reps) in lifts)
                MovementSlot(
                  id: '$day-$lift',
                  role: 'r',
                  movement: lift,
                  isMain: false,
                  sets: sets,
                  reps: reps,
                ),
            ],
        },
      ),
      fromCoach: true,
    );

final BuiltPlan _lookedOver = _built(
  'Your back gets nine sets a week and your chest twelve, so rows go up by '
  'one. Legs had nothing for the calves.',
  <String, List<(String, int, int)>>{
    'Push': <(String, int, int)>[
      ('Barbell Bench Press', 3, 8),
      ('Incline Dumbbell Press', 3, 10),
      ('Dumbbell Shoulder Press', 3, 8),
      ('Cable Fly', 3, 12),
    ],
    'Pull': <(String, int, int)>[
      ('Barbell Row', 4, 8),
      ('Pull-up', 3, 8),
      ('Hammer Curl', 3, 12),
    ],
    'Legs': <(String, int, int)>[
      ('Barbell Back Squat', 3, 5),
      ('Leg Press', 3, 10),
      ('Lying Leg Curl', 3, 12),
      ('Standing Calf Raise', 3, 12),
    ],
  },
);

final BuiltPlan _different = _built(
  'Three full days hit everything three times a week.',
  <String, List<(String, int, int)>>{
    for (final day in const <String>['Day A', 'Day B', 'Day C'])
      day: <(String, int, int)>[
        ('Barbell Back Squat', 3, 5),
        ('Barbell Bench Press', 3, 6),
        ('Barbell Row', 3, 8),
      ],
  },
);

const SwapProposal _swap = SwapProposal(
  reply:
      'Two that keep the press in your session and are kinder to the shoulder.',
  replaces: 'Barbell Bench Press',
  options: <SwapOption>[
    SwapOption(
      name: 'Dumbbell Bench Press',
      sets: 3,
      reps: 8,
      why: 'Your hands can turn in, so the shoulder has room.',
    ),
    SwapOption(
      name: 'Incline Dumbbell Press',
      sets: 3,
      reps: 10,
      why: 'You did this last week with no trouble.',
      intensityPct: 70,
    ),
    SwapOption(
      name: 'Chest Dips',
      sets: 3,
      reps: 10,
      why: 'Only if there is a free station.',
    ),
  ],
);

/// Dumbbells last week, so one of the offers has a weight to open at.
final List<Session> _log = <Session>[
  Session(
    id: 'last',
    name: 'Push',
    startedAt: DateTime(2027, 1, 11, 18),
    endedAt: DateTime(2027, 1, 11, 19),
    exercises: const <SessionExercise>[
      SessionExercise(
        id: 'last-0',
        name: 'Incline Dumbbell Press',
        orderIndex: 0,
        sets: <SessionSet>[
          SessionSet(
            id: 'last-0-1',
            setNumber: 1,
            reps: 10,
            weightKg: 24,
            isCompleted: true,
          ),
        ],
      ),
    ],
  ),
];

class _Planner implements CoachPlanner {
  _Planner(this._answer);

  final Future<SwapProposal> Function()? _answer;

  @override
  Future<SwapProposal> swap({
    required String message,
    required Session session,
    bool fromPlan = false,
  }) => _answer!();

  /// Never comes back: the wait is what is drawn.
  @override
  Future<IntakeTurn> intake({
    required IntakeProgress progress,
    required List<PlannerTurn> history,
  }) => Completer<IntakeTurn>().future;

  @override
  Future<PlanProposal> plan({
    required PlanIntake intake,
    required List<int> weekdays,
    required List<String> catalogue,
    List<String> violations = const <String>[],
    bool different = false,
  }) => throw UnimplementedError();
}

class _FailingPlanner extends _Planner {
  _FailingPlanner() : super(null);

  @override
  Future<IntakeTurn> intake({
    required IntakeProgress progress,
    required List<PlannerTurn> history,
  }) => Future<IntakeTurn>.error(const PlanException(PlanFailure.unavailable));
}

/// The smallest phone with the largest text.
const ({Size size, double text}) _tight = (size: kSmallPhone, text: 2);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _draw(
  WidgetTester tester,
  String name,
  Widget child, {
  Size size = kPhone,
  double text = 1,
  Future<void> Function()? then,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await plate(
    tester,
    'planb-$name',
    child,
    size: size,
    drive: (tester) async {
      await _settle(tester);
      if (then != null) {
        await then();
        await _settle(tester);
      }
    },
  );
}

/// A keyboard's height, as a plain block, so a plate says what is left.
Widget _overKeyboard(Widget child, double height) => Builder(
  builder: (context) {
    final media = MediaQuery.of(context);
    return Stack(
      children: <Widget>[
        MediaQuery(
          data: media.copyWith(
            viewInsets: EdgeInsets.only(bottom: height),
            padding: media.padding.copyWith(bottom: 0),
          ),
          child: child,
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: const ColoredBox(color: AppColors.elevated),
          ),
        ),
      ],
    );
  },
);

void main() {
  group('the plans on offer', () {
    Widget options({
      AskCoach? ask,
      BuiltPlan? lookedOver,
      BuiltPlan? different,
    }) => PlanOptionsScreen(
      routine: _week,
      saved: _saved,
      ask: ask ?? ({required bool different}) => Completer<BuiltPlan>().future,
      lookedOver: lookedOver,
      different: different,
    );

    testWidgets(
      'first',
      (tester) => _draw(tester, '1-options-first', options()),
    );
    testWidgets(
      'answered',
      (tester) => _draw(
        tester,
        '1-options-full',
        options(lookedOver: _lookedOver, different: _different),
        size: const Size(393, 1900),
      ),
    );
    testWidgets('waiting', (tester) async {
      await _draw(
        tester,
        '1-options-waiting',
        options(),
        size: const Size(393, 1150),
        then: () => tester.tap(find.text('ASK THE COACH').first),
      );
    });
    testWidgets('failed', (tester) async {
      await _draw(
        tester,
        '1-options-failed',
        options(
          ask: ({required bool different}) => Future<BuiltPlan>.error(
            const PlanException(PlanFailure.unavailable),
          ),
        ),
        size: const Size(393, 1150),
        then: () => tester.tap(find.text('ASK THE COACH').first),
      );
    });
    testWidgets(
      'small, large text',
      (tester) => _draw(
        tester,
        '1-options-small-large-text',
        options(lookedOver: _lookedOver),
        size: _tight.size,
        text: _tight.text,
      ),
    );
    testWidgets(
      'small, large text, further down',
      (tester) => _draw(
        tester,
        '1-options-small-large-text-below',
        options(lookedOver: _lookedOver),
        size: _tight.size,
        text: _tight.text,
        then: () async {
          await Scrollable.ensureVisible(
            tester.element(find.textContaining('Barbell Row: ')),
            alignment: 0.5,
          );
        },
      ),
    );
  });

  group('the questions', () {
    const first = <PlannerTurn>[
      PlannerTurn(text: '3 days, home gym', fromCoach: false),
      PlannerTurn(
        text:
            'Three it is, with what you have at home. Anything I should train '
            'around?',
        fromCoach: true,
      ),
    ];
    const knownSoFar = IntakeProgress(
      plan: PlanIntake(daysPerWeek: 3, equipment: 'Home, with weights'),
    );
    const all = IntakeProgress(
      plan: PlanIntake(
        daysPerWeek: 3,
        equipment: 'Home, with weights',
        injuryNotes: 'none',
        goal: 'Build muscle',
      ),
    );
    Widget intake({
      CoachPlanner? planner,
      List<PlannerTurn> turns = const <PlannerTurn>[],
      IntakeProgress known = const IntakeProgress(),
      String? opener,
    }) => PlanIntakeScreen(
      planner: planner ?? _Planner(null),
      opener: opener ?? IntakeField.days.question,
      initialTurns: turns,
      initialKnown: known,
    );

    testWidgets('first', (tester) => _draw(tester, '2-intake-first', intake()));
    testWidgets(
      'under way',
      (tester) => _draw(
        tester,
        '2-intake-full',
        intake(turns: first, known: knownSoFar),
      ),
    );
    testWidgets(
      'waiting',
      (tester) => _draw(
        tester,
        '2-intake-waiting',
        intake(),
        then: () => tester.tap(find.text('3 days')),
      ),
    );
    testWidgets(
      'failed',
      (tester) => _draw(
        tester,
        '2-intake-failed',
        intake(planner: _FailingPlanner()),
        then: () => tester.tap(find.text('3 days')),
      ),
    );
    testWidgets(
      'ready',
      (tester) => _draw(
        tester,
        '2-intake-ready',
        intake(
          turns: const <PlannerTurn>[
            ...first,
            PlannerTurn(text: 'Nothing to work around', fromCoach: false),
            PlannerTurn(text: 'That is all I need.', fromCoach: true),
          ],
          known: all,
        ),
      ),
    );
    testWidgets(
      'small, large text',
      (tester) => _draw(
        tester,
        '2-intake-small-large-text',
        intake(),
        size: _tight.size,
        text: _tight.text,
      ),
    );
    testWidgets(
      'small, ready, over the keyboard',
      (tester) => _draw(
        tester,
        '2-intake-small-keyboard',
        _overKeyboard(intake(opener: 'That is all I need.', known: all), 253),
        size: kSmallPhone,
      ),
    );
    testWidgets(
      'small, large text, ready, over the keyboard',
      (tester) => _draw(
        tester,
        '2-intake-small-large-text-keyboard',
        _overKeyboard(intake(opener: 'That is all I need.', known: all), 253),
        size: _tight.size,
        text: _tight.text,
      ),
    );
  });

  group('the week', () {
    Widget editor() => WeekEditorScreen(saved: _saved, initial: _week);

    testWidgets('full', (tester) => _draw(tester, '3-week-full', editor()));
    testWidgets(
      'to the end',
      (tester) => _draw(
        tester,
        '3-week-changed',
        editor(),
        size: const Size(393, 1250),
        then: () => tester.tap(find.text('Legs').last),
      ),
    );
    testWidgets(
      'nothing saved',
      (tester) => _draw(
        tester,
        '3-week-empty',
        const WeekEditorScreen(saved: <SavedWorkout>[]),
      ),
    );
    testWidgets('a day held', (tester) async {
      late TestGesture hold;
      await _draw(
        tester,
        '3-week-held',
        editor(),
        then: () async {
          hold = await tester.startGesture(
            tester.getCenter(find.byIcon(Icons.drag_handle).first),
          );
          await tester.pump(const Duration(milliseconds: 100));
          for (var i = 0; i < 6; i++) {
            await hold.moveBy(const Offset(0, 25));
            await tester.pump(const Duration(milliseconds: 50));
          }
        },
      );
      await hold.up();
      await _settle(tester);
    });
    testWidgets(
      'small, large text',
      (tester) => _draw(
        tester,
        '3-week-small-large-text',
        editor(),
        size: _tight.size,
        text: _tight.text,
        then: () => tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, -330),
        ),
      ),
    );
  });

  group('swapping a lift', () {
    Future<void> swap(
      WidgetTester tester,
      String name,
      Future<SwapProposal> Function() answer, {
      Size size = kPhone,
      double text = 1,
      double keyboard = 0,
    }) => _draw(
      tester,
      '4-swap-$name',
      Scaffold(
        backgroundColor: AppColors.ground,
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => SwapSheet.show(
                context,
                planner: _Planner(answer),
                session: Session(
                  id: 's',
                  name: 'Push',
                  startedAt: DateTime(2027, 1, 14, 18),
                ),
                movement: 'Barbell Bench Press',
                log: _log,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
      size: size,
      text: text,
      then: () async {
        await tester.tap(find.text('open'));
        await _settle(tester);
        if (keyboard > 0) {
          tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
        }
      },
    );

    testWidgets('offered', (t) => swap(t, 'full', () async => _swap));
    testWidgets(
      'waiting',
      (t) => swap(t, 'waiting', () => Completer<SwapProposal>().future),
    );
    testWidgets(
      'failed',
      (t) => swap(
        t,
        'failed',
        () => Future<SwapProposal>.error(
          const PlanException(PlanFailure.unavailable),
        ),
      ),
    );
    testWidgets(
      'nothing to offer',
      (t) => swap(
        t,
        'no-offer',
        () async => const SwapProposal(
          reply:
              'Skip it today. You have pressed twice this week, and a sore '
              'shoulder wants the rest more than it wants a third.',
        ),
      ),
    );
    testWidgets(
      'over the keyboard',
      (t) => swap(t, 'keyboard', () async => _swap, keyboard: 336),
    );
    testWidgets(
      'small, large text',
      (t) => swap(
        t,
        'small-large-text',
        () async => _swap,
        size: _tight.size,
        text: _tight.text,
      ),
    );
    testWidgets(
      'small, large text, over the keyboard',
      (t) => swap(
        t,
        'small-large-text-keyboard',
        () async => _swap,
        size: _tight.size,
        text: _tight.text,
        keyboard: 253,
      ),
    );
  });
}
