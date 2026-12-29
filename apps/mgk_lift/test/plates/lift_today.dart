/// The real Today, inside the real shell (piece L2 of docs/lift-3.0.0.md).
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_today.dart
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/preview/fakes.dart';
import 'package:mgk_lift/src/features/auth/data/fake_auth.dart';
import 'package:mgk_lift/src/features/auth/domain/account.dart';
import 'package:mgk_lift/src/features/coaching/data/supabase_coach.dart';
import 'package:mgk_lift/src/features/home/presentation/lift_shell.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan_store.dart';
import 'package:mgk_lift/src/features/planning/domain/week_of_workouts.dart';
import 'package:mgk_lift/src/features/sync/domain/sync_status.dart';
import 'package:mgk_lift/src/features/sync/presentation/backup_scheduler.dart';
import 'package:mgk_lift/src/features/tracking/data/in_memory_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';
import 'package:mgk_lift/src/features/tracking/presentation/track_surface.dart';

import 'plate.dart';

/// Thursday 14 January, the day in the drawing.
final DateTime _now = DateTime(2027, 1, 14, 18, 30);

const _bench = 'Barbell Bench Press';
const _incline = 'Incline Dumbbell Press';
const _shoulder = 'Dumbbell Shoulder Press';
const _fly = 'Cable Fly';
const _triceps = 'Cable Tricep Pushdown';
const _squat = 'Barbell Back Squat';
const _row = 'Barbell Row';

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
  (_bench, 3, 8),
  (_incline, 3, 10),
  (_shoulder, 3, 8),
  (_fly, 3, 12),
  (_triceps, 3, 12),
]);
final SavedWorkout _legs = _workout('Legs', <(String, int, int)>[
  (_squat, 4, 5),
]);
final SavedWorkout _pull = _workout('Pull', <(String, int, int)>[(_row, 4, 8)]);

Session _did(
  SavedWorkout workout,
  DateTime at,
  List<(String, double, List<int>)> work, {
  int minutes = 58,
}) => Session(
  id: 's-${at.month}-${at.day}',
  name: workout.name,
  templateId: workout.id,
  startedAt: at,
  endedAt: at.add(Duration(minutes: minutes)),
  exercises: <SessionExercise>[
    for (final (i, (lift, kg, reps)) in work.indexed)
      SessionExercise(
        id: 'e-${at.day}-$i',
        name: lift,
        orderIndex: i,
        sets: <SessionSet>[
          for (final (n, r) in reps.indexed)
            SessionSet(
              id: 'x-${at.day}-$i-$n',
              setNumber: n + 1,
              reps: r,
              weightKg: kg,
              isCompleted: true,
            ),
        ],
      ),
  ],
);

List<(String, double, List<int>)> _pushAt(double bench, List<int> reps) =>
    <(String, double, List<int>)>[
      (_bench, bench, reps),
      (_incline, 22, <int>[10, 9, 8]),
      (_shoulder, 20, <int>[8, 7, 6]),
      (_fly, 15, <int>[12, 11, 10]),
      (_triceps, 25, <int>[12, 11, 9]),
    ];

/// Last week's push, every bench set landed, then two sessions this week.
final List<Session> _log = <Session>[
  _did(_push, DateTime(2026, 12, 31, 18), _pushAt(57.5, <int>[8, 8, 8])),
  _did(_push, DateTime(2027, 1, 7, 18), _pushAt(60, <int>[8, 8, 8])),
  _did(_legs, DateTime(2027, 1, 11, 18, 30), <(String, double, List<int>)>[
    (_squat, 100, <int>[5, 5, 5, 4]),
  ], minutes: 64),
  _did(_pull, DateTime(2027, 1, 12, 7, 15), <(String, double, List<int>)>[
    (_row, 70, <int>[8, 8, 7, 7]),
  ], minutes: 52),
];

