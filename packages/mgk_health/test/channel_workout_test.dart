import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_health/mgk_health.dart';

import 'support/fake_workout_phone.dart';

const WorkoutChannel _other = WorkoutChannel(
  methodName: 'other.app/workout',
  eventName: 'other.app/workout/events',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 12, 23, 9);

  group('the channel names are the ones passed in', () {
    test('as written', () {
      expect(_other.methods.name, 'other.app/workout');
      expect(_other.eventChannel.name, 'other.app/workout/events');
    });

    test('and every call goes to them, and nowhere else', () async {
      final mine = FakeWorkoutPhone();
      final other = FakeWorkoutPhone(_other);

      await _other.isAvailable();
      await _other.prepare();
      final workout = ChannelWorkout(channel: _other);
      await workout.start();
      await workout.pause();
      await workout.resume();
      await workout.finish();
      await workout.discard();
      await endLeftoverWorkout(_other);

      expect(other.calls, <String>[
        'isAvailable',
        'prepare',
        'start',
        'pause',
        'resume',
        'end',
        'discard',
        'endLeftover',
      ]);
      expect(mine.calls, isEmpty);
    });
  });

  test('two sessions with different names do not hear each other', () async {
    final mine = FakeWorkoutPhone();
    final other = FakeWorkoutPhone(_other);
    final a = ChannelWorkout(channel: testChannel, now: () => now);
    final b = ChannelWorkout(channel: _other, now: () => now);
    await a.start();
    await b.start();
    await pumpEventQueue();

    mine.reading(1, now);
    await pumpEventQueue();
    expect(a.heart, const HeartReading(1));
    expect(b.heart, isA<HeartWaiting>());

    other.reading(2, now);
    await pumpEventQueue();
    expect(a.heart, const HeartReading(1));
    expect(b.heart, const HeartReading(2));

    mine.send(<String, Object>{'type': 'lost'});
    await pumpEventQueue();
    expect(a.heart, isA<HeartOff>());
    expect(b.heart, const HeartReading(2));

    await b.discard();
    expect(mine.calls, <String>['start']);
    expect(other.calls, <String>['start', 'discard']);
  });

  group('the figures', () {
    Future<WorkoutFigures?> after(
      FakeWorkoutPhone phone, {
      required int readings,
    }) async {
      final workout = ChannelWorkout(channel: testChannel, now: () => now);
      await workout.start();
      await pumpEventQueue();
      phone.energy(7.5);
      for (var i = 0; i < readings; i++) {
        phone.reading(i + 1, now.add(Duration(seconds: i)));
      }
      await pumpEventQueue();
      return workout.finish();
    }

    test("are Health's own when it gives them", () async {
      final phone = FakeWorkoutPhone();
      phone.answers['end'] = () => <String, Object>{
        'readings': 31,
        'averageBpm': 1.6,
        'maximumBpm': 3.2,
        'activeKilocalories': 4.5,
      };
      final figures = (await after(phone, readings: 5))!;
      expect(figures.averageBpm, 2);
      expect(figures.maximumBpm, 3);
      expect(figures.activeKilocalories, 4.5);
      expect(figures.samples, hasLength(5));
    });

    test('are worked out from what arrived when it fails', () async {
      final phone = FakeWorkoutPhone();
      phone.answers['end'] = () => throw PlatformException(code: 'lost');
      final figures = (await after(phone, readings: 3))!;
      expect(figures.averageBpm, 2);
      expect(figures.maximumBpm, 3);
      expect(figures.activeKilocalories, 7.5);
    });

    test('have no average from two readings', () async {
      final figures = (await after(FakeWorkoutPhone(), readings: 2))!;
      expect(figures.averageBpm, isNull);
      expect(figures.maximumBpm, isNull);
    });
  });
}
