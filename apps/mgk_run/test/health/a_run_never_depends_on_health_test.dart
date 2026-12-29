import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_health/mgk_health.dart';
import 'package:mgk_run/src/features/health/data/run_health.dart';
import 'package:mgk_run/src/features/health/domain/run_health_metrics.dart';
import 'package:mgk_run/src/features/history/data/drift_run_repository.dart';
import 'package:mgk_run/src/features/recording/data/location_source.dart';
import 'package:mgk_run/src/features/recording/data/recording_run_recorder.dart';
import 'package:mgk_run/src/features/recording/data/run_recovery.dart';
import 'package:mgk_run/src/features/recording/domain/run_point.dart';
import 'package:mgk_run/src/features/recording/domain/run_recorder.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';

import '../support/fake_workout_phone.dart';

class _Sky implements LocationSource {
  final StreamController<RunPoint> _fixes =
      StreamController<RunPoint>.broadcast();
  LocationUnavailable? refuses;

  @override
  Stream<RunPoint> get fixes => _fixes.stream;
  @override
  Future<void> start() async {
    if (refuses case final LocationUnavailable no) throw no;
  }

  @override
  Future<void> stop() async {}
  void emit(RunPoint point) => _fixes.add(point);
}

class _NoSteps implements RunHealthSource {
  @override
  Future<RunHealthMetrics> forInterval({
    required DateTime start,
    required DateTime end,
  }) async => RunHealthMetrics.none;
}

