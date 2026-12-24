/// The real screen a session ends on (piece L4 of docs/lift-3.0.0.md).
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_finished.dart
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/coaching/domain/coach_note.dart';
import 'package:mgk_lift/src/features/sync/domain/sync_status.dart';
import 'package:mgk_lift/src/features/sync/presentation/backup_scheduler.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/presentation/session_summary_screen.dart';

import 'plate.dart';

/// Thursday 14 January, the day in the drawing.
final DateTime _day = DateTime(2027, 1, 14, 18, 30);

const _bench = 'Barbell Bench Press';
const _incline = 'Incline Dumbbell Press';
const _shoulder = 'Dumbbell Shoulder Press';
const _fly = 'Cable Fly';
const _triceps = 'Cable Tricep Pushdown';

typedef _Work = (String, List<(double, int)>);

List<(double, int)> _at(double kg, List<int> reps) => <(double, int)>[
  for (final r in reps) (kg, r),
];

Session _session(
  List<_Work> work, {
  int daysAgo = 0,
  Duration length = const Duration(minutes: 52, seconds: 10),
}) {
  final at = _day.subtract(Duration(days: daysAgo));
  return Session(
    id: 'd$daysAgo',
    name: 'Push',
    startedAt: at,
    endedAt: at.add(length),
    exercises: <SessionExercise>[
      for (final (i, (lift, sets)) in work.indexed)
        SessionExercise(
          id: 'd$daysAgo-$i',
          name: lift,
          orderIndex: i,
          sets: <SessionSet>[
            for (final (n, (kg, reps)) in sets.indexed)
              SessionSet(
                id: 'd$daysAgo-$i-$n',
                setNumber: n + 1,
                reps: reps,
                weightKg: kg,
                isCompleted: true,
              ),
          ],
        ),
    ],
  );
}

/// Bench a rep short at a new weight, and a triceps pushdown with more reps.
final Session _today = _session(<_Work>[
  (_bench, _at(62.5, <int>[8, 8, 7])),
  (_incline, _at(22, <int>[10, 9, 8])),
  (_shoulder, _at(20, <int>[8, 8, 6])),
  (_fly, _at(15, <int>[12, 11, 10])),
  (_triceps, _at(25, <int>[12, 11, 9])),
]);

/// Every lift at its reps, so all of them earn a rise.
final Session _allThere = _session(<_Work>[
  (_bench, _at(62.5, <int>[8, 8, 8])),
  (_incline, _at(22, <int>[10, 10, 10])),
  (_shoulder, _at(20, <int>[8, 8, 8])),
  (_fly, _at(15, <int>[12, 12, 12])),
  (_triceps, _at(25, <int>[12, 12, 12])),
]);

final List<Session> _log = <Session>[
  _session(<_Work>[
    (_bench, _at(60, <int>[8, 8, 8])),
    (_incline, _at(22, <int>[10, 9, 8])),
    (_shoulder, _at(20, <int>[8, 7, 6])),
    (_fly, _at(15, <int>[12, 11, 10])),
    (_triceps, _at(27.5, <int>[8, 7, 6])),
  ], daysAgo: 7),
];

const Map<String, int> _reps = <String, int>{
  _bench: 8,
  _incline: 10,
  _shoulder: 8,
  _fly: 12,
  _triceps: 12,
};

Widget _screen(
  Session session, {
  List<Session>? log,
  bool coached = true,
  BackupStatus? backup,
  bool history = false,
}) {
  final before = log ?? _log;
  return SessionSummaryScreen(
    session: session,
    log: before,
    onOpenCoach: coached ? () {} : null,
    onAskCoach: (_) {},
    onFeel: history ? null : (_) async {},
    onEdit: history ? () {} : null,
    onDelete: history ? () {} : null,
    backup: backup == null
        ? null
        : BackupHooks(
            status: ValueNotifier<BackupStatus>(backup),
            onRetry: () {},
            onSignIn: () {},
          ),
    noteAfter: !coached
        ? null
        : (finished) => CoachNotes.after(
            session: finished,
            log: before,
            movements: <AskedMovement>[
              for (final e in finished.exercises)
                AskedMovement(e.name, sets: 3, reps: _reps[e.name] ?? 8),
            ],
          ),
  );
}

