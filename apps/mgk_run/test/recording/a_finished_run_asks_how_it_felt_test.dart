import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/history/domain/run_feel.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_run/src/features/recording/presentation/finished_feel.dart';
import 'package:mgk_run/src/features/recording/presentation/run_summary_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../plates/finished_runs.dart';
import '../plates/plate.dart' show loadInter;

/// "How did it feel?" on a run just finished, and "How it felt" on one opened
/// from the log.
void main() {
  Future<void> open(
    WidgetTester tester,
    RunFeelAnswer? feel, {
    RunSummary? run,
    bool just = true,
    VoidCallback? onDone,
    Size size = const Size(393, 1600),
    double text = 1,
  }) async {
    await loadInter();
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: RunSummaryScreen(
          summary: run ?? easyRun(),
          justFinished: just,
          feel: feel,
          onDone: just ? onDone ?? () {} : null,
          onAskCoach: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The word that is chosen.
  String? chosen(WidgetTester tester) => <String?>[
    for (final pills in tester.widgetList<ChoicePills>(
      find.byType(ChoicePills),
    ))
      if (pills.selectedIndex case final int i) pills.labels[i],
  ].singleOrNull;

  testWidgets('a press saves at once, another changes it, and the same one '
      'again clears it', (tester) async {
    final saved = <int?>[];
    await open(
      tester,
      RunFeelAnswer(
        save: (effort) async {
          saved.add(effort);
          return true;
        },
      ),
    );
    expect(find.text('How did it feel?'), findsOneWidget);
    expect(chosen(tester), isNull);

    await tester.tap(find.text('Hard'));
    await tester.pumpAndSettle();
    expect(saved, <int?>[8]);
    expect(chosen(tester), 'Hard');

    await tester.tap(find.text('Easy'));
    await tester.pumpAndSettle();
    expect(saved, <int?>[8, 3]);
    expect(chosen(tester), 'Easy');

    await tester.tap(find.text('Easy'));
    await tester.pumpAndSettle();
    expect(saved, <int?>[8, 3, null]);
    expect(chosen(tester), isNull);
    expect(find.textContaining('could not be saved'), findsNothing);
  });

  testWidgets('an answer that does not save says so and goes back', (
    tester,
  ) async {
    await open(
      tester,
      RunFeelAnswer(effort: 6, save: (_) async => throw StateError('no room')),
    );
    expect(chosen(tester), 'Fine');

    await tester.tap(find.text('All out'));
    await tester.pumpAndSettle();
    expect(chosen(tester), 'Fine');
    expect(
      find.text('How it felt could not be saved. Try again.'),
      findsOneWidget,
    );
  });

  testWidgets('Done does not wait for the save, or break it', (tester) async {
    final saving = Completer<bool>();
    int done = 0;
    await open(
      tester,
      RunFeelAnswer(save: (_) => saving.future),
      onDone: () => done++,
    );
    await tester.tap(find.text('Hard'));
    await tester.pumpAndSettle();
    expect(chosen(tester), 'Hard', reason: 'shown before it is saved');
    await tester.tap(find.widgetWithText(PillButton, 'Done'));
    await tester.pumpAndSettle();
    expect(done, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    saving.complete(false);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('saves that finish out of turn', () {
    late List<Completer<bool>> saves;
    late RunFeelAnswer answer;
    setUp(() {
      saves = <Completer<bool>>[];
      answer = RunFeelAnswer(
        save: (_) {
          saves.add(Completer<bool>());
          return saves.last.future;
        },
      );
    });

    test('an earlier failure leaves the later answer alone', () async {
      final first = answer.press(RunFeel.hard);
      final second = answer.press(RunFeel.easy);
      saves[0].complete(false);
      expect(await first, isTrue, reason: 'not worth a word about');
      expect(answer.feel, RunFeel.easy);
      saves[1].complete(true);
      expect(await second, isTrue);
      expect(answer.feel, RunFeel.easy);
    });

    test('a later failure goes back to the earlier answer', () async {
      final first = answer.press(RunFeel.hard);
      final second = answer.press(RunFeel.easy);
      saves[1].complete(false);
      expect(await second, isFalse);
      saves[0].complete(true);
      expect(await first, isTrue);
      expect(answer.feel, RunFeel.hard);
    });
  });

  testWidgets('it is asked of every kind of run, a race among them', (
    tester,
  ) async {
    for (final RunSummary run in <RunSummary>[
      manual,
      easyRun(type: 'treadmill', route: false, splits: false),
      recovered,
      halfMarathon(race: official),
    ]) {
      await open(tester, RunFeelAnswer(save: (_) async => true), run: run);
      expect(find.text('How did it feel?'), findsOneWidget, reason: run.type);
      expect(find.text('How it felt'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('out of the log it is a row, and only when there is an answer', (
    tester,
  ) async {
    for (final RunSummary run in <RunSummary>[
      easyRun(),
      halfMarathon(race: official),
    ]) {
      final feel = RunFeelAnswer(effort: 8, save: (_) async => true);
      await open(tester, feel, run: run, just: false);
      expect(find.byType(ChoicePills), findsNothing);
      expect(find.bySemanticsLabel('How it felt, Hard'), findsOneWidget);

      // Cleared on the edit form, over the top of this screen.
      feel.reload(null);
      await tester.pumpAndSettle();
      expect(find.text('How it felt'), findsNothing);
      feel.reload(4);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('How it felt, Fine'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a run with nowhere to save to is not asked', (tester) async {
    await open(tester, null);
    expect(find.text('How did it feel?'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await open(tester, RunFeelAnswer());
    expect(find.text('How did it feel?'), findsNothing);
  });

  testWidgets('a screen reader hears the question, then each answer and '
      'whether it is chosen', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, RunFeelAnswer(effort: 8, save: (_) async => true));

    expect(find.bySemanticsLabel('How did it feel?'), findsOneWidget);
    for (final String word in <String>['Easy', 'Fine', 'Hard', 'All out']) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(word)),
        isSemantics(
          label: word,
          isButton: true,
          isSelected: word == 'Hard',
          hasTapAction: true,
        ),
      );
    }
    semantics.dispose();
  });

  testWidgets('and a keyboard can answer it', (tester) async {
    final saved = <int?>[];
    await open(
      tester,
      RunFeelAnswer(
        save: (effort) async {
          saved.add(effort);
          return true;
        },
      ),
    );
    final Element fine = tester.element(find.text('Fine'));
    for (var i = 0; i < 20 && !Focus.of(fine).hasPrimaryFocus; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(Focus.of(fine).hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(saved, <int?>[5]);
  });

  for (final (Size size, double text, int rows) in <(Size, double, int)>[
    (const Size(320, 568), 1, 1),
    (const Size(320, 568), 1.5, 2),
    (const Size(320, 568), 2, 2),
    (const Size(393, 852), 1, 1),
    (const Size(393, 852), 1.5, 2),
    (const Size(852, 393), 1, 1),
  ]) {
    testWidgets('${size.width.toInt()} wide at $text it is $rows to press', (
      tester,
    ) async {
      await open(
        tester,
        RunFeelAnswer(save: (_) async => true),
        size: size,
        text: text,
      );
      await tester.ensureVisible(find.text('All out'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(ChoicePills), findsNWidgets(rows));
      for (final Element pill
          in find
              .descendant(
                of: find.byType(ChoicePills),
                matching: find.byType(PressScale),
              )
              .evaluate()) {
        expect(pill.size!.height, greaterThanOrEqualTo(44));
        expect(pill.size!.width, greaterThanOrEqualTo(44));
      }
    });
  }
}
