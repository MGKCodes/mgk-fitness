import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/race_day.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_finish_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/race_result_sheet.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../plates/plate.dart' show loadInter;

/// Saying how the race went, and the page that ends the plan, on the narrowest
/// phone, the ordinary one and the widest, in large text and sideways.
void main() {
  setUpAll(loadInter);

  final created = DateTime(2026, 3, 2);
  final race = RaceOutlook(
    phase: RacePhase.awaiting,
    date: DateTime(2026, 5, 24),
    daysAway: -1,
    distanceMeters: 42195,
    name: 'Marathon',
    headline: 'How did the marathon go?',
    detail: '',
  );
  const result = RaceResult(
    time: Duration(hours: 3, minutes: 41, seconds: 30),
    distanceMeters: 42195,
    source: RaceTimeSource.entered,
    watchTime: Duration(hours: 3, minutes: 42, seconds: 18),
    watchDistanceMeters: 42610,
  );
  final profile = RunnerProfile(
    goalDistanceMeters: 42195,
    eventDate: race.date,
    currentWeeklyMeters: 40000,
    longestRecentMeters: 22000,
    daysPerWeek: 5,
    availableWeekdays: const <int>{1, 2, 4, 6, 7},
  );
  final plan = StoredPlan(
    id: 'plan',
    profile: profile,
    skeleton: buildSkeleton(profile, now: created),
    startDate: mondayOf(created),
  );

  Future<void> open(
    WidgetTester tester,
    void Function(BuildContext context) go, {
    required Size size,
    required double text,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => go(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  for (final (Size size, double text) in const <(Size, double)>[
    (Size(320, 568), 1),
    (Size(320, 568), 1.5),
    (Size(393, 852), 1),
    (Size(393, 852), 1.5),
    (Size(430, 932), 1),
    (Size(852, 393), 1),
  ]) {
    final String on =
        'on ${size.width.round()} by ${size.height.round()} at $text';

    testWidgets('the result can be given $on', (tester) async {
      RaceAnswer? answer;
      await open(
        tester,
        (context) async => answer = await RaceResultSheet.show(
          context,
          race: race,
          observed: result,
        ),
        size: size,
        text: text,
      );
      expect(tester.takeException(), isNull);
      final Finder agree = find.textContaining('That was my time');
      if (size.height > 800 && text == 1) {
        for (final Element wheel in find.byType(WheelPicker).evaluate()) {
          expect(
            tester.getRect(find.byWidget(wheel.widget)).bottom,
            lessThanOrEqualTo(tester.getRect(find.byType(PillButton)).top),
          );
        }
      }
      await tester.ensureVisible(agree);
      await tester.pumpAndSettle();
      await tester.tap(agree);
      await tester.pumpAndSettle();
      expect(answer?.closure, PlanClosure.raced);
      expect(answer?.time, result.time);
    });

    for (final RaceResult? ran in <RaceResult?>[result, null]) {
      testWidgets('the end of the plan ${ran == null ? 'with no race' : ''} '
          'reads $on', (tester) async {
        await open(
          tester,
          (context) => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PlanFinishScreen(
                plan: plan,
                runs: <RunSummary>[
                  RunSummary(
                    id: 'race',
                    startedAt: DateTime(2026, 5, 24, 9),
                    duration: result.watchTime!,
                    distanceMeters: 42610,
                  ),
                ],
                result: ran,
                onAskCoach: (_) {},
                onDone: () {},
              ),
            ),
          ),
          size: size,
          text: text,
        );
        expect(tester.takeException(), isNull);
        final Finder last = find.textContaining('the Plan tab is clear');
        await tester.ensureVisible(last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(last.hitTestable(), findsOneWidget);
      });
    }
  }
}