/// **The run is on the phone before Health is asked for anything, and every
/// way Health can fail leaves it whole.** What was measured is kept; what was not
/// is absent.
///
/// The real recorder and the real Dart half, against a stand-in for the iPhone
/// half. What the iPhone does is not proved here.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late _Sky sky;
  late DateTime clock;
  late FakeWorkoutPhone phone;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    sky = _Sky();
    clock = DateTime(2026, 12, 23, 9);
    phone = FakeWorkoutPhone();
  });
  tearDown(() => db.close());

  RecordingRunRecorder recorder() => RecordingRunRecorder(
    source: sky,
    db: db,
    health: _NoSteps(),
    workout: ChannelWorkout(
      channel: runWorkoutChannel,
      now: () => clock,
      endTimeout: const Duration(milliseconds: 100),
    ),
    newId: () => 'run-1',
    now: () => clock,
  );

  /// 300 s and about 1.5 km, with a reading at every fix.
  Future<void> run(RecordingRunRecorder recorder, {num? bpm = 2}) async {
    for (var i = 0; i <= 30; i++) {
      sky.emit(
        RunPoint(
          latitude: 51.5 + i * 0.00045,
          longitude: -0.1,
          accuracyMeters: 5,
          timestamp: clock,
        ),
      );
      if (bpm != null) phone.reading(bpm, clock);
      await pumpEventQueue();
      if (i < 30) clock = clock.add(const Duration(seconds: 10));
    }
  }

  Future<RunSummary> stored() async =>
      (await DriftRunRepository(db).runDetail('run-1'))!;

  Future<void> expectWhole({bool figures = false}) async {
    final log = await DriftRunRepository(db).fetchRuns();
    expect(log, hasLength(1));
    final run = await stored();
    expect(run.distanceMeters, closeTo(1500, 15));
    expect(run.duration, const Duration(minutes: 5));
    expect(run.points, hasLength(31));
    expect(run.splits, hasLength(2));
    if (!figures) expect(run.heart, isNull);
  }

  test('the figures of a run that went well are stored with it', () async {
    final r = recorder();
    await r.start();
    await pumpEventQueue();
    await run(r);
    expect(r.heart, const HeartReading(2));
    await r.stop();

    expect(phone.calls, <String>['start', 'end']);
    await expectWhole(figures: true);
    final heart = (await stored()).heart!;
    expect(heart.averageBpm, 2); // 1.6 and 3.2, to whole beats
    expect(heart.maximumBpm, 3);
    expect(heart.activeKilocalories, 4.5);
    expect(heart.splitBpm, <int, int>{1: 2, 2: 2});
    // The columns the backup and the run's note read stay empty.
    final row = (await db.runById('run-1'))!;
    expect(
      <Object?>[row.avgHr, row.maxHr, row.caloriesEst],
      <Object?>[null, null, null],
    );
    expect(
      (await db.splitsForRun('run-1')).map((s) => s.avgHr).nonNulls,
      isEmpty,
    );
  });

  test(
    'the run is finished on the phone before the workout is ended',
    () async {
      Future<RunRow?>? asEnded;
      phone.onCall = (method) {
        if (method == 'end') asEnded = db.runById('run-1');
      };
      final r = recorder();
      await r.start();
      await run(r);
      await r.stop();
      final row = await asEnded;
      expect(row!.endedAt, isNotNull);
      expect(row.distanceM, closeTo(1500, 15));
    },
  );

  test('no sensor: energy without a heart rate, and no zeroes', () async {
    phone.answers['end'] = () => <String, Object>{
      'readings': 0,
      'activeKilocalories': 4.5,
    };
    final r = recorder();
    await r.start();
    await pumpEventQueue();
    await run(r, bpm: null);
    expect(r.heart, isA<HeartWaiting>());
    await r.stop();
    await expectWhole(figures: true);
    final heart = (await stored()).heart!;
    expect(heart.averageBpm, isNull);
    expect(heart.maximumBpm, isNull);
    expect(heart.splitBpm, isEmpty);
    expect(heart.activeKilocalories, 4.5);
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
    // Finished from paused, which is how a run ends.
    test('ending: $what, and what was measured is kept', () async {
      phone.answers['end'] = answer;
      final r = recorder();
      await r.start();
      await pumpEventQueue();
      phone
        ..energy(1)
        ..energy(7.5);
      await run(r, bpm: 2);
      phone.reading(5, clock.add(const Duration(seconds: 1)));
      await pumpEventQueue();
      await r.pause();
      // A rest is in neither the average nor the maximum.
      phone.reading(200, clock.add(const Duration(seconds: 2)));
      await pumpEventQueue();
      await r.stop();
      expect(r.status, RecorderStatus.stopped);
      await expectWhole(figures: true);
      final heart = (await stored()).heart!;
      expect(heart.averageBpm, 2);
      expect(heart.maximumBpm, 5);
      expect(heart.activeKilocalories, 7.5);
      expect(heart.splitBpm, <int, int>{1: 2, 2: 2});
    });

    test('ending: $what, with nothing measured', () async {
      phone.answers['end'] = answer;
      final r = recorder();
      await r.start();
      await pumpEventQueue();
      await run(r, bpm: null);
      await r.pause();
      await r.stop();
      await expectWhole();
    });
  }

  test("a run finished from paused keeps Health's own figures", () async {
    final r = recorder();
    await r.start();
    await pumpEventQueue();
    await run(r, bpm: 9);
    await r.pause();
    await r.stop();
    expect(phone.calls, <String>['start', 'pause', 'end']);
    final heart = (await stored()).heart!;
    expect(heart.averageBpm, 2);
    expect(heart.maximumBpm, 3);
  });

  test('two readings are not an average, from either side', () async {
    for (final answer in <Map<String, Object>?>[
      null,
      <String, Object>{'readings': 2, 'averageBpm': 1.0, 'maximumBpm': 1.0},
    ]) {
      phone.answers['end'] = () => answer;
      final r = recorder();
      await r.start();
      await pumpEventQueue();
      phone
        ..reading(1, clock)
        ..reading(1, clock.add(const Duration(seconds: 5)));
      await run(r, bpm: null);
      await r.stop();
      await expectWhole();
      await db.deleteRun('run-1');
    }
  });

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
      phone.answers['pause'] = answer;
      final r = recorder();
      await r.start();
      await run(r);
      expect(r.heart, isA<HeartOff>());
      await r.pause();
      await r.resume();
      await r.stop();
      await expectWhole();
    });
  }

  test('a session lost part way keeps its heart rate and no energy', () async {
    final r = recorder();
    await r.start();
    await pumpEventQueue();
    phone.energy(1);
    for (var i = 0; i < 3; i++) {
      phone.reading(4, clock.add(Duration(seconds: i)));
    }
    phone.send(<String, Object>{'type': 'lost'});
    await run(r);
    expect(r.heart, isA<HeartOff>());
    await r.stop();
    await expectWhole(figures: true);
    final heart = (await stored()).heart!;
    expect(heart.averageBpm, 4);
    // A total that stopped part way is too low to be one.
    expect(heart.activeKilocalories, isNull);
    expect(phone.calls, isNot(contains('end')));
  });

  test(
    'pause and resume reach the session, and a rest is not averaged',
    () async {
      final r = recorder();
      await r.start();
      await pumpEventQueue();
      await run(r, bpm: 2);
      await r.pause();
      for (var i = 0; i < 20; i++) {
        phone.reading(200, clock);
      }
      await pumpEventQueue();
      await r.resume();
      await r.stop();
      expect(phone.calls, <String>['start', 'pause', 'resume', 'end']);
      expect((await stored()).heart!.splitBpm, <int, int>{1: 2, 2: 2});
    },
  );

  test('a discarded run discards the workout and leaves nothing', () async {
    final r = recorder();
    await r.start();
    await pumpEventQueue();
    await run(r);
    await r.discard();
    await pumpEventQueue();
    expect(phone.calls, <String>['start', 'discard']);
    expect(await db.runById('run-1'), isNull);
    expect(r.heart, isA<HeartOff>());
  });

  test('a run that location refused starts no workout', () async {
    sky.refuses = const LocationUnavailable(
      LocationUnavailableReason.permissionDenied,
    );
    final r = recorder();
    await r.start();
    await pumpEventQueue();
    // Only told to let go of what the count-in warmed up.
    expect(phone.calls, <String>['discard']);

    // Allowed, and started again on the same recorder.
    sky.refuses = null;
    await r.start();
    await pumpEventQueue();
    expect(phone.calls.last, 'start');
    await run(r);
    await r.stop();
    await expectWhole(figures: true);
  });

  group('the app was closed mid-run', () {
    test('the run is recovered and the leftover session ended', () async {
      final r = recorder();
      await r.start();
      await pumpEventQueue();
      await run(r);
      // The process dies here. What main() does at the next launch:
      await recoverInterruptedRun(db);
      await endLeftoverWorkout(runWorkoutChannel);
      expect(phone.calls, <String>['start', 'endLeftover']);
      await expectWhole();
    });

    test('and nothing about ending it can throw', () async {
      phone.answers['endLeftover'] = () => throw MissingPluginException();
      await endLeftoverWorkout(runWorkoutChannel);
    });
  });
}
