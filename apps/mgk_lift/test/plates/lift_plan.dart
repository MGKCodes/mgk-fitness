/// The real Plan, inside the real shell (piece L5 of docs/lift-3.0.0.md).
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_plan.dart
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/preview/fakes.dart';
import 'package:mgk_lift/src/features/auth/data/fake_auth.dart';
import 'package:mgk_lift/src/features/auth/domain/account.dart';
import 'package:mgk_lift/src/features/coaching/data/supabase_coach.dart';
import 'package:mgk_lift/src/features/coaching/presentation/plan_surface.dart';
import 'package:mgk_lift/src/features/home/domain/lift_tab.dart';
import 'package:mgk_lift/src/features/home/presentation/lift_shell.dart';
import 'package:mgk_lift/src/features/planning/domain/moved_day.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan_store.dart';
import 'package:mgk_lift/src/features/planning/domain/week_of_workouts.dart';
import 'package:mgk_lift/src/features/tracking/data/in_memory_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'plate.dart';

/// Thursday 14 January, the day in the drawing.
final DateTime _now = DateTime(2027, 1, 14, 18, 30);

SavedWorkout _workout(String name, List<(String, int, int)> lifts) =>
    SavedWorkout(
      id: 'w-${name.toLowerCase()}',
      name: name,
      movements: <TemplateMovement>[
        for (final (lift, sets, reps) in lifts)
          TemplateMovement(lift, sets: sets, repTarget: reps),
      ],
      savedAt: DateTime(2026, 11),
    );

final SavedWorkout _push = _workout('Push', <(String, int, int)>[
  ('Barbell Bench Press', 3, 8),
  ('Incline Dumbbell Press', 3, 10),
  ('Dumbbell Shoulder Press', 3, 8),
  ('Cable Fly', 3, 12),
  ('Cable Tricep Pushdown', 3, 12),
]);
final SavedWorkout _legs = _workout('Legs', <(String, int, int)>[
  ('Barbell Back Squat', 4, 5),
  ('Romanian Deadlift', 3, 8),
  ('Leg Press', 3, 10),
  ('Leg Extension', 3, 12),
  ('Standing Calf Raise', 3, 12),
]);
final SavedWorkout _pull = _workout('Pull', <(String, int, int)>[
  ('Barbell Row', 4, 8),
  ('Wide Grip Lat Pull Down', 4, 10),
  ('Cable Row', 4, 10),
  ('Barbell Curl', 3, 10),
]);

/// [workout] done at [at], every lift at its weight in [kg] and every set at
/// its reps, or one short with [short].
Session _did(
  SavedWorkout workout,
  DateTime at,
  List<double> kg, {
  Set<int> full = const <int>{},
}) => Session(
  id: 's-${at.month}-${at.day}',
  name: workout.name,
  templateId: workout.id,
  startedAt: at,
  endedAt: at.add(const Duration(minutes: 58)),
  exercises: <SessionExercise>[
    for (final (i, m) in workout.movements.indexed)
      SessionExercise(
        id: 'e-${at.month}-${at.day}-$i',
        name: m.name,
        orderIndex: i,
        sets: <SessionSet>[
          for (var n = 0; n < m.sets; n++)
            SessionSet(
              id: 'x-${at.month}-${at.day}-$i-$n',
              setNumber: n + 1,
              reps: m.repTarget! - (full.contains(i) || n == 0 ? 0 : 1),
              weightKg: kg[i],
              isCompleted: true,
            ),
        ],
      ),
  ],
);

const List<double> _pushKg = <double>[60, 22, 20, 15, 25];
const List<double> _legsKg = <double>[100, 80, 160, 45, 60];
const List<double> _pullKg = <double>[70, 60, 55, 30];

/// Last week, with every bench set landed, and two sessions of this one.
final List<Session> _log = <Session>[
  _did(_push, DateTime(2027, 1, 7, 18), _pushKg, full: <int>{0}),
  _did(_legs, DateTime(2027, 1, 9, 10), _legsKg),
  _did(_legs, DateTime(2027, 1, 11, 18, 30), _legsKg),
  _did(_pull, DateTime(2027, 1, 12, 7, 15), _pullKg),
];

/// Seven pushes the same, so every lift in it has stopped.
final List<Session> _stuck = <Session>[
  for (var week = 7; week > 0; week--)
    _did(_push, _now.subtract(Duration(days: 7 * week)), <double>[
      60 + 2.5 * (7 - week),
      14 + 2.0 * (7 - week),
      20,
      15,
      25,
    ]),
  _did(_legs, DateTime(2027, 1, 11, 18, 30), _legsKg),
];

LiftShell _shell({
  List<Session>? log,
  bool plan = true,
  String? moved,
  DateTime? today,
}) => LiftShell(
  recorder: InMemorySessionRecorder(),
  history: FakeHistory(log ?? _log),
  library: InMemoryWorkoutLibrary(<SavedWorkout>[_push, _legs, _pull]),
  plans: InMemoryStandingPlanStore(
    plan
        ? weekOfWorkouts(
            id: 'plan',
            byWeekday: <int, SavedWorkout>{
              DateTime.monday: _legs,
              DateTime.tuesday: _pull,
              DateTime.thursday: _push,
              DateTime.saturday: _legs,
            },
          )
        : null,
  ),
  planner: FakePlanner(),
  coach: FakeCoach(),
  auth: FakeAuth(
    account: const Account(id: 'u', email: 'lifter@example.com'),
  ),
  movedDays: moved == null ? null : _Moved(moved),
  isEntitled: true,
  today: today ?? _now,
  initialTab: LiftTab.plan,
);

