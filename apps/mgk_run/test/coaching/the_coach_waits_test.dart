import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_build_step.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_waiting.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_progress_line.dart';

/// The two ways the coach waits: a line that shows how far a plan has got,
/// and Run's mark beside a word wherever else it thinks.
///
/// Both were chosen from films (`design/coach-wait`), and both can mislead if
/// they drift: a progress line that arrives before the work has, or a word
/// that covers up what the coach is really doing.
Widget _host(Widget child, {bool still = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: still),
    child: Scaffold(
      body: Padding(padding: const EdgeInsets.all(24), child: child),
    ),
  ),
);

void main() {
  group('how far along the line the dot is', () {
    test('it starts at the start and never stands still inside a step', () {
      expect(PlanProgress.at(done: 0, since: 0, from: 0), 0);
      double last = 0;
      for (double t = 0.5; t <= 60; t += 0.5) {
        final double now = PlanProgress.at(done: 0, since: t, from: 0);
        expect(now, greaterThanOrEqualTo(last));
        last = now;
      }
    });

    test('it does not reach the end of a step the work has not finished', () {
      // However long the outline takes, the dot stays short of the outline's
      // mark, and well short of the end.
      for (int done = 0; done < 3; done++) {
        final double from = PlanProgress.resting(done);
        expect(
          PlanProgress.at(done: done, since: 600, from: from),
          lessThanOrEqualTo(PlanProgress.marks[done]),
        );
      }
      expect(PlanProgress.marks.last, lessThan(1));
    });

    test('a finished step closes the gap it left, then carries on', () {
      // The outline finished early, with the dot a third of the way there.
      final double early = PlanProgress.at(done: 1, since: 0, from: 0.2);
      expect(early, 0.2);
      final double caught = PlanProgress.at(
        done: 1,
        since: PlanProgress.catchUp,
        from: 0.2,
      );
      expect(caught, greaterThan(PlanProgress.marks[0]));
      expect(caught, lessThan(PlanProgress.marks[1]));
    });

    test('the end is reached only when all three are done', () {
      expect(PlanProgress.at(done: 3, since: 5, from: 0.9), 1);
      expect(PlanProgress.resting(0), 0);
      expect(PlanProgress.resting(1), PlanProgress.marks[0]);
      expect(PlanProgress.resting(3), 1);
    });
  });

  group('the line a plan is waited for on', () {
    testWidgets('names the step under way and counts it', (tester) async {
      final ValueNotifier<PlanBuildStep?> step = ValueNotifier<PlanBuildStep?>(
        null,
      );
      addTearDown(step.dispose);
      await tester.pumpWidget(_host(PlanProgressLine(progress: step)));
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('The outline'), findsOneWidget);
      expect(find.text('1 of 3'), findsOneWidget);

      step.value = PlanBuildStep.outline;
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Your first week'), findsOneWidget);
      expect(find.text('2 of 3'), findsOneWidget);
      expect(find.text('The outline'), findsNothing);

      step.value = PlanBuildStep.firstWeek;
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('The week after'), findsOneWidget);
      expect(find.text('3 of 3'), findsOneWidget);

      // All three done: the plan is about to arrive, and the count does not
      // invent a fourth.
      step.value = PlanBuildStep.weekAfter;
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('3 of 3'), findsOneWidget);
    });

    testWidgets('counts nothing where nobody says which step is done', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const PlanProgressLine()));
      await tester.pump(const Duration(seconds: 1));

      expect(find.textContaining('of 3'), findsNothing);
      expect(find.text('The outline'), findsNothing);
    });

    testWidgets('holds still under Reduce Motion, and still moves on', (
      tester,
    ) async {
      final ValueNotifier<PlanBuildStep?> step = ValueNotifier<PlanBuildStep?>(
        null,
      );
      addTearDown(step.dispose);
      await tester.pumpWidget(
        _host(PlanProgressLine(progress: step), still: true),
      );
      // Nothing is animating, so this returns.
      await tester.pumpAndSettle();
      expect(find.text('1 of 3'), findsOneWidget);

      step.value = PlanBuildStep.outline;
      await tester.pumpAndSettle();
      expect(find.text('2 of 3'), findsOneWidget);
    });

    testWidgets('says the step aloud as it changes', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final ValueNotifier<PlanBuildStep?> step = ValueNotifier<PlanBuildStep?>(
        null,
      );
      addTearDown(step.dispose);
      await tester.pumpWidget(_host(PlanProgressLine(progress: step)));
      await tester.pump();

      expect(
        tester.getSemantics(find.text('The outline')),
        isSemantics(isLiveRegion: true),
      );
      handle.dispose();
    });
  });

  group('the coach thinking', () {
    testWidgets('shows a running word, and the next one in its turn', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const CoachThinking(null, startAt: 0)));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Lacing up…'), findsOneWidget);
      expect(find.text('Thinking…'), findsNothing);

      await tester.pump(const Duration(milliseconds: 2400));
      expect(find.text('Warming up…'), findsOneWidget);
      expect(find.text('Lacing up…'), findsNothing);
    });

    testWidgets('comes round to the first word again', (tester) async {
      await tester.pumpWidget(_host(const CoachThinking(null, startAt: 5)));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Picking up the pace…'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 2400));
      expect(find.text('Lacing up…'), findsOneWidget);
    });

    testWidgets('a second wait opens on the word after the first one\'s', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const CoachThinking(null)));
      await tester.pump(const Duration(milliseconds: 600));
      final String first = tester.widget<Text>(find.byType(Text)).data!;

      await tester.pumpWidget(_host(const SizedBox.shrink()));
      await tester.pumpWidget(_host(const CoachThinking(null)));
      await tester.pump(const Duration(milliseconds: 600));
      final String second = tester.widget<Text>(find.byType(Text)).data!;

      const List<String> words = CoachWaitingWords.words;
      expect(words, contains(first));
      expect(second, words[(words.indexOf(first) + 1) % words.length]);
    });

    testWidgets('says what it is looking up, in those words and no others', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(const CoachThinking('Looking at your last four weeks…')),
      );
      await tester.pump(const Duration(seconds: 3));

      expect(find.text('Looking at your last four weeks…'), findsOneWidget);
      for (final String word in CoachWaitingWords.words) {
        expect(find.text(word), findsNothing);
      }
    });

    testWidgets('is one plain word, held still, under Reduce Motion', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(const CoachThinking(null, startAt: 0), still: true),
      );
      await tester.pumpAndSettle();

      expect(find.text('Thinking…'), findsOneWidget);
    });

    testWidgets('is read aloud as thinking, whichever word is showing', (
      tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(const CoachThinking(null, startAt: 2)));
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.bySemanticsLabel('The coach is thinking'), findsOneWidget);
      expect(find.bySemanticsLabel('Finding a rhythm…'), findsNothing);
      handle.dispose();
    });

    test('no word says how long, how far, or that something is wrong', () {
      for (final String word in CoachWaitingWords.words) {
        expect(word, endsWith('…'));
        expect(word, isNot(matches(RegExp(r'\d'))));
        expect(
          word.toLowerCase(),
          isNot(
            matches(RegExp('nearly|almost|sorry|still|wait|check|read|look')),
          ),
        );
      }
      // One turn each fills the loop exactly, so no word is cut short.
      expect(CoachWaitingWords.each, CoachWaitingWords.step * 2);
    });
  });
}
