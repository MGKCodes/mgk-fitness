/// The real screens behind the tabs that a lifter trains with (piece L8 of
/// docs/lift-3.0.0.md). Every figure is made up.
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_behind.dart
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/stats/presentation/history_screen.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_units/mgk_units.dart';

import 'plate.dart';

/// Thursday 14 January, the day in the other plates.
final DateTime _now = DateTime(2027, 1, 14, 18, 30);

SessionSet _set(String id, int n, double kg, int reps) => SessionSet(
  id: '$id-$n',
  setNumber: n,
  reps: reps,
  weightKg: kg,
  isCompleted: true,
);

Session _did(
  String name,
  DateTime at,
  Map<String, List<(double, int)>> lifts, {
  int minutes = 52,
}) {
  final id = at.toIso8601String();
  return Session(
    id: id,
    name: name,
    startedAt: at,
    endedAt: at.add(Duration(minutes: minutes)),
    exercises: <SessionExercise>[
      for (final (i, lift) in lifts.entries.indexed)
        SessionExercise(
          id: '$id-$i',
          name: lift.key,
          orderIndex: i,
          sets: <SessionSet>[
            for (final (n, (kg, reps)) in lift.value.indexed)
              _set('$id-$i', n + 1, kg, reps),
          ],
        ),
    ],
  );
}

/// Twelve weeks of a push day, a pull day and a leg day, the bench creeping
/// up with two weeks where it did not.
final List<Session> _log = <Session>[
  for (var week = 0; week < 12; week++) ...<Session>[
    if (week > 0)
      _did(
        'Legs',
        DateTime(2027, 1, 16 - 7 * week, 10),
        <String, List<(double, int)>>{
          'Barbell Back Squat': <(double, int)>[(100, 5), (100, 5), (100, 5)],
          'Leg Press': <(double, int)>[(160, 10), (160, 10), (160, 9)],
        },
        minutes: 61,
      ),
    _did(
      'Pull',
      DateTime(2027, 1, 13 - 7 * week, 18),
      <String, List<(double, int)>>{
        'Barbell Row': <(double, int)>[(70, 8), (70, 8), (70, 7)],
        'Pull-up': <(double, int)>[(0, 9), (0, 8), (0, 7)],
      },
      minutes: 47,
    ),
    _did(
      'Push',
      DateTime(2027, 1, 11 - 7 * week, 18),
      <String, List<(double, int)>>{
        'Barbell Bench Press': <(double, int)>[
          for (final reps in <int>[8, 8, week.isEven ? 7 : 8])
            (
              <double>[
                62.5, 62.5, 60, 60, 57.5, 60, 57.5, 55, 55, 52.5, 55, 50, //
              ][week],
              reps,
            ),
        ],
        'Cable Fly': <(double, int)>[(15, 12), (15, 11), (15, 10)],
      },
    ),
  ],
]..sort((a, b) => b.startedAt.compareTo(a.startedAt));

const Size _tall = Size(393, 1500);

/// The smallest phone with the largest text.
const ({Size size, double text}) _tight = (size: kSmallPhone, text: 2);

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
  Future<void> settle() async {
    for (var i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  await plate(
    tester,
    'behind-$name',
    child,
    size: size,
    drive: (tester) async {
      await settle();
      if (then != null) {
        await then();
        await settle();
      }
    },
  );
}

HistoryScreen _history(
  List<Session> log, {
  MassUnit unit = MassUnit.kilograms,
}) => HistoryScreen(log: log, now: _now, massUnit: unit, onOpen: (_) {});

void main() {
  group('history', () {
    testWidgets('full', (tester) async {
      await _draw(tester, '1-history-full', _history(_log));
    });
    testWidgets('empty', (tester) async {
      await _draw(tester, '1-history-empty', _history(const <Session>[]));
    });
    testWidgets('small, large text', (tester) async {
      await _draw(
        tester,
        '1-history-small-large-text',
        _history(_log, unit: MassUnit.pounds),
        size: _tight.size,
        text: _tight.text,
      );
    });
  });
}
