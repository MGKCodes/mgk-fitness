import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_report.dart';
import 'package:mgk_run/src/features/coaching/domain/screen_words.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_check_in.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_report_sheet.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_reportable.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_coach_line.dart';
import 'package:mgk_run/src/features/home/presentation/today_coach_line.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_run/src/features/recording/presentation/finished_review.dart';
import 'package:mgk_run/src/features/recording/presentation/run_summary_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

class _Reports implements CoachReporter {
  final List<CoachReport> sent = <CoachReport>[];

  @override
  Future<void> report(CoachReport report) async => sent.add(report);
}

/// Play's policy on AI-generated content wants a way to report it where it is
/// read, and the coach is read in five places.
void main() {
  const line = 'Let the first few minutes be slow.';
  const written = ScreenWords(headline: 'A calm one', text: 'Keep it so.');
  const session = PlannedSession(
    weekday: 3,
    kind: SessionKind.easy,
    distanceMeters: 8000,
  );

  Future<void> show(WidgetTester tester, Widget child) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget finished(RunReview? review) => RunSummaryScreen(
    summary: RunSummary(
      id: 'r',
      startedAt: DateTime(2026, 12, 23, 7),
      duration: const Duration(minutes: 44),
      distanceMeters: 8000,
    ),
    onAskCoach: () {},
    review: review,
  );

  for (final (String where, Widget Function(List<String> asked) page, String on)
      in <(String, Widget Function(List<String>), String)>[
        (
          'the line on Today',
          (asked) =>
              TodayCoachLine(session: session, written: line, onTap: asked.add),
          line,
        ),
        (
          'the line on Plan',
          (asked) => PlanCoachLine(
            says: (line: line, question: 'Why?'),
            isWritten: true,
            onTap: asked.add,
          ),
          line,
        ),
        (
          'the review of a run',
          (_) => finished(RunReview('', written)),
          written.headline!,
        ),
        (
          'the check-in',
          (_) => CoachCheckIn(text: line, onReport: () {}, reported: false),
          line,
        ),
      ]) {
    testWidgets('$where has the press and the action', (tester) async {
      final semantics = tester.ensureSemantics();
      final asked = <String>[];
      await show(tester, page(asked));

      final node = tester.getSemantics(find.text(on)).getSemanticsData();
      expect(node.hasAction(SemanticsAction.longPress), isTrue);
      expect(
        node.customSemanticsActionIds!
            .map((id) => CustomSemanticsAction.getAction(id)!.label)
            .whereType<String>(),
        contains(LongPressToReport.label),
      );
      semantics.dispose();

      if (where == 'the check-in') return;
      await tester.longPress(find.text(on));
      await tester.pumpAndSettle();
      expect(find.byType(CoachReportSheet), findsOneWidget);
      expect(asked, isEmpty);
    });
  }

  testWidgets('a tap still asks the coach', (tester) async {
    final asked = <String>[];
    await show(
      tester,
      TodayCoachLine(session: session, written: line, onTap: asked.add),
    );
    await tester.tap(find.text(line));
    await tester.pumpAndSettle();
    expect(asked, hasLength(1));
    expect(find.byType(CoachReportSheet), findsNothing);
  });

  testWidgets('the app’s own words have nothing to report', (tester) async {
    for (final page in <Widget>[
      TodayCoachLine(session: session, onTap: (_) {}),
      PlanCoachLine(says: (line: line, question: ''), onTap: (_) {}),
      finished(null),
      finished(RunReview('')),
    ]) {
      await show(tester, page);
      expect(find.byType(LongPressToReport), findsNothing);
    }
  });

  testWidgets('what is sent is the words, the reason and nothing more', (
    tester,
  ) async {
    final reports = _Reports();
    await show(
      tester,
      CoachReportable(reply: line, reporter: reports, child: const Text(line)),
    );
    await tester.longPress(find.text(line));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wrong or misleading'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    expect(reports.sent.single.toRow(), <String, Object?>{
      'app': 'run',
      'reply': line,
      'reason': 'wrong',
      'note': null,
    });
    expect(find.byType(ReportedNote), findsOneWidget);
  });

  testWidgets('a review that comes late is said, politely', (tester) async {
    final semantics = tester.ensureSemantics();
    final review = RunReview('8 km');
    await show(tester, finished(review));
    review.show('8 km', written);
    await tester.pumpAndSettle();
    final node = tester.getSemantics(find.text(written.text));
    expect(node.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
    expect(node.label, contains(written.text));
    semantics.dispose();
  });
}
