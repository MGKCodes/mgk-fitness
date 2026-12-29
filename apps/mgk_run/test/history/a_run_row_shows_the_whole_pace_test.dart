import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import 'package:mgk_run/src/features/history/presentation/run_tile.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';

import '../plates/plate.dart' show loadInter;

/// A row in the log on a narrow phone. The time and the pace shared a line that
/// could not wrap, so 2:08:20 at 12:50 /km lost its last letter at 320pt, with
/// nothing to say so.
///
/// In real Inter, since the test font draws every glyph the same width.
void main() {
  test('a run from an earlier year says which, once today is known', () {
    final DateTime run = DateTime(2025, 8, 23, 7);
    expect(shortRunDate(run), '23 Aug');
    expect(shortRunDate(run, today: DateTime(2025, 12, 31)), '23 Aug');
    expect(shortRunDate(run, today: DateTime(2026, 1, 1)), '23 Aug 2025');
  });

  testWidgets('a treadmill run is a runner in the log, not a dumbbell', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: RunTile(
            today: DateTime(2026, 12, 29),
            run: RunSummary(
              startedAt: DateTime(2025, 8, 18, 7),
              duration: const Duration(minutes: 43, seconds: 30),
              distanceMeters: 7500,
              type: 'treadmill',
            ),
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.directions_run), findsOneWidget);
    expect(find.byIcon(Icons.fitness_center), findsNothing);
    expect(find.text('18 Aug 2025'), findsOneWidget);
  });

  Future<void> pump(
    WidgetTester tester, {
    required double width,
    double textScale = 1,
    bool bold = false,
    UnitSystem unit = UnitSystem.metric,
    required Duration time,
    double meters = 10000,
  }) async {
    await loadInter();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 568);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(boldText: bold);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Material(
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screen,
              ),
              child: RunTile(
                run: RunSummary(
                  startedAt: DateTime(2026, 8, 22, 7),
                  duration: time,
                  distanceMeters: meters,
                ),
                unit: unit,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Every line holding one of [figures] is given all the width it asks for,
  /// ends before the distance starts, and is drawn at 13pt or more.
  void expectWhole(WidgetTester tester, List<String> figures) {
    final double distanceLeft = tester
        .getTopLeft(find.byType(RuledCell).last)
        .dx;
    for (final String figure in figures) {
      final Finder line = find.textContaining(figure);
      expect(line, findsOneWidget);
      final RenderParagraph paragraph = tester.renderObject(line);
      final double natural = paragraph.getMaxIntrinsicWidth(double.infinity);
      expect(
        paragraph.size.width,
        greaterThanOrEqualTo(natural - 0.01),
        reason:
            '"${paragraph.text.toPlainText()}" is '
            '${natural.toStringAsFixed(1)}pt wide and was given '
            '${paragraph.size.width.toStringAsFixed(1)}pt',
      );
      final Rect painted = tester.getRect(line);
      expect(painted.right, lessThanOrEqualTo(distanceLeft + 0.01));
      final double drawn = painted.width / paragraph.size.width;
      expect(
        paragraph.textScaler.scale(paragraph.text.style!.fontSize!) * drawn,
        greaterThanOrEqualTo(13),
      );
    }
  }

  testWidgets('a pace over 10:00 /km at 320pt', (tester) async {
    await pump(
      tester,
      width: 320,
      time: const Duration(hours: 2, minutes: 8, seconds: 20),
    );
    expectWhole(tester, <String>['2:08:20', '12:50 /km']);
  });

  testWidgets('a pace over 10:00 /mi at 320pt', (tester) async {
    await pump(
      tester,
      width: 320,
      unit: UnitSystem.imperial,
      time: const Duration(hours: 1, minutes: 7),
    );
    expectWhole(tester, <String>['1:07:00', '10:47 /mi']);
  });

  testWidgets('an ordinary run at 320pt with text at 1.2x', (tester) async {
    await pump(
      tester,
      width: 320,
      textScale: 1.2,
      time: const Duration(minutes: 53, seconds: 20),
    );
    expectWhole(tester, <String>['53:20', '5:20 /km']);
  });

  testWidgets('a slow run at 360pt with text at 1.3x', (tester) async {
    await pump(
      tester,
      width: 360,
      textScale: 1.3,
      time: const Duration(hours: 2, minutes: 8, seconds: 20),
    );
    expectWhole(tester, <String>['2:08:20', '12:50 /km']);
  });

  testWidgets('a slow run at 320pt with the largest text a phone has', (
    tester,
  ) async {
    await pump(
      tester,
      width: 320,
      textScale: 3.1,
      time: const Duration(hours: 2, minutes: 8, seconds: 20),
    );
    expectWhole(tester, <String>['2:08:20', '12:50 /km']);
  });

  // Bold Text makes the line wider, so it stops fitting at a smaller size.
  // Stepped, because the fault would show only between the two.
  testWidgets('with Bold Text on, never shrunk to share a line', (
    tester,
  ) async {
    for (int step = 0; step <= 20; step++) {
      await pump(
        tester,
        width: 320,
        textScale: 0.9 + step * 0.02,
        bold: true,
        time: const Duration(minutes: 53, seconds: 20),
      );
      final Finder line = find.textContaining('53:20');
      expect(
        tester.getRect(line).width,
        moreOrLessEquals(tester.renderObject<RenderBox>(line).size.width),
        reason: 'at ${0.9 + step * 0.02}x',
      );
    }
  });

  testWidgets('where they fit, the two share a line', (tester) async {
    await pump(
      tester,
      width: 393,
      time: const Duration(hours: 2, minutes: 8, seconds: 20),
    );
    expect(find.text('2:08:20  ·  12:50 /km'), findsOneWidget);
    expectWhole(tester, <String>['2:08:20']);
  });
}
