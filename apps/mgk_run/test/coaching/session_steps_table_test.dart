import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/session_effort.dart';
import 'package:mgk_run/src/features/coaching/domain/session_steps.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/session_steps_table.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

/// A session's steps, as every screen that shows them draws them.
void main() {
  final TrainingPaces paces = pacesFor(
    const RunnerProfile(
      currentWeeklyMeters: 40000,
      longestRecentMeters: 18000,
      daysPerWeek: 5,
      availableWeekdays: <int>{1, 2, 3, 4, 5, 6, 7},
      timeTrialDistanceMeters: 5000,
      timeTrialDuration: Duration(minutes: 22),
    ),
  )!;

  PlannedSession session(
    SessionKind kind,
    double meters, {
    bool withPaces = true,
  }) => withDerivedSteps(
    PlannedSession(weekday: 4, kind: kind, distanceMeters: meters),
    withPaces ? paces : null,
  );

  Future<void> pump(
    WidgetTester tester,
    PlannedSession session, {
    UnitSystem unit = UnitSystem.metric,
    double width = 345,
    double textScale = 1,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: width,
              child: SessionStepsTable(session: session, unit: unit),
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('reps: warm-up, the reps at their own range, jog, cool-down', (
    tester,
  ) async {
    final threshold = session(SessionKind.threshold, 8000);
    await pump(tester, threshold);

    expect(find.text('Warm up'), findsOneWidget);
    expect(find.text('4 \u00D7 1 km'), findsOneWidget);
    expect(find.text('4 km'), findsOneWidget);
    expect(find.text('Jog after each'), findsOneWidget);
    expect(find.text('90 seconds'), findsOneWidget);
    expect(find.text('6 min'), findsOneWidget, reason: 'four jogs of 90 s');
    expect(find.text('Cool down'), findsOneWidget);

    // One range, and it is the rep's, not the session's wider zone.
    final PaceBand rep = repeatIn(threshold)!.work.pace!;
    expect(rep, isNot(bandFor(SessionKind.threshold, paces)));
    expect(find.text(formatPaceRange(rep, UnitSystem.metric)), findsOneWidget);
    expect(find.textContaining(RegExp(r'\d:\d\d')), findsOneWidget);
    expect(find.text('easy'), findsNWidgets(2));
  });

  testWidgets('a time trial says to warm up first, and shows one range', (
    tester,
  ) async {
    await pump(tester, session(SessionKind.timeTrial, 5000));
    expect(
      find.text('Warm up first. It is not part of the 5 km.'),
      findsOneWidget,
    );
    expect(find.text('The whole run'), findsOneWidget);
    expect(find.textContaining(RegExp(r'\d:\d\d')), findsOneWidget);
  });

  testWidgets('a long run is one block, with no warm-up to do first', (
    tester,
  ) async {
    await pump(tester, session(SessionKind.long, 16000));
    expect(find.text('The whole run'), findsOneWidget);
    expect(find.text('16 km'), findsOneWidget);
    expect(find.textContaining('Warm up'), findsNothing);
  });

  testWidgets('a long steady session shares its easy running', (tester) async {
    // 28 km steady: 16.5 km of work and 11.5 km easy, split 6 and 5.5.
    await pump(tester, session(SessionKind.marathonPace, 28000));
    expect(find.text('Main block'), findsOneWidget);
    expect(find.text('16.5 km'), findsOneWidget);
    expect(find.text('6 km'), findsOneWidget);
    expect(find.text('5.5 km'), findsOneWidget);
  });

  testWidgets('without paces it says the effort and invents no range', (
    tester,
  ) async {
    await pump(tester, session(SessionKind.threshold, 8000, withPaces: false));
    expect(find.text('comfortably hard'), findsOneWidget);
    expect(find.textContaining(RegExp(r'\d:\d\d')), findsNothing);
  });

  testWidgets('a session with no steps draws nothing', (tester) async {
    await pump(
      tester,
      const PlannedSession(
        weekday: 4,
        kind: SessionKind.easy,
        distanceMeters: 6000,
      ),
    );
    expect(find.byType(RuledTable), findsNothing);
  });

  testWidgets('a rep row is read out as a sentence with its unit', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final threshold = session(SessionKind.threshold, 8000);
    await pump(tester, threshold);
    final String range = formatPaceRange(
      repeatIn(threshold)!.work.pace!,
      UnitSystem.metric,
    );
    expect(
      find.bySemanticsLabel('4 times 1 km, $range a kilometre, 4 km in all'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('it fits the narrowest phone at twice the text size', (
    tester,
  ) async {
    for (final unit in UnitSystem.values) {
      for (final kind in SessionKind.values) {
        await pump(
          tester,
          session(kind, 12000),
          unit: unit,
          width: 272,
          textScale: 2,
        );
        expect(tester.takeException(), isNull, reason: '$kind in $unit');
      }
    }
  });

  test('step distances are said the way a runner would', () {
    String km(double m) => formatStepDistance(m, UnitSystem.metric);
    String mi(double m) => formatStepDistance(m, UnitSystem.imperial);
    expect(km(400), '400 m');
    expect(km(1000), '1 km');
    expect(km(1500), '1.5 km');
    expect(mi(400), '0.25 mi');
    expect(mi(1000), '0.6 mi');
    expect(mi(2000), '1.2 mi');
  });
}
