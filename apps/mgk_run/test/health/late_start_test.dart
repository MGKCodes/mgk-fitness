import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_health/mgk_health.dart';
import 'package:mgk_run/src/features/health/data/run_health.dart';
import 'package:mgk_run/src/features/health/domain/run_health_metrics.dart';
import 'package:mgk_run/src/features/history/data/run_backup.dart';
import 'package:mgk_run/src/features/recording/data/location_source.dart';
import 'package:mgk_run/src/features/recording/data/recording_run_recorder.dart';
import 'package:mgk_run/src/features/recording/domain/run_point.dart';

import '../support/fake_workout_phone.dart';

class _SlowSky implements LocationSource {
  final started = Completer<void>();
  final _fixes = StreamController<RunPoint>.broadcast();
  @override
  Stream<RunPoint> get fixes => _fixes.stream;
  @override
  Future<void> start() => started.future;
  @override
  Future<void> stop() async {}
}

class _SlowSteps implements RunHealthSource {
  final asked = Completer<void>();
  final answer = Completer<RunHealthMetrics>();
  @override
  Future<RunHealthMetrics> forInterval({
    required DateTime start,
    required DateTime end,
  }) {
    asked.complete();
    return answer.future;
  }
}

/// A server that has not answered about the run being thrown away.
class _SlowServer implements RunBackup {
  final asked = Completer<void>();
  final answer = Completer<void>();
  @override
  Future<void> deleteRun(String runId) {
    asked.complete();
    return answer.future;
  }

  @override
  Future<bool> pushRun(String runId) async => true;
  @override
  Future<void> pushTrace(String runId) async {}
  @override
  Future<int> backfill() async => 0;
}

/// A workout started once a run is ending has nothing to end it until the next
/// launch. Location can answer that late: the runner gave up on its prompt.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'location answers while Finish is saving: no workout is left running',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final phone = FakeWorkoutPhone();
      final sky = _SlowSky();
      final steps = _SlowSteps();
      final r = RecordingRunRecorder(
        source: sky,
        db: db,
        health: steps,
        workout: ChannelWorkout(channel: runWorkoutChannel),
        newId: () => 'run-1',
      );
      final starting = r.start();
      await pumpEventQueue();
      await r.pause();
      final stopping = r.stop();
      await steps.asked.future;
      sky.started.complete();
      await starting;
      await pumpEventQueue();
      steps.answer.complete(RunHealthMetrics.none);
      await stopping;
      await pumpEventQueue();
      expect(phone.calls, isNot(contains('start')));
    },
  );

  test('or while a discard waits on the server', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final phone = FakeWorkoutPhone();
    final sky = _SlowSky();
    final server = _SlowServer();
    final r = RecordingRunRecorder(
      source: sky,
      db: db,
      backup: server,
      workout: ChannelWorkout(channel: runWorkoutChannel),
      newId: () => 'run-1',
    );
    final starting = r.start();
    await pumpEventQueue();
    final discarding = r.discard();
    await server.asked.future;
    sky.started.complete();
    await starting;
    server.answer.complete();
    await discarding;
    await pumpEventQueue();
    expect(phone.calls, <String>['discard']);
  });
}
