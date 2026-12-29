import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/auth/presentation/photo_page.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_run/src/features/recording/presentation/finished_pieces.dart';
import 'package:mgk_run/src/features/recording/presentation/run_summary_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../plates/finished_runs.dart';
import '../plates/plate.dart' show loadInter;

/// A finished run and a finished race on the narrowest phone, the ordinary one
/// and the widest, at ordinary and large text, and sideways.
void main() {
  Future<void> open(
    WidgetTester tester,
    Widget screen, {
    required Size size,
    double text = 1,
    FakeViewPadding padding = FakeViewPadding.zero,
  }) async {
    await loadInter();
    tester.view
      ..devicePixelRatio = 1
      ..padding = padding
      ..viewPadding = padding
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => screen)),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Widget finished(RunSummary run, {bool just = true}) => RunSummaryScreen(
    summary: run,
    justFinished: just,
    history: just ? earlier : halfBlock,
    plannedSession: eightEasy,
    racePlan: halfPlan,
    onDone: just ? () {} : null,
    onEdit: () {},
    onAskCoach: () {},
    onSaveRace: (_) async => RaceSaveOutcome.saved,
  );

  final Map<String, Widget Function()> pages = <String, Widget Function()>{
    'a run just finished': () => finished(easyRun(heart: measured)),
    'a run with nothing measured': () => finished(manual),
    'a race out of the log': () =>
        finished(halfMarathon(race: official), just: false),
  };

  const List<Size> phones = <Size>[
    Size(320, 568),
    Size(393, 852),
    Size(430, 932),
  ];

  ScrollableState page(WidgetTester tester) => tester.state<ScrollableState>(
    find
        .descendant(
          of: find.byType(FadeUnderBar),
          matching: find.byType(Scrollable),
        )
        .first,
  );

  /// Down [list] half a screen at a time, with nothing overflowing on the way.
  Future<void> toTheFoot(WidgetTester tester, ScrollableState list) async {
    for (int i = 0; i < 200; i++) {
      expect(tester.takeException(), isNull);
      final ScrollPosition at = list.position;
      if (at.pixels >= at.maxScrollExtent) return;
      at.jumpTo((at.pixels + 200).clamp(0, at.maxScrollExtent));
      await tester.pumpAndSettle();
    }
    fail('never reached the foot');
  }

  pages.forEach((String name, Widget Function() screen) {
    for (final Size size in phones) {
      for (final double text in <double>[1, 1.5]) {
        testWidgets('$name, ${size.width.toInt()} wide at $text', (
          tester,
        ) async {
          await open(tester, screen(), size: size, text: text);
          final Finder more = find.textContaining('Show all');
          if (more.evaluate().isNotEmpty) {
            await tester.ensureVisible(more);
            await tester.pumpAndSettle();
            await tester.tap(more);
            await tester.pumpAndSettle();
            page(tester).position.jumpTo(0);
            await tester.pumpAndSettle();
          }
          await toTheFoot(tester, page(tester));

          final Finder edit = find.byType(AppIconButton).hitTestable();
          expect(tester.getSize(edit).shortestSide, greaterThanOrEqualTo(44));
          final Finder done = find.widgetWithText(PillButton, 'Done');
          if (done.evaluate().isNotEmpty) {
            expect(done.hitTestable(), findsOneWidget);
          }
          final Finder out = find
              .byWidgetPredicate((w) => w is BackButton || w is CloseButton)
              .hitTestable();
          expect(tester.getSize(out).shortestSide, greaterThanOrEqualTo(44));
          await tester.tap(out);
          await tester.pumpAndSettle();
          expect(find.text('open'), findsOneWidget);
        });
      }
    }

    testWidgets('$name sideways is a column clear of the notch', (
      tester,
    ) async {
      await open(
        tester,
        screen(),
        size: const Size(852, 393),
        padding: const FakeViewPadding(left: 59, right: 59, bottom: 21),
      );
      await toTheFoot(tester, page(tester));
      for (final Element e
          in find
              .descendant(
                of: find.byType(FadeUnderBar),
                matching: find.byType(Text),
              )
              .evaluate()) {
        final Rect line = tester.getRect(find.byWidget(e.widget).first);
        // 226, less the few points a thin numeral hangs out by so that its ink
        // starts on the margin.
        expect(line.left, greaterThanOrEqualTo(220), reason: '${e.widget}');
        expect(line.right, lessThanOrEqualTo(626));
      }
      final Finder done = find.widgetWithText(PillButton, 'Done');
      if (done.evaluate().isNotEmpty) {
        expect(done.hitTestable(), findsOneWidget);
      }
    });
  });

  for (final Size size in <Size>[...phones, const Size(852, 393)]) {
    for (final double text in <double>[1, 1.5]) {
      testWidgets('marking a race, ${size.width.toInt()} wide at $text: every '
          'answer can be reached', (tester) async {
        await open(
          tester,
          finished(halfMarathon(race: official), just: false),
          size: size,
          text: text,
        );
        await tester.ensureVisible(find.text('Edit time'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit time'));
        await tester.pumpAndSettle();
        expect(find.text('Your race'), findsOneWidget);
        await tester.ensureVisible(find.text('Other'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Other'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey<String>('race-other-distance')),
          findsOneWidget,
        );

        for (final String answer in <String>[
          'Save race · 2:00:30',
          'It was not a race',
          'Cancel',
        ]) {
          await tester.ensureVisible(find.text(answer));
          await tester.pumpAndSettle();
          expect(find.text(answer).hitTestable(), findsOneWidget);
        }
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Your race'), findsNothing);
      });
    }
  }

  testWidgets('a notice that a race was not saved stands clear of Done', (
    tester,
  ) async {
    await open(
      tester,
      RunSummaryScreen(
        summary: halfMarathon(),
        justFinished: true,
        onDone: () {},
        onSaveRace: (_) async => null,
      ),
      size: const Size(393, 852),
    );
    await tester.ensureVisible(find.text('Was this a race?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Was this a race?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save race · 2:00:47'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final Rect notice = tester.getRect(
      find.textContaining('could not be saved'),
    );
    final Rect done = tester.getRect(find.widgetWithText(PillButton, 'Done'));
    expect(notice.bottom, lessThan(done.top));
    // In room of its own: it stood on the splits, which showed round it.
    expect(
      tester.getRect(find.byType(SingleChildScrollView).first).bottom,
      lessThanOrEqualTo(notice.top),
    );
    // And until the next try, which is the runner's to make when they like.
    await tester.pump(const Duration(seconds: 30));
    expect(find.textContaining('could not be saved'), findsOneWidget);
    await tester.tap(find.text('Was this a race?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.textContaining('could not be saved'), findsOneWidget);
  });

  testWidgets('a notice stands at the foot of a page with no Done too', (
    tester,
  ) async {
    await open(
      tester,
      RunSummaryScreen(summary: halfMarathon(), onSaveRace: (_) async => null),
      size: const Size(320, 568),
      text: 1.5,
    );
    await tester.ensureVisible(find.text('Was this a race?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Was this a race?'));
    await tester.pumpAndSettle();
    final Finder save = find.text('Save race · 2:00:47');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byType(SingleChildScrollView).first).bottom,
      lessThanOrEqualTo(
        tester.getRect(find.textContaining('could not be saved')).top,
      ),
    );
  });

  testWidgets('the race sheet opens with its time wheels in view', (
    tester,
  ) async {
    await open(
      tester,
      RunSummaryScreen(
        summary: halfMarathon(),
        onSaveRace: (_) async => RaceSaveOutcome.saved,
      ),
      size: const Size(393, 852),
      padding: const FakeViewPadding(top: 59, bottom: 34),
    );
    await tester.ensureVisible(find.text('Was this a race?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Was this a race?'));
    await tester.pumpAndSettle();
    final double buttons = tester
        .getRect(find.widgetWithText(PillButton, 'Save race · 2:00:47'))
        .top;
    for (final Element wheel in find.byType(WheelPicker).evaluate()) {
      expect(
        tester.getRect(find.byWidget(wheel.widget)).bottom,
        lessThanOrEqualTo(buttons),
      );
    }
  });

  test('a pace is kept on one line, and other slashes are left alone', () {
    expect(
      keepPacesWhole('Easy, at 5:16 /km or 8:29 /mi. And/or not.'),
      'Easy, at 5:16\u00A0/\u2060km or 8:29\u00A0/\u2060mi. And/or not.',
    );
  });

  testWidgets('a pace in what the coach says never ends a line on its slash', (
    tester,
  ) async {
    await loadInter();
    const String said = 'You held 5:16 /km all the way to the end of it.';
    for (double width = 120; width <= 320; width += 4) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Center(
            child: SizedBox(
              width: width,
              child: const Material(
                child: FinishedFinding(headline: 'Even', detail: said),
              ),
            ),
          ),
        ),
      );
      final RenderParagraph drawn = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.textContaining('You held'),
          matching: find.byType(RichText),
        ),
      );
      final String text = drawn.text.toPlainText(includeSemanticsLabels: false);
      final int from = text.indexOf('5:16');
      final Set<double> lines = <double>{
        for (final TextBox box in drawn.getBoxesForSelection(
          TextSelection(baseOffset: from, extentOffset: text.indexOf('km') + 2),
        ))
          box.top.roundToDouble(),
      };
      expect(lines, hasLength(1), reason: 'at $width wide');
    }
  });
}