class _Moved extends InMemoryMovedDay {
  _Moved(this.day);

  final String day;

  @override
  Future<String?> read(DateTime now) async => day;
}

/// A surface the shell cannot be put into here, over the real bar.
class _OverTabs extends StatelessWidget {
  const _OverTabs(this.surface);

  final Widget surface;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Scaffold(
      backgroundColor: AppColors.ground,
      body: Stack(
        children: <Widget>[
          MediaQuery(
            data: media.copyWith(
              padding: media.padding.copyWith(
                bottom: IconTabBar.heightOf(context),
              ),
            ),
            child: surface,
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ColoredBox(
              color: AppColors.ground,
              child: IconTabBar(
                selectedIndex: 1,
                onSelected: (_) {},
                destinations: const <NavPillDestination>[
                  NavPillDestination(
                    icon: Icons.fitness_center_outlined,
                    selectedIcon: Icons.fitness_center_outlined,
                    label: 'Today',
                  ),
                  NavPillDestination(
                    icon: Icons.calendar_month_outlined,
                    selectedIcon: Icons.calendar_month_outlined,
                    label: 'Plan',
                  ),
                  NavPillDestination(
                    icon: Icons.forum_outlined,
                    selectedIcon: Icons.forum_outlined,
                    label: 'Coach',
                  ),
                  NavPillDestination(
                    icon: Icons.person_outline,
                    selectedIcon: Icons.person_outline,
                    label: 'You',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _settled(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  Future<void> draw(
    WidgetTester tester,
    String name,
    Widget child, {
    Size size = kPhone,
    int? choose,
    double scrolled = 0,
    double textScale = 1,
  }) async {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await plate(
      tester,
      name,
      child,
      size: size,
      drive: (tester) async {
        await _settled(tester);
        final page = find.descendant(
          of: find.byType(PlanSurface),
          matching: find.byType(SingleChildScrollView),
        );
        if (choose != null) {
          await tester.tap(find.byKey(ValueKey<String>('plan-day-$choose')));
          await _settled(tester);
        }
        if (scrolled > 0) {
          await tester.drag(page, Offset(0, -scrolled));
          await _settled(tester);
        }
      },
    );
  }

  testWidgets('mid-week, today chosen', (tester) async {
    await draw(tester, 'plan-1-today', _shell());
  });
  testWidgets('the chosen day', (tester) async {
    await draw(tester, 'plan-2-today-below', _shell(), scrolled: 430);
  });
  testWidgets('another day chosen', (tester) async {
    await draw(tester, 'plan-3-saturday', _shell(), choose: DateTime.saturday);
  });
  testWidgets('to the foot', (tester) async {
    await draw(tester, 'plan-4-foot', _shell(), scrolled: 3000);
  });
  testWidgets('a stale lift', (tester) async {
    await draw(tester, 'plan-5-stale', _shell(log: _stuck));
  });
  testWidgets('a stale lift, its day', (tester) async {
    await draw(
      tester,
      'plan-6-stale-below',
      _shell(log: _stuck),
      scrolled: 520,
    );
  });
  testWidgets('a day brought forward', (tester) async {
    await draw(
      tester,
      'plan-7-moved',
      _shell(moved: 'Pull', log: _log.sublist(0, 3)),
    );
  });
  testWidgets('not subscribed', (tester) async {
    await draw(
      tester,
      'plan-8-offer',
      _OverTabs(PlanSurface(onSubscribe: () {}, onRestore: () async {})),
    );
  });
  testWidgets('no plan yet', (tester) async {
    await draw(tester, 'plan-9-none', _shell(plan: false));
  });
  testWidgets('building', (tester) async {
    await draw(
      tester,
      'plan-10-building',
      const _OverTabs(PlanSurface(isEntitled: true, isBuilding: true)),
    );
  });
  testWidgets('the coach switched off', (tester) async {
    await draw(
      tester,
      'plan-11-coach-off',
      _OverTabs(
        PlanSurface(isEntitled: true, coachIsOff: true, onEditWeek: () {}),
      ),
    );
  });
  testWidgets('offline', (tester) async {
    await draw(
      tester,
      'plan-12-offline',
      _OverTabs(
        PlanSurface(
          isEntitled: true,
          plan: weekOfWorkouts(
            id: 'plan',
            byWeekday: <int, SavedWorkout>{
              DateTime.monday: _legs,
              DateTime.tuesday: _pull,
              DateTime.thursday: _push,
              DateTime.saturday: _legs,
            },
          ),
          planOffline: true,
          planCheckedAt: _now.subtract(const Duration(hours: 5)),
          today: _now,
          log: _log,
          onGoToTrack: () {},
          onEditDay: (_) {},
          onEditWeek: () {},
        ),
      ),
    );
  });
  testWidgets('small', (tester) async {
    await draw(tester, 'plan-13-small', _shell(), size: kSmallPhone);
  });
  testWidgets('small, the day', (tester) async {
    await draw(
      tester,
      'plan-14-small-below',
      _shell(),
      size: kSmallPhone,
      choose: DateTime.monday,
      scrolled: 340,
    );
  });
  testWidgets('small, twice the text', (tester) async {
    await draw(
      tester,
      'plan-15-small-large-text',
      _shell(),
      size: kSmallPhone,
      textScale: 2,
      scrolled: 150,
    );
  });
  testWidgets('not subscribed, small', (tester) async {
    await draw(
      tester,
      'plan-16-offer-small',
      _OverTabs(PlanSurface(onSubscribe: () {}, onRestore: () async {})),
      size: kSmallPhone,
    );
  });
}
