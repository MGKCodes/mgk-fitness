/// The real You (piece L7 of docs/lift-3.0.0.md).
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_you.dart
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/preview/fakes.dart';
import 'package:mgk_lift/src/features/auth/data/fake_auth.dart';
import 'package:mgk_lift/src/features/auth/domain/account.dart';
import 'package:mgk_lift/src/features/coaching/data/supabase_coach.dart';
import 'package:mgk_lift/src/features/home/domain/lift_tab.dart';
import 'package:mgk_lift/src/features/home/presentation/lift_shell.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan_store.dart';
import 'package:mgk_lift/src/features/profile/presentation/profile_surface.dart';
import 'package:mgk_lift/src/features/tracking/data/in_memory_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_units/mgk_units.dart';

import 'plate.dart';

/// Thursday 14 January, the day in the drawing.
final DateTime _now = DateTime(2027, 1, 14, 18, 30);

const Map<String, List<(String, double, int)>> _days =
    <String, List<(String, double, int)>>{
      'Push': <(String, double, int)>[
        ('Barbell Bench Press', 60, 8),
        ('Incline Dumbbell Press', 22, 10),
        ('Dumbbell Shoulder Press', 20, 8),
        ('Cable Fly', 15, 12),
      ],
      'Pull': <(String, double, int)>[
        ('Barbell Row', 70, 8),
        ('Wide Grip Lat Pull Down', 60, 10),
        ('Barbell Curl', 30, 10),
      ],
      'Legs': <(String, double, int)>[
        ('Barbell Back Squat', 100, 5),
        ('Romanian Deadlift', 80, 8),
        ('Leg Press', 160, 10),
      ],
    };

Session _did(String name, DateTime at) => Session(
  id: 's-${at.toIso8601String()}',
  name: name,
  startedAt: at,
  endedAt: at.add(Duration(minutes: 48 + at.day % 20)),
  exercises: <SessionExercise>[
    for (final (i, (lift, kg, reps)) in _days[name]!.indexed)
      SessionExercise(
        id: 'e-${at.toIso8601String()}-$i',
        name: lift,
        orderIndex: i,
        sets: <SessionSet>[
          for (var n = 0; n < 3; n++)
            SessionSet(
              id: 'x-${at.toIso8601String()}-$i-$n',
              setNumber: n + 1,
              reps: reps,
              weightKg: kg,
              isCompleted: true,
            ),
        ],
      ),
  ],
);

/// Forty weeks on Monday, Tuesday, Thursday and Saturday, with a Tuesday
/// missed every third week and a fortnight away in the autumn.
final List<Session> _log = <Session>[
  for (var week = 0; week < 40; week++)
    if (week != 12 && week != 13)
      for (final (offset, name) in const <(int, String)>[
        (5, 'Legs'),
        (3, 'Push'),
        (1, 'Pull'),
        (0, 'Legs'),
      ])
        if (!(offset == 1 && week % 3 == 2))
          if (DateTime(
            2027,
            1,
            11 - 7 * week + offset,
            18,
          ).isBefore(DateTime(2027, 1, 14)))
            _did(name, DateTime(2027, 1, 11 - 7 * week + offset, 18)),
];

/// The same, with today's session done and two on Tuesday.
final List<Session> _today = <Session>[
  _did('Push', DateTime(2027, 1, 14, 17)),
  _did('Push', DateTime(2027, 1, 12, 20)),
  ..._log,
];

/// The week the log is of: Monday and Tuesday gone, today, and Saturday.
const StandingPlan _plan = StandingPlan(
  id: 'plan',
  name: 'Legs / Pull / Push',
  dayOrder: <String>['Legs', 'Pull', 'Push', 'Legs'],
  weekdays: <int>[
    DateTime.monday,
    DateTime.tuesday,
    DateTime.thursday,
    DateTime.saturday,
  ],
  slots: <String, List<MovementSlot>>{},
);

