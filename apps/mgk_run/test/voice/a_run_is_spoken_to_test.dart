import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/session_effort.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/health/domain/run_heart.dart';
import 'package:mgk_run/src/features/recording/domain/run_recorder.dart';
import 'package:mgk_run/src/features/recording/presentation/recording_screen.dart';
import 'package:mgk_run/src/features/voice/domain/cue_words.dart';
import 'package:mgk_run/src/features/voice/domain/run_speaker.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../plates/plate.dart' show loadInter;
import '../recording/support/live_run.dart';
import '../recording/support/recorded_run.dart';
import '../support/fake_speaker.dart';

/// The running screen with a voice: what is said and when, and that nothing the
/// voice does reaches the run.
void main() {
  setUpAll(loadInter);

  final PlannedSession threshold = liveSession(SessionKind.threshold, 8000);
  final Duration repPace = Duration(
    seconds: bandFor(
      SessionKind.threshold,
      livePaces,
    )!.middle.secondsPerKilometer.round(),
  );

  Future<void> open(
    WidgetTester tester,
    RunRecorder run,
    RunSpeaker? phone, {
    PlannedSession? session,
    double? race,
    UnitSystem unit = UnitSystem.metric,
  }) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: RecordingScreen(
          recorder: run,
          speaker: phone,
          plannedSession: session,
          raceMeters: race,
          paces: livePaces,
          unit: unit,
          onCancel: () {},
        ),
      ),
    );
  }

  testWidgets('a session of reps, from the first step to the last', (
    tester,
  ) async {
    final LiveRun run = LiveRun(
      pace: repPace,
      lasting: const Duration(minutes: 60),
    );
    final FakeSpeaker phone = FakeSpeaker();
    await open(tester, run, phone, session: threshold);
    await run.run(tester, const Duration(minutes: 48));
    final List<String> steps = <String>[
      for (final String line in phone.said)
        // Rep pace is too fast for the warm up and the cool down, and says so.
        if (line != CueWords.easeOff) line,
    ];
    expect(steps.first, startsWith('Warm up. Two kilometres.'));
    expect(steps[1], startsWith('Rep one of four. One kilometre. Hold '));
    expect(steps[2], CueWords.nearlyThere(UnitSystem.metric));
    expect(steps[3], 'Jog. Ninety seconds. Very easy.');
    expect(steps[4], CueWords.tenSeconds);
    expect(steps[5], startsWith('Rep two of four.'));
    expect(steps[steps.length - 2], startsWith('Cool down. One kilometre.'));
    expect(steps.last, CueWords.done);
    await run.stop();
  });

  testWidgets('a skip is answered, and so is taking it back', (tester) async {
    final LiveRun run = LiveRun(
      pace: repPace,
      lasting: const Duration(minutes: 1),
    );
    final FakeSpeaker phone = FakeSpeaker()..holding = true;
    await open(tester, run, phone, session: threshold);
    await run.run(tester, const Duration(minutes: 1));
    expect(phone.said, hasLength(1));
    await tester.tap(find.text('Skip'));
    await tester.pump();
    // Over the top of the line about the warm up.
    expect(phone.stops, 1);
    expect(phone.said.last, startsWith('Rep one of four.'));
    await tester.pump(kSkipSettles);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(phone.said.last, 'Back to the warm up.');
    expect(phone.said, hasLength(3));
    await run.stop();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('paused, it says so and then nothing', (tester) async {
    final LiveRun run = LiveRun(pace: const Duration(minutes: 5));
    final FakeSpeaker phone = FakeSpeaker();
    await open(tester, run, phone);
    await run.run(tester, const Duration(minutes: 4));
    expect(phone.said, isEmpty);
    await tester.tap(find.text('Pause'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 30));
    expect(phone.said, <String>[CueWords.paused]);
    await tester.tap(find.text('Resume'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(phone.said, <String>[CueWords.paused, CueWords.resumed]);
    await run.stop();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('once Finish is pressed there is nothing more', (tester) async {
    final LiveRun run = LiveRun(pace: const Duration(minutes: 5));
    final FakeSpeaker phone = FakeSpeaker()..holding = true;
    await open(tester, run, phone);
    await run.run(tester, const Duration(minutes: 5, seconds: 9));
    expect(phone.said, <String>['One kilometre. Five minutes a kilometre.']);
    await tester.tap(find.text('Pause'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(phone.said.last, CueWords.paused);
    run.saving = Completer<void>();
    await tester.tap(find.text('Finish'));
    await tester.pump(const Duration(seconds: 1));
    // Cut off in the middle of "Paused.".
    expect(phone.stops, 2);
    run.saving!.complete();
    await tester.pump(const Duration(seconds: 1));
    expect(phone.said, hasLength(2));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('nothing is said of the heart', (tester) async {
    final LiveRun run = LiveRun(pace: repPace);
    final FakeSpeaker phone = FakeSpeaker();
    await open(tester, run, phone, session: threshold);
    for (int bpm = 120; bpm < 200; bpm += 10) {
      run.beat(HeartReading(bpm));
      await run.run(tester, const Duration(minutes: 3));
    }
    run.beat(const HeartLost());
    await run.run(tester, const Duration(minutes: 1));
    final RegExp words = RegExp('heart|beat|bpm|calor', caseSensitive: false);
    expect(phone.said, isNotEmpty);
    expect(phone.said.where(words.hasMatch), isEmpty);
    await run.stop();
  });

  testWidgets('a runner in miles is told miles', (tester) async {
    final LiveRun run = LiveRun(pace: const Duration(minutes: 5));
    final FakeSpeaker phone = FakeSpeaker();
    await open(tester, run, phone, unit: UnitSystem.imperial);
    await run.run(tester, const Duration(minutes: 9));
    expect(phone.said, hasLength(1));
    expect(phone.said.single, startsWith('One mile. Eight oh '));
    expect(phone.said.single, endsWith(' a mile.'));
    await run.stop();
  });

  for (final (String what, RunSpeaker? phone) in <(String, RunSpeaker?)>[
    ('works', FakeSpeaker()),
    ('throws', _Broken(hangs: false)),
    ('hangs', _Broken(hangs: true)),
  ]) {
    testWidgets('a voice that $what leaves the same run as none', (
      tester,
    ) async {
      Future<List<Object>> record(RunSpeaker? speaker) => recordedRun(
        tester,
        build: (recorder) => RecordingScreen(
          recorder: recorder,
          speaker: speaker,
          plannedSession: recordedSession,
          paces: livePaces,
        ),
      );
      expect(await record(phone), await record(null));
      expect(tester.takeException(), isNull);
      if (phone is FakeSpeaker) expect(phone.said, isNotEmpty);
      if (phone is _Broken) expect(phone.asked, greaterThan(1));
      // Whatever was hanging is given up on.
      await tester.pump(const Duration(seconds: 20));
    });
  }
}

class _Broken implements RunSpeaker {
  _Broken({required this.hangs});
  final bool hangs;
  int asked = 0;

  Future<void> _answer() => hangs
      ? Completer<void>().future
      : Future<void>.error(StateError('no voice'));

  @override
  Future<void> speak(String line) {
    asked++;
    return _answer();
  }

  @override
  Future<void> stop() => _answer();
}
