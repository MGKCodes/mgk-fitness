/// The real session, over the real recorder (piece L3 of docs/lift-3.0.0.md).
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_session.dart
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/tracking/data/in_memory_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/presentation/active_session_screen.dart';

import '../tracking/session_driver.dart';
import 'plate.dart';

/// Thursday 14 January, the day in the drawing.
final DateTime _start = DateTime(2027, 1, 14, 18, 30);

const _bench = 'Barbell Bench Press';
const _incline = 'Incline Dumbbell Press';
const _shoulder = 'Dumbbell Shoulder Press';
const _fly = 'Cable Fly';
const _triceps = 'Cable Tricep Pushdown';

typedef _Work = (String, double, List<int>);

const List<_Work> _push = <_Work>[
  (_bench, 62.5, <int>[8, 8, 8]),
  (_incline, 22, <int>[10, 10, 10]),
  (_shoulder, 20, <int>[8, 8, 8]),
  (_fly, 15, <int>[12, 12, 12]),
  (_triceps, 25, <int>[12, 12, 12]),
];

/// A session of [work] with its first [logged] sets logged.
Session _session(
  List<_Work> work, {
  int logged = 0,
  String name = 'Push',
  DateTime? at,
  bool over = false,
}) {
  var left = logged;
  final from = at ?? _start;
  return Session(
    id: over ? 'old-$from' : 'open',
    name: name,
    startedAt: from,
    endedAt: over ? from.add(const Duration(minutes: 58)) : null,
    exercises: <SessionExercise>[
      for (final (i, (lift, kg, reps)) in work.indexed)
        SessionExercise(
          id: 'e$i',
          name: lift,
          orderIndex: i,
          sets: <SessionSet>[
            for (final (n, r) in reps.indexed)
              SessionSet(
                id: 'e$i-$n',
                setNumber: n + 1,
                reps: r,
                weightKg: kg,
                isCompleted: left-- > 0,
              ),
          ],
        ),
    ],
  );
}

final List<Session> _log = <Session>[
  _session(
    const <_Work>[
      (_bench, 60, <int>[8, 8, 8]),
      (_incline, 22, <int>[10, 10, 9]),
      (_shoulder, 20, <int>[8, 7, 6]),
      (_fly, 15, <int>[12, 11, 10]),
      (_triceps, 25, <int>[12, 11, 9]),
    ],
    logged: 99,
    at: DateTime(2027, 1, 7, 18),
    over: true,
  ),
];

Widget _screen(Session session, {bool editing = false}) => ActiveSessionScreen(
  recorder: InMemorySessionRecorder(session),
  session: session,
  log: _log,
  editing: editing,
  reasons: const <String, String>{
    'barbell bench press': 'Up to 62.5 kg. You got all 3 sets of 8 at 60 kg.',
  },
  now: _start.add(const Duration(minutes: 12, seconds: 40)),
  onOpenCoach: () {},
);