LiftShell _shell(List<Session> log, {StandingPlan? plan}) => LiftShell(
  recorder: InMemorySessionRecorder(),
  history: FakeHistory(log),
  plans: InMemoryStandingPlanStore(plan),
  coach: FakeCoach(),
  auth: FakeAuth(
    account: const Account(id: 'u', email: 'lifter@example.com'),
  ),
  isEntitled: true,
  today: _now,
  initialTab: LiftTab.you,
);

Widget _you(List<Session> log, {MassUnit unit = MassUnit.kilograms}) =>
    ProfileSurface(
      log: log,
      now: _now,
      massUnit: unit,
      onOpenSettings: () {},
      onOpenPhotos: () {},
      onOpenSession: (_) {},
      onOpenHistory: () {},
      onOpenMovement: (_) {},
    );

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
    bool year = false,
    double scrolled = 0,
    double textScale = 1,
    String? press,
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
        if (year) {
          await tester.tap(find.text('Show the year'));
          await _settled(tester);
        }
        if (press != null) {
          await tester.tap(
            find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.label == press,
            ),
          );
          await _settled(tester);
        }
        if (scrolled > 0) {
          await tester.drag(
            find
                .descendant(
                  of: find.byType(ProfileSurface),
                  matching: find.byType(SingleChildScrollView),
                )
                .first,
            Offset(0, -scrolled),
          );
          await _settled(tester);
        }
      },
    );
  }

  const tall = Size(393, 1560);

  testWidgets('a full lifter, the whole page', (tester) async {
    await draw(tester, 'you-1-full', _you(_log), size: tall);
  });
  testWidgets('a new lifter, the whole page', (tester) async {
    await draw(tester, 'you-2-new', _you(const <Session>[]), size: tall);
  });
  testWidgets('the year', (tester) async {
    await draw(tester, 'you-3-year', _you(_log), year: true);
  });
  testWidgets('the year, a day pressed', (tester) async {
    await draw(
      tester,
      'you-4-year-day',
      _you(_log),
      year: true,
      press: 'Saturday 9 January, 8,220 kg',
    );
  });
  testWidgets('pounds', (tester) async {
    await draw(
      tester,
      'you-5-pounds',
      _you(_log, unit: MassUnit.pounds),
      size: tall,
    );
  });
  testWidgets('in the shell', (tester) async {
    await draw(tester, 'you-6-shell', _shell(_log));
  });
  testWidgets('in the shell, below', (tester) async {
    await draw(tester, 'you-7-shell-below', _shell(_log), scrolled: 420);
  });
  testWidgets('today lifted', (tester) async {
    await draw(tester, 'you-8-today-lifted', _shell(_today));
  });
  testWidgets('small', (tester) async {
    await draw(tester, 'you-9-small', _shell(_log), size: kSmallPhone);
  });
  testWidgets('large text', (tester) async {
    await draw(
      tester,
      'you-10-large-text',
      _you(_log),
      size: const Size(393, 2700),
      textScale: 2,
    );
  });
  testWidgets('small, large text', (tester) async {
    await draw(
      tester,
      'you-11-small-large-text',
      _shell(_log),
      size: kSmallPhone,
      textScale: 2,
    );
  });
  testWidgets('small, large text, the whole page', (tester) async {
    await draw(
      tester,
      'you-12-small-large-text-page',
      _you(_log),
      size: const Size(320, 2900),
      textScale: 2,
      year: true,
    );
  });
  testWidgets('new, in the shell, small', (tester) async {
    await draw(
      tester,
      'you-13-new-small',
      _shell(const <Session>[]),
      size: kSmallPhone,
    );
  });
  testWidgets('with a plan', (tester) async {
    await draw(tester, 'you-14-planned', _shell(_log, plan: _plan));
  });
  testWidgets('with a plan, today lifted', (tester) async {
    await draw(tester, 'you-15-planned-lifted', _shell(_today, plan: _plan));
  });
  testWidgets('with a plan, new, small', (tester) async {
    await draw(
      tester,
      'you-16-planned-new-small',
      _shell(const <Session>[], plan: _plan),
      size: kSmallPhone,
    );
  });
}
