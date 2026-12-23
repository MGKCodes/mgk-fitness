/// **Recording a run, in the look of 2.0.0** (package S3): the start screen,
/// the count-in, every state of the running screen, and the run being saved.
///
/// Takes the place of `board.dart`'s `00-*` to `27-*` and of `run-start`,
/// `run-start-race` and `run-count`, which are still drawn for the board. Main
/// states are drawn on the narrowest and widest phone, with large text, and on
/// its side too.
///
/// There are no street tiles in any of them: the test framework refuses every
/// network image. The route and the runner's dot are real.
///
/// Regenerate with:
///
///     flutter test test/plates/running_f.dart
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:mgk_run/src/features/coaching/domain/session_effort.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/health/domain/run_heart.dart';
import 'package:mgk_run/src/features/recording/domain/run_point.dart';
import 'package:mgk_run/src/features/recording/domain/run_recorder.dart';
import 'package:mgk_run/src/features/recording/presentation/recording_screen.dart';
import 'package:mgk_run/src/features/recording/presentation/route_map.dart';
import 'package:mgk_run/src/features/recording/presentation/run_start_screen.dart';
import 'package:mgk_units/mgk_units.dart';

import '../recording/support/live_run.dart';
import '../support/fake_speaker.dart';
import 'arrival_f.dart' show kSideways, notchAtBothSides;
import 'plate.dart';

const List<(String, Size, double)> _sizes = <(String, Size, double)>[
  ('', kPhone, 1),
  ('-320', kSmallPhone, 1),
  ('-320-large', kSmallPhone, 1.5),
  ('-large', kPhone, 1.5),
  ('-430', kMaxPhone, 1),
  ('-sideways', kSideways, 1),
];

const double _half = 21097.5;

typedef _Drive = Future<void> Function(WidgetTester tester, LiveRun run);