Future<void> _settled(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  Future<void> draw(
    WidgetTester tester,
    String name,
    Widget screen, {
    Size size = kPhone,
    Future<void> Function()? then,
  }) => plate(
    tester,
    name,
    screen,
    size: size,
    drive: (tester) async {
      await _settled(tester);
      await then?.call();
      await _settled(tester);
    },
  );

  testWidgets('a barbell set in hand', (tester) async {
    await draw(
      tester,
      'session-1-barbell',
      _screen(_session(_push, logged: 1)),
    );
  });
  testWidgets('a dumbbell set in hand', (tester) async {
    await draw(
      tester,
      'session-2-dumbbell',
      _screen(_session(_push, logged: 3)),
    );
  });
  testWidgets('a lift typed in', (tester) async {
    await draw(
      tester,
      'session-3-typed-in',
      _screen(
        _session(const <_Work>[
          ('Smith incline, feet up', 40, <int>[10, 10, 10]),
          (_fly, 15, <int>[12, 12, 12]),
        ]),
      ),
    );
  });
  testWidgets('resting', (tester) async {
    await draw(
      tester,
      'session-4-rest',
      _screen(_session(_push, logged: 1)),
      then: () => logSet(tester),
    );
  });
  testWidgets('resting, with the dials up', (tester) async {
    await draw(
      tester,
      'session-5-rest-behind',
      _screen(_session(_push, logged: 1)),
      then: () async {
        await logSet(tester);
        await tester.tap(square(_bench, 'set 1'));
      },
    );
  });
  testWidgets('typing the weight', (tester) async {
    await draw(
      tester,
      'session-6-typing',
      _screen(_session(_push, logged: 1)),
      then: () async {
        await tester.showKeyboard(weightField);
        tester.view.viewInsets = const FakeViewPadding(bottom: 291 * 3);
      },
    );
  });
  testWidgets("the lift's menu", (tester) async {
    await draw(
      tester,
      'session-7-menu',
      _screen(_session(_push, logged: 1)),
      then: () async {
        await tester.tap(find.byTooltip('More for this lift'));
      },
    );
  });
  testWidgets('twelve lifts', (tester) async {
    await draw(
      tester,
      'session-8-twelve',
      _screen(
        _session(<_Work>[
          ..._push,
          for (final n in <String>[
            'Barbell Back Squat',
            'Barbell Row',
            'Lat Pulldown',
            'Leg Press',
            'Face Pull',
            'Dips',
            'Seated Cable Row',
          ])
            (n, 60, <int>[8, 8, 8]),
        ], logged: 18),
      ),
    );
  });
  testWidgets('six sets on a lift', (tester) async {
    await draw(
      tester,
      'session-9-six-sets',
      _screen(
        _session(const <_Work>[
          (_bench, 62.5, <int>[8, 8, 8, 8, 8, 8]),
          (_incline, 22, <int>[10, 10, 10]),
          (_fly, 15, <int>[12, 12, 12]),
        ], logged: 2),
      ),
    );
  });
  testWidgets('correcting a past session', (tester) async {
    await draw(
      tester,
      'session-10-editing',
      _screen(_session(_push, logged: 14), editing: true),
      then: () async {
        await tester.tap(square(_bench, 'set 2'));
      },
    );
  });
  testWidgets('small', (tester) async {
    await draw(
      tester,
      'session-11-small',
      _screen(_session(_push, logged: 1)),
      size: kSmallPhone,
    );
  });
  testWidgets('small, resting', (tester) async {
    await draw(
      tester,
      'session-12-small-rest',
      _screen(_session(_push, logged: 1)),
      size: kSmallPhone,
      then: () => logSet(tester),
    );
  });
  testWidgets('a bar with six plates a side', (tester) async {
    await draw(
      tester,
      'session-17-heavy',
      _screen(
        _session(const <_Work>[
          ('Barbell Back Squat', 187.5, <int>[5, 5, 5]),
          (_fly, 15, <int>[12, 12, 12]),
        ]),
      ),
    );
  });
  testWidgets('narrow, resting, with text at twice the size', (tester) async {
    await draw(
      tester,
      'session-18-small-rest-large-text',
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: _screen(_session(_push, logged: 1)),
        ),
      ),
      size: kSmallPhone,
      then: () => logSet(tester),
    );
  });
  testWidgets('small, with text at twice the size', (tester) async {
    await draw(
      tester,
      'session-13-small-large-text',
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: _screen(_session(_push, logged: 1)),
        ),
      ),
      size: kSmallPhone,
    );
  });
  testWidgets('text at twice the size', (tester) async {
    await draw(
      tester,
      'session-16-large-text',
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: _screen(_session(_push, logged: 1)),
        ),
      ),
    );
  });
  testWidgets('a message over the dials', (tester) async {
    await draw(
      tester,
      'session-14-message',
      _screen(_session(_push, logged: 1)),
      then: () async {
        await liftMenu(tester, 'Remove set 2');
      },
    );
  });
  testWidgets('no lifts yet', (tester) async {
    await draw(tester, 'session-15-empty', _screen(_session(const <_Work>[])));
  });
}
