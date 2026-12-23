import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_arc_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_block_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_calendar_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../plates/plate.dart' show loadInter;

/// A far race's plan opens with easy base weeks and runs to 105 weeks
/// (ADR-0053). Every screen that draws the plan has to say what those weeks
/// are, and no figure on any of them may be cut or broken over two lines on
/// the narrowest phone.
void main() {
  final start = DateTime(2027, 1, 4);

  StoredPlan planOf(int weeks, {double weekly = 40000}) {
    final profile = RunnerProfile(
      goalDistanceMeters: 42195,
      eventDate: addDays(start, weeks * 7 - 1),
      currentWeeklyMeters: weekly,
      longestRecentMeters: 18000,
      daysPerWeek: 5,
      availableWeekdays: const <int>{1, 2, 4, 6, 7},
      timeTrialDistanceMeters: 5000,
      timeTrialDuration: const Duration(minutes: 22),
    );
    return StoredPlan(
      id: 'far',
      profile: profile,
      skeleton: buildSkeleton(profile, now: start),
      startDate: start,
    );
  }

  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    double width = 393,
    double textScale = 1,
  }) async {
    await loadInter();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 852);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: screen));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  final figure = RegExp(r'^(long )?\d+(\.\d+)?( (km|mi))?$');

  /// Every distance on the screen is on one line and whole.
  void expectWholeFigures(WidgetTester tester) {
    var seen = 0;
    for (final e in find.byType(RichText).evaluate()) {
      final paragraph = e.renderObject! as RenderParagraph;
      final text = paragraph.text.toPlainText();
      if (!figure.hasMatch(text)) continue;
      seen++;
      expect(
        paragraph.size.width,
        greaterThanOrEqualTo(
          paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5,
        ),
        reason: '"$text" is cut or broken',
      );
    }
    expect(seen, greaterThan(0));
  }

  Map<int, TrainingWeek> firstWeek(StoredPlan plan) => <int, TrainingWeek>{
    1: buildFallbackWeek(plan.skeleton.weeks.first, plan.profile),
  };

  for (final int weeks in <int>[60, 105]) {
    final plan = planOf(weeks);
    final int base = weeks - 24;

    testWidgets('$weeks weeks: the block names its base weeks and the build', (
      tester,
    ) async {
      await pump(tester, PlanBlockScreen(plan: plan, now: start));
      expect(find.text('Base weeks'), findsOneWidget);
      expect(find.textContaining('Weeks 1 to $base'), findsOneWidget);
      // The build is not a hundred rows down.
      await tester.scrollUntilVisible(find.text('Build'), 300, maxScrolls: 12);
      expect(find.text('Build'), findsOneWidget);
    });

    testWidgets('$weeks weeks: the arc names them too', (tester) async {
      await pump(
        tester,
        PlanArcScreen(
          skeleton: plan.skeleton,
          profile: plan.profile,
          startDate: plan.startDate,
        ),
      );
      expect(find.text('Base weeks'), findsOneWidget);
      expect(find.textContaining('Weeks 1 to $base'), findsOneWidget);
    });

    for (final double width in <double>[320, 393, 430]) {
      for (final double textScale in <double>[1, 1.6]) {
        testWidgets('$weeks weeks, $width wide, text at $textScale: every '
            'figure is whole', (tester) async {
          final now = addDays(start, (weeks - 12) * 7);
          final far = planOf(weeks, weekly: 70000);
          await pump(
            tester,
            PlanBlockScreen(plan: far, now: now),
            width: width,
            textScale: textScale,
          );
          expectWholeFigures(tester);
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -900),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expectWholeFigures(tester);

          await pump(
            tester,
            PlanCalendarScreen(
              plan: far,
              weeks: const <int, TrainingWeek>{},
              now: now,
              unit: UnitSystem.imperial,
            ),
            width: width,
            textScale: textScale,
          );
          expectWholeFigures(tester);

          await pump(
            tester,
            PlanScreen(plan: far, weeks: firstWeek(far), now: start),
            width: width,
            textScale: textScale,
          );
          expectWholeFigures(tester);
        });
      }
    }
  }
}
