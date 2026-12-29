/// Heart rate and calories beside a session (pieces H1 and H2 of
/// docs/lift-3.0.0.md), on the real screens. Every figure is made up.
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_health.dart
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_health/mgk_health.dart';
import 'package:mgk_lift/src/features/health/domain/health_access.dart';
import 'package:mgk_lift/src/features/health/domain/session_figures.dart';
import 'package:mgk_lift/src/features/health/presentation/health_ask_screen.dart';
import 'package:mgk_lift/src/features/settings/domain/unit_preferences.dart';
import 'package:mgk_lift/src/features/settings/presentation/settings_screen.dart';
import 'package:mgk_lift/src/features/tracking/domain/rest_alerts.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/presentation/active_session_screen.dart';
import 'package:mgk_lift/src/features/tracking/presentation/session_summary_screen.dart';

import '../support/fake_health.dart';
import '../tracking/session_driver.dart';
import 'plate.dart';

/// Thursday 14 January, the day in the drawing.
final DateTime _start = DateTime(2027, 1, 14, 18, 30);

const List<(String, double, List<int>)> _push = <(String, double, List<int>)>[
  ('Barbell Bench Press', 62.5, <int>[8, 8, 8]),
  ('Incline Dumbbell Press', 22, <int>[10, 10, 10]),
  ('Dumbbell Shoulder Press', 20, <int>[8, 8, 8]),
  ('Cable Fly', 15, <int>[12, 12, 12]),
  ('Cable Tricep Pushdown', 25, <int>[12, 12, 12]),
];

Session _session({int logged = 1, bool over = false, int daysAgo = 0}) {
  var left = over ? 99 : logged;
  final from = _start.subtract(Duration(days: daysAgo));
  return Session(
    id: 'd$daysAgo',
    name: 'Push',
    startedAt: from,
    endedAt: over ? from.add(const Duration(minutes: 52, seconds: 10)) : null,
    exercises: <SessionExercise>[
      for (final (i, (lift, kg, reps)) in _push.indexed)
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
                weightKg: daysAgo > 0 ? kg - 2.5 : kg,
                isCompleted: left-- > 0,
              ),
          ],
        ),
    ],
  );
}

final List<Session> _log = <Session>[_session(over: true, daysAgo: 7)];

const SessionFigures _all = SessionFigures(
  averageBpm: 118,
  maximumBpm: 151,
  activeKilocalories: 312.4,
);

Widget _set(LiveHeart heart) {
  final session = _session();
  return ActiveSessionScreen(
    recorder: HeartRecorder(session, heart: heart),
    session: session,
    log: _log,
    now: _start.add(const Duration(minutes: 12, seconds: 40)),
    onOpenCoach: () {},
  );
}

Widget _finished(SessionFigures figures, {bool past = false}) =>
    SessionSummaryScreen(
      session: withFigures(_session(over: true), figures),
      log: _log,
      onFeel: past ? null : (_) async {},
      onEdit: past ? () {} : null,
      onDelete: past ? () {} : null,
    );

Widget _settings(HealthAnswer answer) => SettingsScreen(
  initial: const UnitPreferences(),
  restAlerts: FakeRestAlerts(isAllowed: true, wasAsked: true),
  health: fakeHealth(store: InMemoryHealthAnswer(answer)),
);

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
      'health-$name',
      screen,
      size: size,
      drive: (tester) async {
        await settle();
        await then?.call();
        await settle();
      },
    );
  }

  testWidgets('the question', (tester) async {
    await draw(tester, '1-ask-first', HealthAskScreen(access: fakeHealth()));
  });
  for (final (n, state, heart) in const <(int, String, LiveHeart)>[
    (2, 'reading', HeartReading(128)),
    (3, 'waiting', HeartWaiting()),
    (4, 'lost', HeartLost()),
    (5, 'off', HeartOff()),
  ]) {
    testWidgets('a set in hand, $state', (tester) async {
      await draw(tester, '$n-set-$state', _set(heart));
    });
  }
  testWidgets('resting, with a reading', (tester) async {
    await draw(
      tester,
      '6-rest-reading',
      _set(const HeartReading(128)),
      then: () => logSet(tester),
    );
  });
  testWidgets('resting, waiting', (tester) async {
    await draw(
      tester,
      '7-rest-waiting',
      _set(const HeartWaiting()),
      then: () => logSet(tester),
    );
  });
  testWidgets('finished, all three', (tester) async {
    await draw(tester, '8-finished-all', _finished(_all));
  });
  testWidgets('finished, heart rate alone', (tester) async {
    await draw(
      tester,
      '9-finished-heart',
      _finished(const SessionFigures(averageBpm: 118, maximumBpm: 151)),
    );
  });
  testWidgets('finished, none', (tester) async {
    await draw(tester, '10-finished-none', _finished(SessionFigures.none));
  });
  testWidgets('a past session', (tester) async {
    await draw(tester, '11-past-all', _finished(_all, past: true));
  });
  testWidgets('the row in Settings', (tester) async {
    await draw(tester, '12-settings-off', _settings(HealthAnswer.unasked));
  });
  for (final (n, state, answer) in const <(int, String, HealthAnswer)>[
    (13, 'off', HealthAnswer.unasked),
    (14, 'asked', HealthAnswer.asked),
  ]) {
    testWidgets('its sheet, $state', (tester) async {
      await draw(
        tester,
        '$n-sheet-$state',
        _settings(answer),
        then: () => tester.tap(find.text('Apple Health')),
      );
    });
  }

  // The narrowest phone with the largest text.
  testWidgets('small and large: the question', (tester) async {
    await draw(
      tester,
      '15-ask-small-large',
      HealthAskScreen(access: fakeHealth()),
      size: kSmallPhone,
      text: 2,
    );
  });
  testWidgets('small and large: a set', (tester) async {
    await draw(
      tester,
      '16-set-small-large',
      _set(const HeartReading(128)),
      size: kSmallPhone,
      text: 2,
    );
  });
  testWidgets('small and large: resting', (tester) async {
    await draw(
      tester,
      '17-rest-small-large',
      _set(const HeartReading(128)),
      size: kSmallPhone,
      text: 2,
      then: () => logSet(tester),
    );
  });
  testWidgets('small and large: finished', (tester) async {
    await draw(
      tester,
      '18-finished-small-large',
      _finished(_all),
      size: kSmallPhone,
      text: 2,
      then: () =>
          tester.drag(find.byType(CustomScrollView), const Offset(0, -260)),
    );
  });
  testWidgets('small: a set', (tester) async {
    await draw(
      tester,
      '19-set-small',
      _set(const HeartReading(128)),
      size: kSmallPhone,
    );
  });
}