void main() {
  Future<void> draw(
    WidgetTester tester,
    String name,
    Widget screen, {
    Size size = kPhone,
    double text = 1,
    Future<void> Function()? then,
  }) {
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    return plate(
      tester,
      name,
      screen,
      size: size,
      drive: (tester) async {
        await settle();
        await then?.call();
        await settle();
      },
    );
  }

  Future<void> down(WidgetTester tester) =>
      tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));

  testWidgets('one up, a best, and a note', (tester) async {
    await draw(tester, 'finished-1-push', _screen(_today));
  });
  testWidgets('every lift there, all out', (tester) async {
    await draw(
      tester,
      'finished-2-all-out',
      _screen(_allThere),
      then: () async {
        await tester.ensureVisible(find.text('ALL OUT'));
        await tester.pump();
        await tester.tap(find.text('ALL OUT'));
      },
    );
  });
  testWidgets('the same, not answered', (tester) async {
    await draw(tester, 'finished-3-goes-up', _screen(_allThere));
  });
  testWidgets('the first session there is', (tester) async {
    await draw(
      tester,
      'finished-4-first',
      _screen(_today, log: const <Session>[], coached: false),
    );
  });
  testWidgets('twelve lifts', (tester) async {
    final work = <_Work>[
      for (final n in <String>[
        _bench,
        _incline,
        _shoulder,
        _fly,
        _triceps,
        'Barbell Back Squat',
        'Barbell Row',
        'Lat Pulldown',
        'Leg Press',
        'Face Pull',
        'Dips',
        'Seated Cable Row',
      ])
        (n, _at(n == 'Dips' ? 0 : 60, <int>[8, 8, 8, 7])),
    ];
    await draw(tester, 'finished-5-twelve', _screen(_session(work)));
    await draw(
      tester,
      'finished-6-twelve-below',
      _screen(_session(work)),
      then: () => down(tester),
    );
  });
  testWidgets('backup failed', (tester) async {
    await draw(
      tester,
      'finished-7-backup-failed',
      _screen(
        _today,
        backup: BackupStatus(
          state: BackupState.failed,
          pending: SyncPending(
            workouts: 1,
            lastSyncedAt: null,
            waitingIds: <String>{_today.id},
          ),
        ),
      ),
    );
  });
  testWidgets('not signed in', (tester) async {
    await draw(
      tester,
      'finished-8-signed-out',
      _screen(
        _today,
        coached: false,
        backup: const BackupStatus(
          state: BackupState.signedOut,
          pending: SyncPending(workouts: 1, lastSyncedAt: null),
        ),
      ),
    );
  });
  testWidgets('a small phone', (tester) async {
    await draw(tester, 'finished-9-small', _screen(_today), size: kSmallPhone);
    await draw(
      tester,
      'finished-10-small-below',
      _screen(_today),
      size: kSmallPhone,
      then: () => down(tester),
    );
  });
  testWidgets('large text', (tester) async {
    await draw(tester, 'finished-11-large-text', _screen(_today), text: 2);
    await draw(
      tester,
      'finished-12-large-text-below',
      _screen(_today),
      text: 2,
      then: () => down(tester),
    );
  });
  testWidgets('a pyramid, a warm-up, a lift not done, and a stall', (
    tester,
  ) async {
    final mixed = Session(
      id: 'mixed',
      name: 'Upper',
      startedAt: _day,
      endedAt: _day.add(const Duration(minutes: 71)),
      exercises: <SessionExercise>[
        const SessionExercise(
          id: 'a',
          name: _bench,
          orderIndex: 0,
          sets: <SessionSet>[
            SessionSet(
              id: 'w',
              setNumber: 1,
              reps: 10,
              weightKg: 40,
              isCompleted: true,
              setType: SetType.warmup,
            ),
            SessionSet(
              id: '1',
              setNumber: 2,
              reps: 8,
              weightKg: 55,
              isCompleted: true,
            ),
            SessionSet(
              id: '2',
              setNumber: 3,
              reps: 6,
              weightKg: 60,
              isCompleted: true,
            ),
          ],
        ),
        const SessionExercise(id: 'b', name: _fly, orderIndex: 1),
        ..._session(<_Work>[
          (_incline, _at(22, <int>[8, 7, 6])),
        ]).exercises,
      ],
    );
    await draw(
      tester,
      'finished-13-mixed',
      _screen(
        mixed,
        log: <Session>[
          for (final d in <int>[7, 14, 21])
            _session(<_Work>[
              (_incline, _at(22, <int>[8, 7, 6])),
              (_bench, _at(60, <int>[8, 8, 8])),
            ], daysAgo: d),
        ],
      ),
    );
  });
  testWidgets('from the log', (tester) async {
    await draw(
      tester,
      'finished-14-from-the-log',
      _screen(_today, history: true),
    );
  });
}
