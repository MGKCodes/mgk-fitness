import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_run_recorder.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/recording/domain/run_recorder.dart';
import 'package:mgk_run/src/features/recording/presentation/recording_readout.dart';
import 'package:mgk_run/src/features/recording/presentation/recording_screen.dart';
import 'package:mgk_run/src/features/recording/presentation/running_pieces.dart';
import 'package:mgk_units/mgk_units.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// A phone, not Flutter's default 800x600 surface — see recording_screen_test.
const Size kPhone = Size(393, 852);

/// Counts how many times the screen asked the recorder to start.
class _CountingRecorder extends FakeRunRecorder {
  _CountingRecorder(RecorderProblem problem) : super(failsWith: problem);

  int starts = 0;
  int discards = 0;

  @override
  Future<void> start() async {
    starts++;
    await super.start();
  }

  @override
  Future<void> discard() async {
    discards++;
    await super.discard();
  }
}

/// The five ways recording can fail, and what each one offers to do about it.
///
/// `RecorderProblem` distinguishes two refusals on purpose — one "can be asked
/// for again", the other says "re-asking does nothing, Settings only" — and the
/// panel used to collapse them, sending both to `openAppSettings`. For the
/// re-askable one that is the wrong remedy and much the worse path: leave the
/// app, find Run in a list, find Location, change it, come back, start the run
/// again, against one tap that re-shows the prompt just dismissed.
void main() {
  var left = 0;
  setUp(() => left = 0);

  Future<_CountingRecorder> pumpProblem(
    WidgetTester tester,
    RecorderProblem problem,
  ) async {
    await tester.binding.setSurfaceSize(kPhone);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final _CountingRecorder recorder = _CountingRecorder(problem);
    // A fresh screen each time: a loop over problems would otherwise hand a
    // new recorder to the state still listening to the last one.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: RecordingScreen(
          recorder: recorder,
          // A planned session, so the band would exist if nothing had gone
          // wrong — otherwise "no band" would pass for the wrong reason.
          plannedSession: const PlannedSession(
            weekday: DateTime.monday,
            kind: SessionKind.easy,
            distanceMeters: 5000,
          ),
          paces: TrainingPaces.fromRace(
            Distance.meters(5000),
            const Duration(minutes: 24, seconds: 30),
          ),
          onCancel: () => left++,
        ),
      ),
    );
    await tester.pump();
    return recorder;
  }

  testWidgets('a refusal that can be asked again offers to ask again', (
    WidgetTester tester,
  ) async {
    final _CountingRecorder recorder = await pumpProblem(
      tester,
      RecorderProblem.permissionDenied,
    );

    expect(find.text('Continue'), findsOneWidget);
    expect(
      find.text('Open Settings'),
      findsNothing,
      reason: 'Settings is the long way round when the prompt still works',
    );

    final int before = recorder.starts;
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(recorder.starts, before + 1);

    await recorder.stop();
  });

  testWidgets('a permanent refusal offers Settings, because asking will not '
      'work', (WidgetTester tester) async {
    final _CountingRecorder recorder = await pumpProblem(
      tester,
      RecorderProblem.permissionDeniedForever,
    );

    expect(find.text('Open Settings'), findsOneWidget);
    expect(find.text('Continue'), findsNothing);

    await recorder.stop();
  });

  testWidgets(
    // EDGE-16: approximate location (iOS Precise Location off, or the
    // Android equivalent) is granted permission, so there is no in-app
    // prompt that could fix it — Settings is the only remedy, the same as
    // a permanent permission refusal.
    'reduced accuracy offers Settings too, and names Precise Location',
    (WidgetTester tester) async {
      final _CountingRecorder recorder = await pumpProblem(
        tester,
        RecorderProblem.reducedAccuracy,
      );

      expect(find.text('Open Settings'), findsOneWidget);
      expect(find.text('Allow location'), findsNothing);
      expect(find.textContaining('Precise Location'), findsOneWidget);

      await recorder.stop();
    },
  );

  testWidgets('a device-wide switch offers no button at all, and says where '
      'to go', (WidgetTester tester) async {
    final _CountingRecorder recorder = await pumpProblem(
      tester,
      RecorderProblem.locationServicesOff,
    );

    // Neither button can reach it: openAppSettings lands on Run's own page,
    // which does not hold the device's Location Services switch.
    expect(find.text('Open Settings'), findsNothing);
    expect(find.text('Continue'), findsNothing);
    expect(find.textContaining('Location Services are off'), findsOneWidget);

    await recorder.stop();
  });

  testWidgets('a source that simply failed offers nothing, and says it usually '
      'clears', (WidgetTester tester) async {
    final _CountingRecorder recorder = await pumpProblem(
      tester,
      RecorderProblem.locationFailed,
    );

    expect(find.text('Open Settings'), findsNothing);
    expect(find.text('Continue'), findsNothing);
    expect(find.textContaining('clears on its own'), findsOneWidget);

    await recorder.stop();
  });

  testWidgets('the coach says nothing while there is nothing to say it about', (
    WidgetTester tester,
  ) async {
    final _CountingRecorder recorder = await pumpProblem(
      tester,
      RecorderProblem.permissionDenied,
    );

    // The panel has just said nothing is being tracked. A pace rail underneath
    // it is a second, contradictory answer to the same question — and
    // "Finding your pace" claims to be looking for a pace on a run that never
    // started.
    expect(find.textContaining('Finding your pace'), findsNothing);
    expect(find.textContaining('No faster than'), findsNothing);
    expect(find.byType(PaceBandMeter), findsNothing);
    // The message itself is still there, and so is the way out.
    expect(find.textContaining('Nothing is being tracked'), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);

    await recorder.stop();
  });

  testWidgets('every problem state keeps a way out reachable', (
    WidgetTester tester,
  ) async {
    for (final RecorderProblem problem in RecorderProblem.values) {
      final _CountingRecorder recorder = await pumpProblem(tester, problem);

      // A runner who cannot record still has to be able to leave the screen.
      final Rect close = tester.getRect(find.text('Close'));
      expect(
        (Offset.zero & kPhone).contains(close.center),
        isTrue,
        reason: 'Close is off-screen on $problem',
      );
      expect(tester.takeException(), isNull);

      await recorder.stop();
    }
  });

  // Board R16 to R19 and R28: Resume and Finish under a problem that stopped
  // the run before it began. Resume resumed nothing, and Finish finished a run
  // with nothing in it.
  testWidgets('a run that never started offers no Resume and no Finish', (
    WidgetTester tester,
  ) async {
    for (final RecorderProblem problem in RecorderProblem.values) {
      final _CountingRecorder recorder = await pumpProblem(tester, problem);

      expect(find.text('Resume'), findsNothing, reason: '$problem');
      expect(find.text('Finish'), findsNothing, reason: '$problem');
      expect(find.text('Pause'), findsNothing, reason: '$problem');
      expect(find.text('Close'), findsOneWidget, reason: '$problem');

      await recorder.stop();
    }
  });

  // Board R16 to R19 and R28, the second half: the panel still carried the
  // session, its effort brief and "TO GO 5.00", on a run that never began.
  testWidgets('and carries no session: no brief, no TO GO, no target', (
    WidgetTester tester,
  ) async {
    for (final RecorderProblem problem in RecorderProblem.values) {
      final _CountingRecorder recorder = await pumpProblem(tester, problem);

      expect(find.textContaining('To go'), findsNothing, reason: '$problem');
      expect(
        find.byWidgetPredicate(
          (w) => w.runtimeType.toString() == '_EffortBrief',
        ),
        findsNothing,
        reason: '$problem',
      );
      expect(
        find.byType(TargetBand, skipOffstage: false),
        findsNothing,
        reason: '$problem',
      );
      // Nor a figure. This asked for a `0.00`, as the one true thing about a
      // run with nothing in it. Under the reason it was the largest thing on
      // the screen, and it says that something is being measured.
      expect(find.text('0.00'), findsNothing, reason: '$problem');
      expect(find.text('0:00'), findsNothing, reason: '$problem');
      expect(find.byType(LeadingFigure), findsNothing, reason: '$problem');
      expect(find.byType(PeekFigures), findsNothing, reason: '$problem');

      await recorder.stop();
    }
  });

  testWidgets('and leaving it asks nothing and keeps nothing', (
    WidgetTester tester,
  ) async {
    final _CountingRecorder recorder = await pumpProblem(
      tester,
      RecorderProblem.permissionDeniedForever,
    );

    await tester.tap(find.text('Close'));
    await tester.pump();

    // No "Discard this run? Your progress won't be saved.": there is none.
    expect(find.text('Discard this run?'), findsNothing);
    expect(recorder.discards, 1);
    expect(left, 1);
  });

  testWidgets('the close control in the corner does the same', (
    WidgetTester tester,
  ) async {
    final _CountingRecorder recorder = await pumpProblem(
      tester,
      RecorderProblem.locationServicesOff,
    );

    await tester.tap(find.byTooltip('Cancel run'));
    await tester.pump();

    expect(find.text('Discard this run?'), findsNothing);
    expect(recorder.discards, 1);
    expect(left, 1);
  });
}
