import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/health/domain/run_heart.dart';
import 'package:mgk_run/src/features/recording/domain/run_point.dart';
import 'package:mgk_run/src/features/recording/domain/run_recorder.dart';
import 'package:mgk_run/src/features/recording/presentation/recording_screen.dart';
import 'package:mgk_run/src/features/recording/presentation/run_start_screen.dart';
import 'package:mgk_run/src/features/recording/presentation/running_pieces.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../plates/plate.dart' show loadInter;
import 'support/live_run.dart';

/// Every state of recording a run, on the narrowest phone, the ordinary one and
/// the widest, at ordinary and large text, and sideways: nothing overflows, no
/// letter is under 13 points, and the buttons are always there to press.
void main() {
  const List<(Size, double)> phones = <(Size, double)>[
    (Size(320, 568), 1),
    (Size(320, 568), 1.5),
    (Size(390, 844), 1),
    (Size(390, 844), 1.5),
    (Size(430, 932), 1),
    (Size(430, 932), 1.5),
    (Size(852, 393), 1),
    (Size(852, 393), 1.5),
    (Size(568, 320), 1),
  ];

  Future<void> open(
    WidgetTester tester,
    Widget screen,
    Size size,
    double text,
  ) async {
    await loadInter();
    // The smallest phone has no notch, either way up.
    final FakeViewPadding padding = size.width == 568
        ? FakeViewPadding.zero
        : size.width > size.height
        ? const FakeViewPadding(left: 59, right: 59, bottom: 21)
        : size.height < 700
        ? const FakeViewPadding(top: 20)
        : const FakeViewPadding(top: 59, bottom: 34);
    tester.view
      ..devicePixelRatio = 1
      ..padding = padding
      ..viewPadding = padding
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: screen));
  }

  /// The smallest letters built, before the reader's own text size.
  double smallest() {
    double least = double.infinity;
    for (final Element element in find.byType(RichText).evaluate()) {
      (element.widget as RichText).text.visitChildren((span) {
        final TextStyle? style = span.style;
        if (span is TextSpan &&
            style?.fontFamily != 'MaterialIcons' &&
            style?.fontSize != null &&
            style!.fontSize! < least) {
          least = style.fontSize!;
        }
        return true;
      });
    }
    return least;
  }

  /// No word is broken over two lines, and no label is cut.
  void unbroken(WidgetTester tester, String label) {
    final Finder words = find.descendant(
      of: find.byWidgetPredicate((w) => w is PillButton && w.label == label),
      matching: find.text(label),
    );
    for (final Element e in words.evaluate()) {
      final RenderParagraph text = tester.renderObject(
        find.descendant(
          of: find.byWidget(e.widget),
          matching: find.byType(RichText),
        ),
      );
      final int lines = text
          .getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: label.length),
          )
          .map((box) => box.top)
          .toSet()
          .length;
      expect(lines, 1, reason: label);
    }
  }

  /// [label] is whole on the screen and takes a press.
  void pressable(WidgetTester tester, String label, Size size) {
    final Finder button = find.byWidgetPredicate(
      (w) => w is PillButton && w.label == label,
    );
    expect(button.hitTestable(), findsOneWidget, reason: label);
    final Rect at = tester.getRect(button);
    expect(at.bottom, lessThanOrEqualTo(size.height), reason: label);
    expect(at.left, greaterThanOrEqualTo(0), reason: label);
    expect(at.right, lessThanOrEqualTo(size.width), reason: label);
    expect(at.height, greaterThanOrEqualTo(64), reason: label);
    unbroken(tester, label);
  }

  /// No line of text in a row is cut or wider than the phone.
  void whole(WidgetTester tester, Size size) {
    expect(tester.takeException(), isNull);
    expect(smallest(), greaterThanOrEqualTo(13));
    for (final Finder part in <Finder>[
      find.byType(LeadingFigure),
      find.byType(RunRows),
    ]) {
      for (final Element e in part.evaluate()) {
        final Rect at = tester.getRect(find.byWidget(e.widget));
        expect(at.left, greaterThanOrEqualTo(0));
        expect(at.right, lessThanOrEqualTo(size.width));
      }
    }
    for (final Element e
        in find
            .descendant(
              of: find.byType(LeadingFigure),
              matching: find.byType(RichText),
            )
            .evaluate()) {
      expect((e.renderObject! as RenderParagraph).didExceedMaxLines, isFalse);
    }
  }

  final PlannedSession reps = liveSession(SessionKind.threshold, 8000);
  final PlannedSession easy = liveSession(SessionKind.easy, 5000);

  Future<void> ran(WidgetTester tester, LiveRun run, int seconds) async {
    run.beat(const HeartReading(168));
    await run.run(tester, Duration(seconds: seconds));
  }

  Future<void> pause(WidgetTester tester, LiveRun run) async {
    await ran(tester, run, 540);
    await tester.tap(find.text('Pause'));
    await tester.pump(const Duration(milliseconds: 300));
  }

  final Map<
    String,
    (
      PlannedSession?,
      double?,
      LiveRun Function(),
      Future<void> Function(WidgetTester, LiveRun),
      List<String>,
    )
  >
  states =
      <
        String,
        (
          PlannedSession?,
          double?,
          LiveRun Function(),
          Future<void> Function(WidgetTester, LiveRun),
          List<String>,
        )
      >{
        'the warm-up of a session': (
          reps,
          null,
          LiveRun.new,
          (t, r) => ran(t, r, 60),
          <String>['Pause', 'Skip'],
        ),
        'a rep': (
          reps,
          null,
          LiveRun.new,
          (t, r) => ran(t, r, 1500),
          <String>['Pause', 'Skip rep'],
        ),
        'a free run': (
          null,
          null,
          LiveRun.new,
          (t, r) => ran(t, r, 540),
          <String>['Pause', 'Lap'],
        ),
        'a race': (
          null,
          21097.5,
          LiveRun.new,
          (t, r) => ran(t, r, 540),
          <String>['Pause', 'Lap'],
        ),
        'waiting for GPS': (
          easy,
          null,
          () => LiveRun(acquireAfter: const Duration(minutes: 5)),
          (t, r) => t.pump(const Duration(milliseconds: 100)),
          <String>['Pause', 'Lap'],
        ),
        'no signal': (
          easy,
          null,
          () => LiveRun(lasting: const Duration(minutes: 9)),
          (t, r) async {
            await ran(t, r, 540);
            await r.silence(t, const Duration(seconds: 40));
          },
          <String>['Pause', 'Lap'],
        ),
        'paused': (
          easy,
          null,
          LiveRun.new,
          pause,
          <String>['Resume', 'Finish'],
        ),
        'saving': (
          easy,
          null,
          LiveRun.new,
          (t, r) async {
            await pause(t, r);
            r.saving = Completer<void>();
            await t.tap(find.text('Finish'));
            await t.pump(const Duration(milliseconds: 300));
          },
          <String>['Resume', 'Finish'],
        ),
        for (final RecorderProblem problem in RecorderProblem.values)
          'stopped by ${problem.name}': (
            easy,
            null,
            () => LiveRun(failsWith: problem),
            (t, r) => t.pump(const Duration(milliseconds: 100)),
            <String>['Close'],
          ),
      };

  for (final (Size size, double text) in phones) {
    final String phone =
        '${size.width.toInt()} by ${size.height.toInt()} at $text';

    states.forEach((name, state) {
      final (session, race, recorder, drive, buttons) = state;
      testWidgets('$name, $phone', (tester) async {
        final LiveRun run = recorder();
        await open(
          tester,
          RecordingScreen(
            recorder: run,
            plannedSession: session,
            raceMeters: race,
            paces: livePaces,
            onCancel: () {},
          ),
          size,
          text,
        );
        await drive(tester, run);
        await tester.pump(const Duration(milliseconds: 15));
        await tester.pump(const Duration(milliseconds: 15));
        whole(tester, size);
        for (final String button in buttons) {
          pressable(tester, button, size);
        }
        expect(find.byTooltip('Cancel run').hitTestable(), findsOneWidget);

        // Top to bottom, for whatever is under the fold.
        final Finder lists = find.byType(Scrollable);
        for (int i = 0; i < lists.evaluate().length; i++) {
          for (int page = 0; page < 6; page++) {
            await tester.drag(
              lists.at(i),
              const Offset(0, -260),
              warnIfMissed: false,
            );
            await tester.pump(const Duration(milliseconds: 15));
            await tester.pump(const Duration(milliseconds: 15));
            whole(tester, size);
          }
        }
        for (final String button in buttons) {
          pressable(tester, button, size);
        }
        run.saving?.complete();
        run.saving = null;
        await run.stop();
        await tester.pump(const Duration(seconds: 1));
      });
    });

    for (final (String name, PlannedSession? session, double? race)
        in <(String, PlannedSession?, double?)>[
          ('a session', reps, null),
          ('a free run', null, null),
          ('a race', null, 21097.5),
        ]) {
      testWidgets('about to start $name, $phone', (tester) async {
        bool started = false;
        await open(
          tester,
          RunStartScreen(
            onStart: () => started = true,
            onCancel: () {},
            plannedSession: session,
            paces: livePaces,
            initialRaceMeters: race,
            onRaceChanged: (_) {},
            onSpokenCues: (_) {},
            locate: () async => StartFix.at(
              RunPoint(
                latitude: 53.8,
                longitude: -1.55,
                accuracyMeters: 6,
                timestamp: DateTime(2026, 12, 23, 7),
              ),
            ),
          ),
          size,
          text,
        );
        await tester.pump(const Duration(milliseconds: 300));
        whole(tester, size);
        final String start = race == null ? 'Start' : 'Start the race';
        pressable(tester, start, size);
        expect(find.byTooltip('Not now').hitTestable(), findsOneWidget);
        expect(find.text('Cues off').hitTestable(), findsOneWidget);

        await tester.tap(find.text(start));
        await tester.pump(const Duration(milliseconds: 300));
        whole(tester, size);
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 2));
        expect(started, isTrue);
      });
    }
  }
}
