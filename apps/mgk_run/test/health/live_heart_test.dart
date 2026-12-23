import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/health/data/channel_run_workout.dart';
import 'package:mgk_run/src/features/health/data/health_warm_up.dart';
import 'package:mgk_run/src/features/health/domain/health_workout.dart';
import 'package:mgk_run/src/features/health/domain/run_heart.dart';
import 'package:mgk_run/src/features/health/domain/workout_source.dart';
import 'package:mgk_run/src/features/recording/domain/run_point.dart';

import '../support/fake_workout_phone.dart';

class _Health implements WorkoutSource {
  int requests = 0;

  @override
  Future<bool> requestAccess() async {
    requests++;
    return true;
  }

  @override
  Future<List<HealthWorkout>> since(DateTime from) async =>
      const <HealthWorkout>[];
}

/// The states a running screen can be in, and the rule that a number is never
/// shown once it is old. `testWidgets` for its clock: the timers are fake.
void main() {
  late DateTime clock;
  setUp(() => clock = DateTime(2026, 12, 23, 9));

  Future<void> pass(WidgetTester tester, Duration time) async {
    clock = clock.add(time);
    await tester.pump(time);
  }

  testWidgets('waiting, reading, lost, and reading again', (tester) async {
    final phone = FakeWorkoutPhone();
    final workout = ChannelRunWorkout(now: () => clock);
    final seen = <LiveHeart>[];
    workout.heartChanges.listen(seen.add);
    expect(workout.heart, isA<HeartOff>());

    await workout.start();
    expect(workout.heart, isA<HeartWaiting>());
    await pass(tester, const Duration(minutes: 5));
    expect(workout.heart, isA<HeartWaiting>(), reason: 'no sensor, all run');

    phone.reading(1, clock);
    await tester.pump();
    expect(workout.heart, const HeartReading(1));

    // The longest gap and the longest delay seen on a phone, together.
    await pass(tester, const Duration(seconds: 13));
    expect(workout.heart, const HeartReading(1));
    await pass(tester, const Duration(seconds: 2));
    expect(workout.heart, isA<HeartLost>());

    phone.reading(2, clock);
    await tester.pump();
    expect(workout.heart, const HeartReading(2));

    await workout.finish();
    expect(workout.heart, isA<HeartOff>());
    await tester.pump();
    expect(seen.map((h) => h.runtimeType), <Type>[
      HeartWaiting,
      HeartReading,
      HeartLost,
      HeartReading,
      HeartOff,
    ]);
    expect(phone.listenedTo, isFalse);
  });

  testWidgets('an old reading is not shown, even before the timer says so', (
    tester,
  ) async {
    final phone = FakeWorkoutPhone();
    final workout = ChannelRunWorkout(now: () => clock);
    await workout.start();
    await tester.pump();
    phone.reading(1, clock);
    await tester.pump();
    // iOS stopped the timers: the clock moved and nothing fired.
    clock = clock.add(const Duration(minutes: 1));
    expect(workout.heart, isA<HeartLost>());

    // One that was held back and arrives late is not news either.
    phone.reading(2, clock.subtract(const Duration(seconds: 20)));
    await tester.pump();
    expect(workout.heart, isA<HeartLost>());
    await workout.discard();
  });

  testWidgets('a zero, a nonsense event and an unknown one are ignored', (
    tester,
  ) async {
    final phone = FakeWorkoutPhone();
    final workout = ChannelRunWorkout(now: () => clock);
    await workout.start();
    await tester.pump();
    phone
      ..reading(0, clock)
      ..send(<String, Object>{'type': 'heartRate'})
      ..send(<String, Object>{'type': 'something new'})
      ..send('not a map');
    await tester.pump();
    expect(workout.heart, isA<HeartWaiting>());
    await workout.discard();
  });

  testWidgets('a session that ends by itself turns it off', (tester) async {
    final phone = FakeWorkoutPhone();
    final workout = ChannelRunWorkout(now: () => clock);
    await workout.start();
    await tester.pump();
    phone.reading(1, clock);
    phone.send(<String, Object>{'type': 'lost'});
    await tester.pump();
    expect(workout.heart, isA<HeartOff>());
    expect(await workout.finish(), isNull);
    expect(phone.calls, <String>['start'], reason: 'nothing left to end');
  });

  test('a reading does not print its number', () {
    expect(const HeartReading(1).toString(), 'HeartReading');
  });

  group('the average of each split', () {
    final start = DateTime(2026, 12, 23, 9);
    // A fix every 10 s, about 50 m apart: a kilometre every 200 s or so, and
    // 1.5 km in all.
    final trace = <RunPoint>[
      for (var i = 0; i <= 30; i++)
        RunPoint(
          latitude: 51.5 + i * 0.00045,
          longitude: -0.1,
          accuracyMeters: 5,
          timestamp: start.add(Duration(seconds: i * 10)),
        ),
    ];
    HeartSample at(int second, double bpm) => HeartSample(
      at: start.add(Duration(seconds: second)),
      bpm: bpm,
    );

    test('takes the readings from its own stretch', () {
      final rates = splitHeartRates(trace, <HeartSample>[
        for (var s = 0; s < 190; s += 5) at(s, 1),
        for (var s = 210; s <= 300; s += 5) at(s, 3),
      ]);
      expect(rates, <int, int>{1: 1, 2: 3});
    });

    test('is absent where there were too few, never 0', () {
      final rates = splitHeartRates(trace, <HeartSample>[
        for (var s = 0; s < 190; s += 5) at(s, 1),
        at(220, 3),
        at(225, 3),
        at(400, 3), // after the last fix
      ]);
      expect(rates, <int, int>{1: 1});
      expect(splitHeartRates(trace, const <HeartSample>[]), isEmpty);
      expect(
        splitHeartRates(const <RunPoint>[], <HeartSample>[at(1, 1)]),
        isEmpty,
      );
    });
  });

  group('before a run', () {
    testWidgets('Health is asked only where a workout can run', (tester) async {
      final phone = FakeWorkoutPhone();
      final health = _Health();
      await HealthWarmUp(health: health).ask();
      expect(health.requests, 1);

      phone.answers['isAvailable'] = () => false;
      await HealthWarmUp(health: health).ask();
      expect(health.requests, 1);
    });

    testWidgets('and neither asking nor warming up can throw', (tester) async {
      final phone = FakeWorkoutPhone();
      phone.answers['isAvailable'] = () => throw MissingPluginException();
      phone.answers['prepare'] = () => throw PlatformException(code: 'no');
      final health = _Health();
      await HealthWarmUp(health: health).ask();
      await HealthWarmUp(health: health).prepare();
      expect(health.requests, 0);
    });
  });
}
