/// **A finished run and a finished race, in the look of 2.0.0** (package S4).
///
/// Every state at 393, and the main ones on the narrowest and the widest phone,
/// with text at one and a half times, and sideways. `-whole` is the page drawn
/// on a phone taller than any, to read it top to bottom in one picture.
///
/// No tiles are drawn in a test, so the map is a route on a plain ground.
///
/// Regenerate with:
///
///     flutter test test/plates/finished_f.dart
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_history.dart';
import 'package:mgk_run/src/features/coaching/domain/race_day.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_report.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_reportable.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_finish_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/race_result_sheet.dart';
import 'package:mgk_run/src/features/health/domain/run_heart.dart';
import 'package:mgk_run/src/features/recording/domain/run_race.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_run/src/features/coaching/domain/screen_words.dart';
import 'package:mgk_run/src/features/recording/presentation/finished_feel.dart';
import 'package:mgk_run/src/features/recording/presentation/finished_review.dart';
import 'package:mgk_run/src/features/recording/presentation/run_summary_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import 'arrival_f.dart' show kSideways, notchAtBothSides;
import 'finished_runs.dart';
import 'fixture.dart';
import 'longest_words.dart';
import 'plate.dart';

const List<(String, Size, double)> _sizes = <(String, Size, double)>[
  ('', kPhone, 1),
  ('-320', kSmallPhone, 1),
  ('-320-large', kSmallPhone, 1.5),
  ('-large', kPhone, 1.5),
  ('-430', kMaxPhone, 1),
  ('-sideways', kSideways, 1),
];

typedef _Drive = Future<void> Function(WidgetTester tester);

