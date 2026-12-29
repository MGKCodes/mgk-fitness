import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_health/mgk_health.dart';
import 'package:mgk_lift/src/core/database/app_database.dart';
import 'package:mgk_lift/src/features/health/data/lift_health.dart';
import 'package:mgk_lift/src/features/health/domain/session_heart.dart';
import 'package:mgk_lift/src/features/stats/data/drift_session_history.dart';
import 'package:mgk_lift/src/features/tracking/data/drift_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';

import '../support/fake_workout_phone.dart';

/// **The session is on the phone before Health is asked for anything, and
/// every way Health can fail leaves it whole.** What was measured is kept;
/// what was not is absent.
///
/// The real recorder, the real database and the real Dart half, against a
/// stand-in for the iPhone half. What the iPhone does is not proved here.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late DateTime clock;
  late FakeWorkoutPhone phone;

  setUp(() {
    db = AppDatabase.memory();
    clock = DateTime(2027, 1, 14, 18);
    phone = FakeWorkoutPhone();
  });
  tearDown(() => db.close());

  DriftSessionRecorder recorder() {
    final heart = SessionHeart(
      workout: () => ChannelWorkout(
        channel: liftWorkoutChannel,
        now: () => clock,
        endTimeout: const Duration(milliseconds: 100),
      ),
      now: () => clock,
    );
    // Its hour is a real timer here.
    addTearDown(heart.discard);
    return DriftSessionRecorder(db, heart: heart);
  }

  /// Three sets of a bench press, with a reading at each.
  Future<void> train(DriftSessionRecorder recorder, {num? bpm = 2}) async {
    var session = await recorder.addExercise('Barbell Bench Press');
    final lift = session.exercises.single.id;
    await recorder.addSet(lift);
    await recorder.addSet(lift);
    session = await recorder.addSet(lift);
    for (final set in session.exercises.single.sets) {
      clock = clock.add(const Duration(minutes: 2));
      await recorder.updateSet(
        set.id,
        reps: 8,
        weightKg: 60,
        isCompleted: true,
      );
      if (bpm != null) phone.reading(bpm, clock);
      await pumpEventQueue();
    }
  }

  Future<Session> stored() async =>
      (await DriftSessionHistory(db).all()).single;

  Future<void> expectWhole({bool figures = false}) async {
    final session = await stored();
    expect(session.isInProgress, isFalse);
    expect(session.exercises.single.sets, hasLength(3));
    expect(session.volumeKg, 3 * 8 * 60);
    expect(session.figures.isEmpty, !figures);
  }

  test('the figures of a session that went well are stored with it, and '
      'handed back by Finish', () async {
    final r = recorder();
    await r.start();
    await pumpEventQueue();
    expect(r.heart, isA<HeartWaiting>());
    await train(r);
    expect(r.heart, const HeartReading(2));
    final finished = await r.finish();

    expect(phone.calls, <String>['start', 'end']);
    await expectWhole(figures: true);
    for (final session in <Session>[finished, await stored()]) {
      expect(session.figures.averageBpm, 2); // 1.6 and 3.2, to whole beats
      expect(session.figures.maximumBpm, 3);
      expect(session.figures.activeKilocalories, 4.5);
    }
    expect(r.heart, isA<HeartOff>());
  });

  test('the session is started, and finished, on the phone before Health '
      'hears of either', () async {
    Future<WorkoutRow>? asStarted;
    Future<WorkoutRow>? asEnded;
    phone.onCall = (method) {
      final row = db.select(db.workouts).getSingle();
      if (method == 'start') asStarted = row;
      if (method == 'end') asEnded = row;
    };
    final r = recorder();
    await r.start();
    await pumpEventQueue();
    await train(r);
    await r.finish();
    expect((await asStarted!).endedAt, isNull);
    expect((await asEnded!).endedAt, isNotNull);
  });

  test('resting is part of the workout: nothing pauses it', () async {
    final r = recorder();
    await r.start();
    await pumpEventQueue();
    await train(r);
    await r.finish();
    expect(phone.calls, isNot(contains('pause')));
  });

  test('no sensor: calories without a heart rate, and no zeroes', () async {
    phone.answers['end'] = () => <String, Object>{
      'readings': 0,
      'activeKilocalories': 4.5,
    };
    final r = recorder();
    await r.start();
    await pumpEventQueue();
    await train(r, bpm: null);
    expect(r.heart, isA<HeartWaiting>());
    await r.finish();
    await expectWhole(figures: true);
    final figures = (await stored()).figures;
    expect(figures.averageBpm, isNull);
    expect(figures.maximumBpm, isNull);
    expect(figures.activeKilocalories, 4.5);
  });

  final ends = <String, FutureOr<Object?> Function()>{
    'nothing came back': () => null,
    'it answered without figures': () => <String, Object>{'readings': 31},
    'it answered unknown': () => <String, Object>{'saved': 'unknown'},
    'every figure was zero': () => <String, Object>{
      'readings': 31,
      'averageBpm': 0,
      'maximumBpm': 0,
      'activeKilocalories': 0,
    },
    'the figures were not numbers': () => <String, Object>{
      'readings': 31,
      'averageBpm': 'x',
      'maximumBpm': double.nan,
    },
    'an error came back': () => throw PlatformException(code: 'lost'),
    'it never answered': () => Completer<Object?>().future,
  };
  for (final MapEntry(key: what, value: answer) in ends.entries) {
    test('ending: $what, and what was measured is kept', () async {
      phone.answers['end'] = answer;
      final r = recorder();
      await r.start();
      await pumpEventQueue();
      phone.energy(7.5);
      await train(r);
      await r.finish();
      await expectWhole(figures: true);
      final figures = (await stored()).figures;
      expect(figures.averageBpm, 2);
      expect(figures.maximumBpm, 2);
      expect(figures.activeKilocalories, 7.5);
    });

    test('ending: $what, with nothing measured', () async {
      phone.answers['end'] = answer;
      final r = recorder();
      await r.start();
      await pumpEventQueue();
      await train(r, bpm: null);
      await r.finish();
      await expectWhole();
      final row = await db.select(db.workouts).getSingle();
      expect(row.heartAverageBpm, isNull);
      expect(row.heartMaximumBpm, isNull);
      expect(row.activeKilocalories, isNull);
    });
  }

  final starts = <String, FutureOr<Object?> Function()>{
    'no iPhone half': () => throw MissingPluginException(),
    'below iOS 26': () => throw PlatformException(code: 'unavailable'),
    'refused': () => throw PlatformException(code: 'begin_failed'),
    'never answered': () => Completer<Object?>().future,
  };
  for (final MapEntry(key: what, value: answer) in starts.entries) {
    test('starting: $what', () async {
      phone.answers['start'] = answer;
      phone.answers['end'] = () => throw PlatformException(code: 'not_running');
      final r = recorder();
      await r.start();
      await train(r);
      expect(r.heart, isA<HeartOff>());
      await r.finish();
      await expectWhole();
    });
  }

  test('a workout that cannot even be made is a session with no '
      'figures', () async {
    final r = DriftSessionRecorder(
      db,
      heart: SessionHeart(workout: () => throw StateError('no')),
    );
    await r.start();
    await train(r);
    await r.finish();
    await expectWhole();
  });

  test(
    'a session lost part way keeps its heart rate and no calories',
    () async {
      final r = recorder();
      await r.start();
      await pumpEventQueue();
      phone.energy(1);
      for (var i = 0; i < 3; i++) {
        phone.reading(4, clock.add(Duration(seconds: i)));
      }
      phone.send(<String, Object>{'type': 'lost'});
      await train(r);
      expect(r.heart, isA<HeartOff>());
      await r.finish();
      await expectWhole(figures: true);
      expect((await stored()).figures.averageBpm, 4);
      // A total that stopped part way is too low to be one.
      expect((await stored()).figures.activeKilocalories, isNull);
    },
  );

  test('a discarded session discards the workout and leaves nothing', () async {
    final r = recorder();
    await r.start();
    await pumpEventQueue();
    await train(r);
    await r.discard();
    await pumpEventQueue();
    expect(phone.calls, <String>['start', 'discard']);
    expect(await db.select(db.workouts).get(), isEmpty);
    expect(r.heart, isA<HeartOff>());
  });

  test('a session that could not start has no workout', () async {
    final r = recorder();
    await r.start();
    await pumpEventQueue();
    await expectLater(r.start(), throwsA(anything));
    await pumpEventQueue();
    expect(phone.calls, <String>['start']);
  });

  test('the figures do not mark the session as changed for backup', () async {
    final r = recorder();
    await r.start();
    await pumpEventQueue();
    await train(r);
    final ended = DateTime(2027, 1, 14, 19);
    await r.finish(at: ended);
    final row = await db.select(db.workouts).getSingle();
    expect(row.heartAverageBpm, isNotNull);
    expect(row.updatedAt, ended);
  });

  test('correcting a session later leaves its figures, and starts no '
      'workout', () async {
    final r = recorder();
    await r.start();
    await pumpEventQueue();
    await train(r);
    final done = await r.finish();
    phone.calls.clear();

    final editor = DriftSessionRecorder.editing(db, done.id);
    expect(editor.heart, isA<HeartOff>());
    await editor.updateSet(
      done.exercises.single.sets.first.id,
      reps: 9,
      isCompleted: true,
    );
    expect((await editor.finish()).figures.averageBpm, 2);
    expect(phone.calls, isEmpty);
  });

  group('the app was closed in the middle of a session', () {
    test('it carries on as an ordinary session and stores nothing', () async {
      final before = recorder();
      await before.start();
      await pumpEventQueue();
      final row = await before.addExercise('Barbell Row');
      await before.addSet(row.exercises.single.id);
      phone.reading(2, clock);
      await pumpEventQueue();

      // The process dies here. What main() does at the next launch, and a new
      // recorder over the same database:
      await endLeftoverWorkout(liftWorkoutChannel);
      expect(phone.calls, <String>['start', 'endLeftover']);
      final after = recorder();
      final open = (await after.current())!;
      expect(after.heart, isA<HeartOff>());
      await after.updateSet(
        open.exercises.single.sets.single.id,
        reps: 5,
        weightKg: 50,
        isCompleted: true,
      );
      await pumpEventQueue();
      final done = await after.finish();
      expect(done.completedSets, 1);
      expect(done.figures.isEmpty, isTrue);
      expect(phone.calls, <String>['start', 'endLeftover']);
    });

    test('and nothing about ending the leftover can throw', () async {
      phone.answers['endLeftover'] = () => throw MissingPluginException();
      await endLeftoverWorkout(liftWorkoutChannel);
    });
  });
}
