import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/health/domain/run_health_metrics.dart';
import 'package:mgk_run/src/features/recording/data/location_source.dart';
import 'package:mgk_run/src/features/recording/data/recording_run_recorder.dart';
import 'package:mgk_run/src/features/recording/domain/run_point.dart';
import 'package:mgk_run/src/features/recording/domain/run_recorder.dart';
import 'package:mgk_run/src/features/recording/presentation/recording_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'live_run.dart';

/// Twelve minutes run through the running screen with the real recorder and a
/// real database, and everything the database then holds of it.
///
/// [whileRunning] is given the screen every two minutes. [build] puts the
/// recorder on it.
Future<List<Object>> recordedRun(
  WidgetTester tester, {
  required RecordingScreen Function(RunRecorder recorder) build,
  Future<void> Function()? whileRunning,
}) async {
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  DateTime now = DateTime(2026, 1, 1, 8);
  final _Sky sky = _Sky();
  final RecordingRunRecorder recorder = RecordingRunRecorder(
    source: sky,
    db: db,
    health: _NoSteps(),
    newId: () => 'run-1',
    now: () => now,
  );

  // Real time as well as frames: the database's futures do not finish on the
  // test's clock.
  Future<T> settled<T>(Future<T> asked) async {
    T? answer;
    bool answered = false;
    asked.then((T value) {
      answer = value;
      answered = true;
    }).ignore();
    for (int i = 0; i < 400 && !answered; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(answered, isTrue);
    return answer as T;
  }

  await tester.pumpWidget(
    MaterialApp(theme: AppTheme.dark, home: build(recorder)),
  );
  await settled(db.runById('run-1'));
  await tester.pump(const Duration(milliseconds: 100));
  expect(recorder.status, RecorderStatus.recording);

  int i = 0;
  for (final RunPoint fix in loopAt(
    const Duration(minutes: 5, seconds: 9),
    const Duration(minutes: 12),
  )) {
    now = fix.timestamp;
    sky.emit(fix);
    await tester.pump(const Duration(milliseconds: 10));
    if (++i % 40 != 0) continue;
    await whileRunning?.call();
    await tester.pump(const Duration(seconds: 6));
    await settled(db.runById('run-1'));
  }
  await settled(recorder.stop());
  final List<Object> kept = <Object>[
    // When the row was made is the machine's clock and not the run's.
    (await settled(db.runById('run-1')))!.toJson()..remove('createdAt'),
    <Object>[
      for (final p in await settled(db.pointsForRun('run-1'))) p.toJson(),
    ],
    <Object>[
      for (final s in await settled(db.splitsForRun('run-1'))) s.toJson(),
    ],
  ];
  expect((kept[1] as List<Object>).length, greaterThan(200));
  await tester.pumpWidget(const SizedBox());
  await settled(db.close());
  return kept;
}

/// The session [recordedRun] is given.
final PlannedSession recordedSession = liveSession(SessionKind.threshold, 8000);

class _Sky implements LocationSource {
  final List<void Function(RunPoint)> _to = <void Function(RunPoint)>[];

  @override
  Stream<RunPoint> get fixes =>
      Stream<RunPoint>.multi((out) => _to.add(out.addSync), isBroadcast: true);
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  void emit(RunPoint point) {
    for (final to in _to) {
      to(point);
    }
  }
}

class _NoSteps implements RunHealthSource {
  @override
  Future<RunHealthMetrics> forInterval({
    required DateTime start,
    required DateTime end,
  }) async => RunHealthMetrics.none;
}