void main() {
  /// Draws [name] at the ordinary size, or at all six when it is a main state.
  void shot(
    String name,
    Widget Function() screen, {
    Future<void> Function(WidgetTester tester)? drive,
    bool everySize = false,
    Future<void> Function()? after,
  }) {
    for (final (String suffix, Size size, double text)
        in everySize ? _sizes : _sizes.take(1)) {
      testWidgets('$name$suffix', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = text;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await plate(
          tester,
          'running-f-$name$suffix',
          screen(),
          size: size,
          drive: (tester) async {
            if (size == kSideways) {
              notchAtBothSides(tester);
              await tester.pump();
            }
            await drive?.call(tester);
            // Whatever is fading has faded.
            await tester.pump(const Duration(milliseconds: 15));
          },
        );
        await after?.call();
        await tester.pump();
      });
    }
  }

  /// A plate of the running screen itself.
  void running(
    String name,
    _Drive drive, {
    PlannedSession? session,
    double? race,
    bool paced = true,
    UnitSystem unit = UnitSystem.metric,
    LiveRun Function()? as,
    bool everySize = false,
    bool cues = false,
  }) {
    late LiveRun run;
    shot(
      name,
      () => RecordingScreen(
        recorder: run = (as ?? LiveRun.new)(),
        plannedSession: session,
        raceMeters: race,
        paces: paced ? livePaces : null,
        unit: unit,
        speaker: FakeSpeaker(),
        spokenCues: cues,
        onSpokenCues: (_) {},
        onCancel: () {},
      ),
      drive: (tester) => drive(tester, run),
      everySize: everySize,
      after: () async {
        run.saving?.complete();
        run.saving = null;
        await run.stop();
      },
    );
  }

  _Drive ranFor(Duration time, {int? bpm}) => (tester, run) async {
    if (bpm != null) run.beat(HeartReading(bpm));
    await run.run(tester, time);
  };

  final PlannedSession easy = liveSession(SessionKind.easy, 5000);
  final PlannedSession threshold = liveSession(SessionKind.threshold, 8000);
  LiveRun atRepPace() => LiveRun(
    pace: Duration(
      seconds: bandFor(
        SessionKind.threshold,
        livePaces,
      )!.middle.secondsPerKilometer.round(),
    ),
  );
  LiveRun atEasyPace() => LiveRun(
    pace: Duration(seconds: livePaces.easy.secondsPerKilometer.round() + 8),
  );

  // --- Before the run --------------------------------------------------------

  StartFix fix(double accuracy) => StartFix.at(
    RunPoint(
      latitude: 53.8008,
      longitude: -1.5491,
      accuracyMeters: accuracy,
      timestamp: DateTime(2026, 12, 23, 7),
    ),
  );

  Widget start({
    PlannedSession? session,
    double? race,
    StartFix? at,
    bool racing = true,
    bool somewhere = true,
    Future<void>? asking,
    bool cues = false,
  }) => RunStartScreen(
    onStart: () {},
    onCancel: () {},
    plannedSession: session,
    paces: livePaces,
    focus: somewhere ? const LatLng(53.8008, -1.5491) : null,
    locate: () async => at ?? fix(6),
    initialRaceMeters: race,
    onRaceChanged: racing ? (_) {} : null,
    countInAfter: asking,
    spokenCues: cues,
    onSpokenCues: (_) {},
  );

  Future<void> found(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  shot(
    'start-reps',
    () => start(session: threshold),
    drive: found,
    everySize: true,
  );
  shot('start-easy', () => start(session: easy), drive: found);
  shot(
    'start-cues-on',
    () => start(session: easy, cues: true),
    drive: found,
    everySize: true,
  );
  shot(
    'start-no-steps',
    () => start(
      session: const PlannedSession(
        weekday: DateTime.monday,
        kind: SessionKind.easy,
        distanceMeters: 6000,
      ),
    ),
    drive: found,
  );
  shot('start-free', start, drive: found, everySize: true);
  shot('start-race', () => start(race: _half), drive: found, everySize: true);
  shot('start-gps-weak', () => start(at: fix(35)), drive: found);
  shot(
    'start-finding',
    () => start(at: const StartFix.searching(), somewhere: false),
    drive: found,
  );
  shot(
    'start-not-allowed',
    () => start(at: const StartFix.notAllowed(), somewhere: false),
    drive: found,
  );
  shot(
    'start-panned',
    () => start(cues: true),
    drive: (tester) async {
      await found(tester);
      tester.widget<RouteMap>(find.byType(RouteMap)).onUserPan!();
      await tester.pump();
    },
    everySize: true,
  );
  shot(
    'start-waiting-for-health',
    () => start(session: easy, asking: Completer<void>().future),
    drive: (tester) async {
      await found(tester);
      await tester.tap(find.text('Start'));
      await tester.pump(const Duration(milliseconds: 700));
    },
  );
  shot(
    'count-in',
    () => start(session: threshold),
    drive: (tester) async {
      await found(tester);
      await tester.tap(find.text('Start'));
      await tester.pump(const Duration(milliseconds: 300));
    },
    everySize: true,
  );

  // --- A session of reps -----------------------------------------------------

  running(
    'warm-up',
    ranFor(const Duration(minutes: 1), bpm: 118),
    session: threshold,
    as: atEasyPace,
  );
  running(
    'rep',
    ranFor(const Duration(minutes: 24, seconds: 27), bpm: 168),
    session: threshold,
    as: atRepPace,
    everySize: true,
  );
  running(
    'rep-no-heart',
    ranFor(const Duration(minutes: 24, seconds: 27)),
    session: threshold,
    as: atRepPace,
  );
  running(
    'jog',
    ranFor(const Duration(minutes: 15, seconds: 54), bpm: 151),
    session: threshold,
    as: atRepPace,
    everySize: true,
  );
  running(
    'rep-skipped-to',
    (tester, run) async {
      run.beat(const HeartReading(151));
      await run.run(tester, const Duration(minutes: 15, seconds: 54));
      await tester.tap(find.text('Skip jog'));
      await run.run(tester, const Duration(seconds: 1));
    },
    session: threshold,
    as: atRepPace,
    everySize: true,
  );
  running(
    'cool-down',
    ranFor(const Duration(minutes: 37), bpm: 139),
    session: threshold,
    as: atRepPace,
  );
  running(
    'main-block',
    ranFor(const Duration(minutes: 20), bpm: 156),
    session: liveSession(SessionKind.marathonPace, 10000),
  );
  running(
    'rep-too-slow',
    ranFor(const Duration(minutes: 28), bpm: 160),
    session: threshold,
    as: () => LiveRun(pace: const Duration(minutes: 5, seconds: 50)),
  );
  running(
    'rep-too-fast',
    ranFor(const Duration(minutes: 22), bpm: 177),
    session: threshold,
    as: () => LiveRun(pace: const Duration(minutes: 4, seconds: 20)),
  );
  running(
    'rep-no-paces',
    ranFor(const Duration(minutes: 24, seconds: 27), bpm: 168),
    session: liveSession(SessionKind.threshold, 8000, paced: false),
    paced: false,
    as: atRepPace,
  );
  running(
    'rep-miles',
    ranFor(const Duration(minutes: 24, seconds: 27), bpm: 168),
    session: threshold,
    unit: UnitSystem.imperial,
    as: atRepPace,
  );

  // --- One steady run --------------------------------------------------------

  running(
    'easy-early',
    ranFor(const Duration(seconds: 45)),
    session: easy,
    as: atEasyPace,
  );
  running(
    'easy',
    ranFor(const Duration(minutes: 9), bpm: 141),
    session: easy,
    as: atEasyPace,
    everySize: true,
  );
  running(
    'easy-too-fast',
    ranFor(const Duration(minutes: 9), bpm: 163),
    session: easy,
    as: () => LiveRun(pace: const Duration(minutes: 5)),
  );
  running(
    'easy-past',
    ranFor(const Duration(minutes: 36), bpm: 146),
    session: easy,
    as: atEasyPace,
  );

  // --- No session, and a race ------------------------------------------------

  running('free-early', ranFor(const Duration(seconds: 18)));
  running('free', ranFor(const Duration(minutes: 14)), everySize: true);
  running('free-heart', ranFor(const Duration(minutes: 14), bpm: 152));
  running(
    'race-early',
    ranFor(const Duration(seconds: 45), bpm: 150),
    race: _half,
  );
  running(
    'race',
    ranFor(const Duration(minutes: 31), bpm: 171),
    race: _half,
    everySize: true,
  );

  // --- Heart rate ------------------------------------------------------------

  running(
    'heart-waiting',
    (tester, run) async {
      run.beat(const HeartWaiting());
      await run.run(tester, const Duration(minutes: 9));
    },
    session: easy,
    as: atEasyPace,
  );
  running(
    'heart-lost',
    (tester, run) async {
      run.beat(const HeartReading(148));
      await run.run(tester, const Duration(minutes: 8));
      run.beat(const HeartLost());
      await run.run(tester, const Duration(minutes: 1));
    },
    session: easy,
    as: atEasyPace,
  );

  // --- GPS -------------------------------------------------------------------

  running(
    'acquiring',
    (tester, run) async => tester.pump(const Duration(milliseconds: 100)),
    session: easy,
    as: () => LiveRun(acquireAfter: const Duration(minutes: 5)),
    everySize: true,
  );
  running(
    'signal-lost',
    (tester, run) async {
      run.beat(const HeartReading(141));
      await run.run(tester, const Duration(minutes: 9));
      await run.silence(tester, const Duration(seconds: 40));
    },
    session: easy,
    as: () => LiveRun(lasting: const Duration(minutes: 9)),
  );
  running('free-signal-lost', (tester, run) async {
    await run.run(tester, const Duration(minutes: 9));
    await run.silence(tester, const Duration(seconds: 40));
  }, as: () => LiveRun(lasting: const Duration(minutes: 9)));

  // --- Paused and finishing --------------------------------------------------

  Future<void> paused(WidgetTester tester, LiveRun run) async {
    run.beat(const HeartReading(141));
    await run.run(tester, const Duration(minutes: 9));
    await tester.tap(find.text('Pause'));
    await tester.pump(const Duration(milliseconds: 300));
  }

  running('paused', paused, session: easy, as: atEasyPace, everySize: true);
  running(
    'saving',
    (tester, run) async {
      await paused(tester, run);
      run.saving = Completer<void>();
      await tester.tap(find.text('Finish'));
      run.beat(const HeartOff());
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 450));
    },
    session: easy,
    as: atEasyPace,
    everySize: true,
  );
  running(
    'discard',
    (tester, run) async {
      await run.run(tester, const Duration(minutes: 9));
      await tester.tap(find.byTooltip('Cancel run'));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump(const Duration(milliseconds: 300));
    },
    session: easy,
    as: atEasyPace,
    everySize: true,
  );

  // --- The panel -------------------------------------------------------------

  /// Scrolls the opened panel to [label], or what is right of the figure when
  /// the phone is on its side.
  Future<void> bring(WidgetTester tester, String label) async {
    final Finder it = find.text(label, skipOffstage: false);
    // On a small phone with large text it can be off the top, and not built.
    for (int i = 0; i < 9 && it.evaluate().isEmpty; i++) {
      await tester.dragFrom(const Offset(160, 350), const Offset(0, 120));
      await tester.pump(const Duration(milliseconds: 400));
    }
    await Scrollable.ensureVisible(tester.element(it), alignment: 0.4);
    await tester.pump();
  }

  running('panel-down', (tester, run) async {
    await run.run(tester, const Duration(minutes: 14));
    await tester.drag(find.text('Distance'), const Offset(0, 320));
    await run.run(tester, const Duration(seconds: 90));
  });
  running(
    'panel-open-reps',
    (tester, run) async {
      await run.run(tester, const Duration(minutes: 12));
      await tester.drag(find.text('Pace /km'), const Offset(0, -420));
      await run.run(tester, const Duration(seconds: 9));
      // Skip is at the foot, so Lap is on the panel.
      await bring(tester, 'Lap');
      await tester.tap(find.text('Lap'));
      await run.run(tester, const Duration(minutes: 9));
      await run.run(tester, const Duration(seconds: 90));
      await bring(tester, 'Lap');
    },
    session: threshold,
    as: atRepPace,
    everySize: true,
  );
  running(
    'panel-open-paused',
    (tester, run) async {
      await paused(tester, run);
      await tester.dragFrom(
        tester.getCenter(find.text('Resume')) - const Offset(0, 120),
        const Offset(0, -400),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await bring(tester, 'Cues on');
    },
    session: easy,
    as: atEasyPace,
    cues: true,
    everySize: true,
  );
  running('panel-open-laps', (tester, run) async {
    await run.run(tester, const Duration(minutes: 7));
    await tester.tap(find.text('Lap'));
    await run.run(tester, const Duration(minutes: 7));
    await tester.tap(find.text('Lap'));
    await run.run(tester, const Duration(minutes: 2));
    await tester.drag(find.text('Distance'), const Offset(0, -420));
    await run.run(tester, const Duration(seconds: 90));
  });
  running(
    'miles-panel-open',
    (tester, run) async {
      await run.run(tester, const Duration(minutes: 10));
      await tester.tap(find.text('Lap'));
      await run.run(tester, const Duration(minutes: 11));
      await tester.drag(find.text('Distance'), const Offset(0, -420));
      await run.run(tester, const Duration(seconds: 90));
    },
    unit: UnitSystem.imperial,
    everySize: true,
  );
  running('panned', (tester, run) async {
    await run.run(tester, const Duration(minutes: 14));
    tester.widget<RouteMap>(find.byType(RouteMap)).onUserPan!();
    await run.run(tester, const Duration(seconds: 9));
  });

  // --- What stops a run ------------------------------------------------------

  for (final (String name, RecorderProblem problem, bool everySize)
      in <(String, RecorderProblem, bool)>[
        ('refused', RecorderProblem.permissionDenied, false),
        ('refused-for-good', RecorderProblem.permissionDeniedForever, true),
        ('location-off', RecorderProblem.locationServicesOff, true),
        ('approximate', RecorderProblem.reducedAccuracy, false),
        ('failed', RecorderProblem.locationFailed, false),
      ]) {
    running(
      'problem-$name',
      (tester, run) async => tester.pump(const Duration(milliseconds: 100)),
      session: easy,
      as: () => LiveRun(failsWith: problem),
      everySize: everySize,
    );
  }
}