/// A bench press that has not moved in three sessions: the longest note.
final List<Session> _stuck = <Session>[
  for (final (day, reps) in <(DateTime, List<int>)>[
    (DateTime(2026, 12, 17, 18), <int>[8, 7, 6]),
    (DateTime(2026, 12, 24, 18), <int>[8, 7, 6]),
    (DateTime(2026, 12, 31, 18), <int>[8, 6, 6]),
    (DateTime(2027, 1, 7, 18), <int>[8, 7, 6]),
  ])
    _did(_push, day, _pushAt(60, reps)),
];

/// Push under way: bench done, one set of the incline.
Session _open() {
  Session s = _did(
    _push,
    _now.subtract(const Duration(minutes: 21)),
    _pushAt(62.5, <int>[8, 8, 8]),
  );
  return Session(
    id: 'open',
    name: s.name,
    templateId: s.templateId,
    startedAt: s.startedAt,
    exercises: <SessionExercise>[
      for (final (i, e) in s.exercises.indexed)
        e.withSets(<SessionSet>[
          for (final (n, set) in e.sets.indexed)
            set.copyWith(isCompleted: i == 0 || (i == 1 && n == 0)),
        ]),
    ],
  );
}

LiftShell _shell({
  List<Session>? log,
  Session? open,
  bool plan = true,
  DateTime? today,
}) => LiftShell(
  recorder: InMemorySessionRecorder(open),
  history: FakeHistory(log ?? _log),
  library: InMemoryWorkoutLibrary(
    plan ? <SavedWorkout>[_push, _legs, _pull] : const <SavedWorkout>[],
  ),
  plans: plan
      ? InMemoryStandingPlanStore(
          weekOfWorkouts(
            id: 'plan',
            byWeekday: <int, SavedWorkout>{
              DateTime.monday: _legs,
              DateTime.tuesday: _pull,
              DateTime.thursday: _push,
              DateTime.saturday: _legs,
            },
          ),
        )
      : null,
  coach: FakeCoach(),
  auth: plan
      ? FakeAuth(
          account: const Account(id: 'u', email: 'lifter@example.com'),
        )
      : null,
  isEntitled: plan,
  today: today ?? _now,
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
    Widget shell, {
    Size size = kPhone,
    double scrolled = 0,
  }) => plate(
    tester,
    name,
    shell,
    size: size,
    drive: (tester) async {
      await _settled(tester);
      if (scrolled == 0) return;
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        Offset(0, -scrolled),
      );
      await _settled(tester);
    },
  );

  testWidgets('planned', (tester) async {
    await draw(tester, 't-1-planned', _shell());
  });
  testWidgets('planned, scrolled to the week', (tester) async {
    await draw(tester, 't-2-planned-below', _shell(), scrolled: 700);
  });
  testWidgets('planned, a note with a question', (tester) async {
    await draw(tester, 't-3-planned-question', _shell(log: _stuck));
  });
  testWidgets('open', (tester) async {
    await draw(tester, 't-4-open', _shell(open: _open()));
  });
  testWidgets('done', (tester) async {
    final done = _did(
      _push,
      DateTime(2027, 1, 14, 17),
      _pushAt(62.5, <int>[8, 8, 7]),
    );
    await draw(tester, 't-5-done', _shell(log: <Session>[..._log, done]));
  });
  testWidgets('rest', (tester) async {
    await draw(tester, 't-6-rest', _shell(today: DateTime(2027, 1, 13, 18)));
  });
  testWidgets('first ever', (tester) async {
    await draw(
      tester,
      't-7-first',
      _shell(plan: false, log: const <Session>[]),
    );
  });
  testWidgets('no plan, a log', (tester) async {
    await draw(tester, 't-8-free', _shell(plan: false));
  });
  testWidgets('backup needs the lifter', (tester) async {
    // The surface alone: the shell has no backup to fail here.
    await draw(
      tester,
      't-10-backup',
      TrackSurface(
        today: _now,
        log: _log,
        backup: const BackupStatus(
          state: BackupState.failed,
          pending: SyncPending(workouts: 2, lastSyncedAt: null),
        ),
        onBackupAction: (_) {},
        onOpenLibrary: () {},
      ),
    );
  });
  testWidgets('planned, small', (tester) async {
    await draw(tester, 't-9-planned-small', _shell(), size: kSmallPhone);
  });
}