void main() {
  void one(
    String name,
    Widget Function() screen, {
    Size size = kPhone,
    double text = 1,
    _Drive? then,
  }) {
    testWidgets(name, (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await plate(
        tester,
        'finished-f-$name',
        pushed(screen()),
        size: size,
        pixelRatio: 2,
        platform: TargetPlatform.iOS,
        drive: (tester) async {
          if (size == kSideways) notchAtBothSides(tester);
          await rest(tester);
          await then?.call(tester);
          await settle(tester);
        },
      );
    });
  }

  void everySize(String name, Widget Function() screen, {_Drive? then}) {
    for (final (String at, Size size, double text) in _sizes) {
      one('$name$at', screen, size: size, text: text, then: then);
    }
  }

  Widget finished(
    RunSummary run, {
    bool just = true,
    bool coach = true,
    List<RunSummary>? history,
    PlannedSession? planned,
    LabelledPlan? plan,
    UnitSystem unit = UnitSystem.metric,
    Future<RaceSaveOutcome?> Function(RunRace?)? save,
    int? effort,
    bool feelSaves = true,
    ScreenWords? review,
  }) => RunSummaryScreen(
    summary: run,
    unit: unit,
    justFinished: just,
    history: history ?? earlier,
    plannedSession: planned,
    racePlan: plan,
    onDone: just ? () {} : null,
    onEdit: () {},
    onAskCoach: coach ? () {} : null,
    onSaveRace: save ?? (_) async => RaceSaveOutcome.saved,
    feel: RunFeelAnswer(effort: effort, save: (_) async => feelSaves),
    review: review == null ? null : RunReview('', review),
  );

  Future<void> press(WidgetTester tester, String words) async {
    final Finder target = find.text(words);
    await tester.ensureVisible(target);
    await settle(tester);
    await tester.tap(target);
    await rest(tester);
  }

  /// Scrolls [words] to the middle of the page, clear of the bar.
  Future<void> middle(WidgetTester tester, String words) async {
    await Scrollable.ensureVisible(
      tester.element(find.text(words)),
      alignment: 0.5,
    );
    await settle(tester);
  }

  _Drive down(double by) => (tester) async {
    await tester.drag(find.byType(Scrollable).first, Offset(0, -by));
    await settle(tester);
  };

  // --- A run just finished ----------------------------------------------------

  Widget just() => finished(easyRun(heart: measured), planned: eightEasy);
  everySize('just', just);
  everySize('just-figures', just, then: down(330));
  everySize('just-foot', just, then: down(4000));
  one('just-whole', just, size: const Size(393, 1900));
  one(
    'just-splits',
    just,
    size: const Size(393, 2300),
    then: (tester) => press(tester, 'Show all 8 splits'),
  );
  one(
    'just-splits-320-large',
    just,
    size: kSmallPhone,
    text: 1.5,
    then: (tester) => press(tester, 'Show all 8 splits'),
  );

  one(
    'completed',
    () => finished(easyRun(heart: measured, splits: false), planned: eightEasy),
  );
  one(
    'part-done',
    () => finished(easyRun(heart: measured, meters: 5100), planned: eightEasy),
  );
  one(
    'over-done',
    () => finished(
      easyRun(heart: measured, meters: 10900, splits: false),
      planned: eightEasy,
    ),
  );
  one(
    'nothing-to-say',
    () => finished(easyRun(heart: measured, splits: false)),
  );
  one('no-coach', () => finished(easyRun(heart: measured), coach: false));
  one(
    'record',
    () => finished(easyRun(heart: measured, meters: 10900, efforts: true)),
    size: const Size(393, 1100),
  );
  one(
    'recovered',
    () => finished(recovered, just: false),
    size: const Size(393, 1500),
  );
  one('no-route', () => finished(easyRun(heart: measured, route: false)));

  // --- What the coach wrote about it ------------------------------------------

  // `just` is the same run with the app's own words.
  const written = ScreenWords(
    headline: 'The easy one stayed easy',
    text:
        'Your second half came in quicker than your first without you forcing '
        'it, which is what a calm start buys you. Keep the next one as steady.',
  );
  everySize(
    'review',
    () => finished(
      easyRun(heart: measured),
      planned: eightEasy,
      review: written,
    ),
  );
  everySize(
    'review-longest',
    () => finished(
      easyRun(heart: measured),
      planned: eightEasy,
      review: longestReview,
    ),
    then: (tester) => middle(tester, longestHeadline),
  );
  one(
    'review-race',
    () => finished(
      halfMarathon(race: unofficial),
      history: halfBlock,
      plan: halfPlan,
      review: const ScreenWords(
        headline: 'You saved some for the end',
        text:
            'The start was held back and the finish was the better for it. '
            'Take the next few days as easily as you like.',
      ),
    ),
    size: const Size(393, 1100),
  );

  // A long press on it opens the sheet the conversation's replies open, and what
  // was reported says so under it. The note is drawn round the coach's bar.
  everySize(
    'review-report',
    () => finished(
      easyRun(heart: measured),
      planned: eightEasy,
      review: written,
    ),
    then: (tester) async {
      await middle(tester, written.headline!);
      await tester.longPress(find.text(written.headline!));
      await rest(tester);
    },
  );
  one(
    'review-reported',
    () => Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: CoachReportable(
            reply: written.text,
            reporter: _Accepts(),
            child: CoachBar(line: written.text, onTap: () {}),
          ),
        ),
      ),
    ),
    size: kSmallPhone,
    then: (tester) async {
      await tester.longPress(find.text(written.text));
      await rest(tester);
      await press(tester, 'Wrong or misleading');
      await press(tester, 'Send report');
    },
  );

  // --- How it felt ------------------------------------------------------------

  everySize(
    'feel',
    () => finished(easyRun(heart: measured), planned: eightEasy, effort: 8),
    then: (tester) => middle(tester, 'All out'),
  );
  one(
    'feel-not-saved',
    () => finished(easyRun(heart: measured), feelSaves: false),
    then: (tester) async {
      await middle(tester, 'Hard');
      await tester.tap(find.text('Hard'));
    },
  );
  one(
    'feel-race',
    () => finished(
      halfMarathon(race: unofficial),
      history: halfBlock,
      plan: halfPlan,
      effort: 10,
    ),
    size: const Size(393, 1100),
  );
  one('feel-manual', () => finished(manual, effort: 5));
  one(
    'feel-log',
    () => finished(easyRun(heart: measured), just: false, effort: 8),
    size: const Size(393, 1100),
  );
  one(
    'feel-log-320-large',
    () => finished(easyRun(heart: measured), just: false, effort: 10),
    size: kSmallPhone,
    text: 1.5,
    then: (tester) => middle(tester, 'How it felt'),
  );

  // --- What was measured, and what was not ------------------------------------

  one(
    'no-heart',
    () => finished(easyRun(), planned: eightEasy),
    size: const Size(393, 1900),
  );
  one(
    'energy-only',
    () => finished(easyRun(heart: const RunHeart(activeKilocalories: 612))),
    size: const Size(393, 1900),
  );
  one(
    'some-splits',
    () => finished(
      easyRun(
        heart: const RunHeart(
          averageBpm: 151,
          maximumBpm: 171,
          activeKilocalories: 612,
          splitBpm: <int, int>{1: 138, 2: 146, 6: 156},
        ),
      ),
    ),
    size: const Size(393, 2300),
    then: (tester) => press(tester, 'Show all 8 splits'),
  );
  one(
    'nothing-but-the-run',
    () => finished(easyRun(phoneFigures: false, splits: false, route: false)),
  );

  // --- Out of the log ---------------------------------------------------------

  // The run of the finish, opened later: named for the session it was there too.
  one(
    'log',
    () => finished(easyRun(heart: measured), just: false, planned: eightEasy),
  );
  one(
    'log-miles',
    () => finished(
      asRecorded(easyRun(heart: measured), 3),
      just: false,
      unit: UnitSystem.imperial,
    ),
    size: const Size(393, 1900),
  );
  one('manual', () => finished(manual, just: false));
  one(
    'treadmill',
    () => finished(
      easyRun(type: 'treadmill', route: false, splits: false),
      just: false,
    ),
  );
  one(
    'map',
    // As long as the run, so the last mark is the 8 the page before promised.
    () => finished(asRecorded(easyRun(heart: measured), 3), just: false),
    then: (tester) async {
      final Finder map = find.bySemanticsLabel('Open the map of your route');
      await tester.ensureVisible(map);
      await settle(tester);
      await tester.tap(map);
      await rest(tester);
    },
  );

  // --- In miles ---------------------------------------------------------------

  Widget inMiles() => finished(
    asRecorded(halfMarathon(), 5),
    just: false,
    unit: UnitSystem.imperial,
  );
  everySize('miles', inMiles, then: (tester) => middle(tester, 'Splits'));
  everySize(
    'miles-open',
    inMiles,
    then: (tester) async {
      await press(tester, 'Show all 14 splits');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -4000));
    },
  );
  one('miles-whole', inMiles, size: const Size(393, 1700));
  one(
    'miles-short',
    () => finished(
      asRecorded(easyRun(heart: measured), 3),
      unit: UnitSystem.imperial,
    ),
    size: const Size(393, 1900),
  );
  one(
    'miles-some-heart',
    () => finished(
      asRecorded(
        easyRun(
          heart: const RunHeart(
            averageBpm: 151,
            splitBpm: <int, int>{1: 138, 2: 146, 5: 155, 6: 156, 7: 158},
          ),
        ),
        3,
      ),
      just: false,
      unit: UnitSystem.imperial,
    ),
    size: const Size(393, 1900),
  );
  one(
    'miles-no-route',
    () => finished(
      easyRun(heart: measured, route: false),
      just: false,
      unit: UnitSystem.imperial,
    ),
    size: const Size(393, 1100),
  );
  one(
    'miles-map',
    inMiles,
    then: (tester) async {
      final Finder map = find.bySemanticsLabel('Open the map of your route');
      await tester.ensureVisible(map);
      await settle(tester);
      await tester.tap(map);
      await rest(tester);
    },
  );
  one(
    'miles-race-5k',
    () => finished(fiveK, just: false, unit: UnitSystem.imperial),
    size: const Size(393, 1900),
  );
  one(
    'miles-race-half',
    () => finished(
      asRecorded(halfMarathon(race: official), 5),
      just: false,
      unit: UnitSystem.imperial,
    ),
    size: const Size(393, 2300),
  );

  // --- A race -----------------------------------------------------------------

  one(
    'was-it-a-race',
    () => finished(halfMarathon(), history: halfBlock),
    size: const Size(393, 1100),
  );

  Widget race() => finished(
    halfMarathon(race: official),
    just: false,
    history: halfBlock,
    plan: halfPlan,
  );
  everySize('race', race);
  everySize('race-how', race, then: down(560));
  one('race-whole', race, size: const Size(393, 2900));
  one(
    'race-just',
    () => finished(
      halfMarathon(race: unofficial),
      history: halfBlock,
      plan: halfPlan,
    ),
  );
  one(
    'race-no-heart-whole',
    () => finished(
      halfMarathon(race: official, heart: false),
      just: false,
      history: const <RunSummary>[],
    ),
    size: const Size(393, 2300),
  );
  one(
    'race-plan-finished',
    () => finished(
      halfMarathon(race: unofficial),
      history: halfBlock,
      plan: halfPlan,
      save: (_) async => RaceSaveOutcome.savedAndPlanFinished,
    ),
    size: const Size(393, 2900),
    then: (tester) async {
      await press(tester, 'Add time');
      await press(tester, 'Save race · 2:00:47');
    },
  );

  // --- Marking one ------------------------------------------------------------

  everySize(
    'sheet',
    () => finished(halfMarathon(), history: halfBlock),
    then: (tester) => press(tester, 'Was this a race?'),
  );
  one(
    'sheet-other',
    () => finished(halfMarathon(), history: halfBlock),
    then: (tester) async {
      await press(tester, 'Was this a race?');
      await press(tester, 'Other');
    },
  );
  one('sheet-edit', race, then: (tester) => press(tester, 'Edit time'));
  one(
    'sheet-edit-320-large',
    race,
    size: kSmallPhone,
    text: 1.5,
    then: (tester) async {
      await press(tester, 'Edit time');
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -3000));
    },
  );
  everySize(
    'race-not-saved',
    () => finished(halfMarathon(), history: halfBlock, save: (_) async => null),
    then: (tester) async {
      await press(tester, 'Was this a race?');
      final Finder save = find.text('Save race · 2:00:47');
      await tester.ensureVisible(save);
      await settle(tester);
      await tester.tap(save);
      await settle(tester);
    },
  );

  // --- The plan it was for ----------------------------------------------------

  final RunnerProfile profile = RunnerProfile(
    goalDistanceMeters: half,
    eventDate: DateTime(2026, 12, 20),
    currentWeeklyMeters: 32000,
    longestRecentMeters: 14000,
    daysPerWeek: 4,
    availableWeekdays: const <int>{2, 4, 6, 7},
  );
  final DateTime began = DateTime(2026, 9, 28);
  final StoredPlan plan = StoredPlan(
    id: 'plan',
    profile: profile,
    skeleton: buildSkeleton(profile, now: began),
    startDate: began,
  );
  const RaceResult result = RaceResult(
    distanceMeters: half,
    time: Duration(hours: 2, seconds: 30),
    source: RaceTimeSource.entered,
    watchTime: Duration(hours: 2, seconds: 47),
    watchDistanceMeters: 21340,
  );
  Widget ending(RaceResult? result) => PlanFinishScreen(
    plan: plan,
    runs: <RunSummary>[halfMarathon(), ...halfBlock],
    result: result,
    onAskCoach: (_) {},
    onDone: () {},
  );
  everySize('plan-over', () => ending(result));
  one('plan-over-whole', () => ending(result), size: const Size(393, 1300));
  everySize('plan-over-no-race', () => ending(null));

  Widget asked(RaceResult? seen) => Builder(
    builder: (context) => TextButton(
      onPressed: () => RaceResultSheet.show(
        context,
        race: raceOutlookFor(plan, DateTime(2026, 12, 21))!,
        observed: seen,
      ),
      child: const Text('Add your result'),
    ),
  );
  const RaceResult seen = RaceResult(
    distanceMeters: half,
    time: Duration(hours: 2, seconds: 47),
    source: RaceTimeSource.logged,
    watchDistanceMeters: 21340,
  );
  everySize(
    'result',
    () => asked(seen),
    then: (tester) => press(tester, 'Add your result'),
  );
  one(
    'result-not-recorded',
    () => asked(null),
    then: (tester) => press(tester, 'Add your result'),
  );
}

class _Accepts implements CoachReporter {
  @override
  Future<void> report(CoachReport report) async {}
}
