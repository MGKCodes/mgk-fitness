import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/health/domain/run_heart.dart';
import 'package:mgk_run/src/features/recording/domain/run_point.dart';
import 'package:mgk_run/src/features/recording/domain/run_recorder.dart';
import 'package:mgk_run/src/features/recording/presentation/recording_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// Finishing (screen board R29): while the run is saved, Finish shows that it
/// is working and neither button can be pressed. The ring used to be drawn in a
/// colour picked for another fill, dark on grey.
void main() {
  testWidgets('Finish shows a ring that can be seen, and nothing presses', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final recorder = _HeldStop();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: RecordingScreen(recorder: recorder, onCancel: () {}),
      ),
    );
    await recorder.start();
    await tester.pump();
    await recorder.pause();
    await tester.pump();

    final Finder finish = find.byWidgetPredicate(
      (w) => w is PillButton && w.label == 'Finish',
    );
    final Rect before = tester.getRect(finish);
    await tester.tap(find.text('Finish'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    final Finder ring = find.descendant(
      of: finish,
      matching: find.byType(CircularProgressIndicator),
    );
    expect(ring, findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.widget<CircularProgressIndicator>(ring).color,
      tester.widget<PillButton>(finish).kind.ink,
      reason: 'drawn in what the label is drawn in',
    );
    expect(tester.getRect(finish), before, reason: 'the button keeps its size');
    expect(find.text('Saving your run'), findsOneWidget);
    expect(
      tester
          .widget<PillButton>(find.widgetWithText(PillButton, 'Resume'))
          .onPressed,
      isNull,
    );
    expect(tester.widget<PillButton>(finish).busy, isTrue);

    recorder.saved.complete();
    await tester.pump();
  });
}

/// Pauses, and holds Finish's save open so the spinners stay on screen.
class _HeldStop implements RunRecorder {
  final Completer<void> saved = Completer<void>();
  RecorderStatus _status = RecorderStatus.idle;
  final _points = StreamController<RunPoint>.broadcast();
  final _statuses = StreamController<RecorderStatus>.broadcast();
  final _problems = StreamController<RecorderProblem?>.broadcast();

  void _set(RecorderStatus s) {
    _status = s;
    _statuses.add(s);
  }

  @override
  Stream<RunPoint> get points => _points.stream;
  @override
  Stream<RecorderStatus> get statusChanges => _statuses.stream;
  @override
  RecorderStatus get status => _status;
  @override
  RecorderProblem? get problem => null;
  @override
  Stream<RecorderProblem?> get problems => _problems.stream;
  @override
  RunPoint? get lastFix => null;
  @override
  Duration? get sinceLastFix => null;
  @override
  LiveHeart get heart => const HeartOff();
  @override
  Stream<LiveHeart> get heartChanges => const Stream<LiveHeart>.empty();
  @override
  Duration get elapsed => const Duration(minutes: 12);
  @override
  Future<void> start() async => _set(RecorderStatus.recording);
  @override
  Future<void> pause() async => _set(RecorderStatus.paused);
  @override
  Future<void> resume() async => _set(RecorderStatus.recording);
  @override
  Future<void> stop() async {
    await saved.future;
    _set(RecorderStatus.stopped);
  }

  @override
  Future<void> discard() async {}
}
