import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/date_sheet.dart';
import 'package:mgk_run/src/features/coaching/data/coach_service.dart';
import 'package:mgk_run/src/features/coaching/domain/goal_draft.dart';
import 'package:mgk_run/src/features/coaching/domain/intake_slots.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
import 'package:mgk_run/src/features/coaching/presentation/onboarding_controller.dart';
import 'package:mgk_run/src/features/coaching/presentation/onboarding_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_answers.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../plates/plate.dart' show loadInter;
import 'support/plan_setup.dart';

/// Each answer is shown as it was understood, where it was given, and put right
/// there or on the summary (ADR-0056).
const String kLongQuestion =
    'That is a solid start. How many days a week do you want to run, and which '
    'ones suit you?';

void main() {
  setUpAll(loadInter);

  final now = DateTime(2026, 9, 30);
  final race = DateTime(2027, 3, 7);

  OnboardingController controllerOf(
    List<IntakeSlots> turns, {
    IntakeSlots initial = const IntakeSlots(shape: PlanShape.block),
  }) {
    final c = OnboardingController(
      coach: ScriptedCoach(turns),
      now: () => now,
      initialSlots: initial,
    );
    addTearDown(c.dispose);
    return c;
  }

  group('the answers, as the conversation goes', () {
    test('each belongs to the reply it was understood in', () async {
      final c = controllerOf(<IntakeSlots>[
        const IntakeSlots(),
        IntakeSlots(goalDistanceMeters: 21097.5, eventDate: race),
        // The model returns what it read before along with what is new.
        IntakeSlots(
          goalDistanceMeters: 21097.5,
          eventDate: race,
          currentWeeklyMeters: 32000,
        ),
        const IntakeSlots(),
      ]);
      await c.start();
      await c.send('A half on 7 March');
      await c.send('32k a week');
      await c.send('What is a time trial?');

      final replies = c.messages.where((m) => !m.isUser).toList();
      expect(c.heardIn(replies[0]), isEmpty);
      expect(c.heardIn(replies[1]), <PlanAnswer>[
        PlanAnswer.goal,
        PlanAnswer.race,
      ]);
      expect(c.heardIn(replies[2]), <PlanAnswer>[PlanAnswer.weekly]);
      expect(c.heardIn(replies[3]), isEmpty, reason: 'nothing was understood');
    });

    test('a correction is not undone by the model reading the old message '
        'again, and gives way to something new', () async {
      final c = controllerOf(<IntakeSlots>[
        const IntakeSlots(),
        const IntakeSlots(currentWeeklyMeters: 23000), // misheard 32
        const IntakeSlots(
          currentWeeklyMeters: 23000,
          longestRecentMeters: 12000,
        ),
        const IntakeSlots(currentWeeklyMeters: 35000),
      ]);
      await c.start();
      await c.send('32k a week');
      c.correct(
        PlanAnswer.weekly,
        (s) => withAnswer(
          s,
          PlanAnswer.weekly,
          const IntakeSlots(currentWeeklyMeters: 32000),
        ),
      );
      expect(c.wasCorrected(PlanAnswer.weekly), isTrue);

      await c.send('Longest was 12');
      expect(c.slots.currentWeeklyMeters, 32000);
      expect(c.slots.longestRecentMeters, 12000);
      expect(c.wasCorrected(PlanAnswer.weekly), isTrue);

      await c.send('Actually nearer 35 a week');
      expect(c.slots.currentWeeklyMeters, 35000);
      expect(c.wasCorrected(PlanAnswer.weekly), isFalse);
    });

    test('a race taken out stays out, and can be put back', () async {
      final near = DateTime(2026, 10, 21);
      final c = controllerOf(<IntakeSlots>[
        const IntakeSlots(),
        IntakeSlots(goalDistanceMeters: 10000, eventDate: near),
        IntakeSlots(
          shape: PlanShape.block,
          goalDistanceMeters: 10000,
          eventDate: near,
          currentWeeklyMeters: 30000,
        ),
      ]);
      await c.start();
      await c.send('A 10k on 21 October');
      c.removeRace();
      expect(c.raceRemoved, isTrue);
      expect(c.slots.eventDate, isNull);
      expect(c.slots.shape, PlanShape.horizon);

      await c.send('30k a week');
      expect(
        c.slots.eventDate,
        isNull,
        reason: 'heard before it was taken out',
      );
      expect(c.slots.shape, PlanShape.horizon);
      expect(c.slots.currentWeeklyMeters, 30000);
      expect(c.raceRemoved, isTrue);

      c.setRace(race);
      expect(c.raceRemoved, isFalse);
      expect(c.slots.eventDate, race);
      expect(c.slots.shape, PlanShape.block);
    });

    test('a turn that failed can be asked again without typing it again, and a '
        'refusal cannot', () async {
      final coach = ScriptedCoach(<IntakeSlots>[
        const IntakeSlots(),
        const IntakeSlots(currentWeeklyMeters: 32000),
      ]);
      final c = OnboardingController(coach: coach, now: () => now);
      addTearDown(c.dispose);
      await c.start();
      coach.fails = const CoachException('The coach could not be reached.');
      await c.send('32k a week');
      expect(c.error, isNotNull);
      expect(c.canRetry, isTrue);

      await c.retry();
      expect(c.error, isNull);
      expect(c.slots.currentWeeklyMeters, 32000);
      expect(c.messages.where((m) => m.isUser), hasLength(1));

      coach.fails = const CoachNotEntitledException();
      await c.send('And 12 at most');
      expect(c.error, const CoachNotEntitledException().message);
      expect(c.canRetry, isFalse);
    });

    test('a conversation that is over stays over', () async {
      final c = controllerOf(const <IntakeSlots>[
        IntakeSlots(),
      ], initial: const IntakeSlots(shape: PlanShape.log));
      await c.start();
      expect(c.isFinished, isTrue);
      c.correct(PlanAnswer.kind, (s) => asShape(s, PlanShape.horizon));
      expect(c.isComplete, isFalse);
      expect(c.isFinished, isTrue, reason: 'the summary asks for the rest');
    });
  });

  Future<void> pump(
    WidgetTester tester,
    OnboardingController c, {
    UnitSystem unit = UnitSystem.metric,
    Size size = const Size(393, 852),
    double text = 1,
    VoidCallback? onReview,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: OnboardingScreen(
          controller: c,
          now: () => now,
          unit: unit,
          onExit: () {},
          onReview: onReview ?? () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> say(WidgetTester tester, String words) async {
    await tester.enterText(find.byType(TextField), words);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
  }

  group('on the page', () {
    testWidgets('an answer is shown as understood, said aloud, and put right '
        'where it stands', (tester) async {
      final semantics = tester.ensureSemantics();
      final c = controllerOf(<IntakeSlots>[
        const IntakeSlots(),
        const IntakeSlots(currentWeeklyMeters: 23000),
      ]);
      await pump(tester, c);
      expect(find.text('What I heard'), findsNothing);

      await say(tester, '32k a week');
      expect(find.text('Weekly distance now'), findsOneWidget);
      expect(find.text('23 km'), findsOneWidget);
      final heard = tester.getSemantics(find.text('What I heard'));
      expect(heard.label, 'What I heard. Weekly distance now, 23 km.');
      expect(heard.flagsCollection.isLiveRegion, isTrue);

      await tester.tap(find.text('23 km'));
      await tester.pumpAndSettle();
      expect(find.byType(SheetHandle), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '32');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('32 km'), findsOneWidget);
      expect(find.text('You changed this.'), findsOneWidget);
      expect(c.slots.currentWeeklyMeters, 32000);
      semantics.dispose();
    });

    testWidgets(
      'a race too close is refused where it was heard, with both ways '
      'on',
      (tester) async {
        final c = controllerOf(<IntakeSlots>[
          const IntakeSlots(),
          IntakeSlots(
            goalDistanceMeters: 10000,
            eventDate: DateTime(2026, 10, 21),
          ),
        ]);
        await pump(tester, c);
        await say(tester, 'A 10k on 21 October');
        expect(find.text(kRaceTooCloseMessage), findsOneWidget);
        expect(find.text('Change the race').hitTestable(), findsOneWidget);
        expect(find.text('Build without a race').hitTestable(), findsOneWidget);

        await tester.tap(find.text('Build without a race'));
        await tester.pumpAndSettle();
        expect(find.text(kRaceTooCloseMessage), findsNothing);
        expect(find.text('No race'), findsOneWidget);
      },
    );

    testWidgets(
      'a date misheard as one that has been still opens the calendar',
      (tester) async {
        // The platform's picker throws when it is opened on a day outside its
        // range, and the form this came from handed it whatever was heard.
        final c = controllerOf(<IntakeSlots>[
          const IntakeSlots(),
          IntakeSlots(
            goalDistanceMeters: 10000,
            eventDate: DateTime(2026, 3, 7),
          ),
        ]);
        await pump(tester, c);
        await say(tester, 'A 10k on 7 March');
        expect(
          find.text('Race day has to be after today. Pick a later date.'),
          findsOneWidget,
        );
        await tester.tap(find.text('Race day'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(DateSheet), findsOneWidget);
      },
    );

    for (final (String kind, String question) in const <(String, String)>[
      ('a long', kLongQuestion),
      ('a short', 'And your longest recent run?'),
    ]) {
      testWidgets('$kind question is all in view above the message box on the '
          'smallest phone in large text', (tester) async {
        final c = OnboardingController(
          coach: ScriptedCoach(
            <IntakeSlots>[
              const IntakeSlots(),
              IntakeSlots(goalDistanceMeters: 21097.5, eventDate: race),
            ],
            replies: <String>['Which race is it, and when?', question],
          ),
          now: () => now,
          initialSlots: const IntakeSlots(shape: PlanShape.block),
        );
        addTearDown(c.dispose);
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pump(tester, c);
        tester.view.physicalSize = const Size(320, 568);
        await tester.pumpAndSettle();
        await say(tester, 'A half on 7 March');

        final Rect asked = tester.getRect(find.text(question));
        expect(
          asked.bottom,
          lessThanOrEqualTo(tester.getRect(find.byType(MessageComposer)).top),
        );
        expect(asked.top, greaterThanOrEqualTo(0));
      });
    }

    testWidgets('the keyboard reaches a line and opens it', (tester) async {
      final c = controllerOf(<IntakeSlots>[
        const IntakeSlots(),
        const IntakeSlots(currentWeeklyMeters: 23000),
      ]);
      await pump(tester, c);
      await say(tester, '32k a week');
      bool opened = false;
      for (int i = 0; i < 8 && !opened; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focus = FocusManager.instance.primaryFocus!.context!;
        if (find
            .ancestor(
              of: find.byElementPredicate((e) => e == focus),
              matching: find.byType(RuledTable),
            )
            .evaluate()
            .isEmpty) {
          continue;
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        opened = find.byType(SheetHandle).evaluate().isNotEmpty;
      }
      expect(opened, isTrue);
    });

    testWidgets(
      'with the keyboard up, what was just heard and the next question '
      'are both in view',
      (tester) async {
        for (final size in const <Size>[Size(393, 852), Size(320, 568)]) {
          final c = controllerOf(<IntakeSlots>[
            const IntakeSlots(),
            const IntakeSlots(goalDistanceMeters: 21097.5),
            const IntakeSlots(currentWeeklyMeters: 32000),
          ]);
          await pump(tester, c, size: size);
          await say(tester, 'A half');
          await tester.tap(find.byType(TextField));
          tester.view.viewInsets = FakeViewPadding(
            bottom: size.height < 600 ? 216 : 336,
          );
          await tester.pumpAndSettle();
          await say(tester, '32k a week');
          expect(find.text('32 km').hitTestable(), findsOneWidget);
          expect(find.text('Question 3?').hitTestable(), findsOneWidget);
          expect(find.byType(TextField).hitTestable(), findsOneWidget);
          tester.view.resetViewInsets();
          await tester.pumpWidget(const SizedBox());
        }
      },
    );
  });

  testWidgets('where there is no room for the keyboard and what was heard, the '
      'keyboard goes', (tester) async {
    for (final (Size size, double keyboard, bool stays)
        in const <(Size, double, bool)>[
          (Size(393, 852), 336, true),
          (Size(852, 393), 200, false),
        ]) {
      final c = controllerOf(<IntakeSlots>[
        const IntakeSlots(),
        const IntakeSlots(goalDistanceMeters: 21097.5),
      ]);
      await pump(tester, c, size: size);
      await tester.tap(find.byType(TextField));
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await tester.pumpAndSettle();
      // Through the button: the keyboard's own send key always puts it away.
      await tester.enterText(find.byType(TextField), 'A half');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.arrow_upward));
      await tester.pumpAndSettle();
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.focusNode.hasFocus, stays, reason: '$size');
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.text('Half marathon').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  group('put right on its own', () {
    testWidgets('a figure in miles left alone is left exactly as it was', (
      tester,
    ) async {
      final c = await pumpSummary(
        tester,
        const IntakeSlots(shape: PlanShape.horizon, currentWeeklyMeters: 40000),
        now: now,
        unit: UnitSystem.imperial,
      );
      expect(find.text('24.9 mi'), findsOneWidget);
      await tester.tap(find.text('Weekly distance now'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(c.slots.currentWeeklyMeters, 40000);

      await tester.tap(find.text('Weekly distance now'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '30');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(c.slots.currentWeeklyMeters, closeTo(48280, 1));
      expect(find.text('30 mi'), findsOneWidget);
    });

    testWidgets('a time can be past an hour, and half a race is not saved', (
      tester,
    ) async {
      final c = await pumpSummary(
        tester,
        const IntakeSlots(shape: PlanShape.horizon),
        now: now,
      );
      await tester.tap(find.text('Recent race or time trial'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '21.1');
      await tester.pumpAndSettle();
      expect(find.text('Give your time as well.'), findsOneWidget);
      expect(pill(tester, 'Save').onPressed, isNull);
      await tester.enterText(find.byType(TextField).last, '1:45:00');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(c.slots.timeTrialDuration, const Duration(hours: 1, minutes: 45));
      expect(find.text('Half marathon in 1:45:00'), findsOneWidget);
    });

    testWidgets('a weekly run is added, changed and taken away', (
      tester,
    ) async {
      final c = await pumpSummary(
        tester,
        const IntakeSlots(shape: PlanShape.rhythm),
        now: now,
      );
      await tester.tap(find.text('Every week'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a run'));
      await tester.pumpAndSettle();
      expect(pill(tester, 'Done').onPressed, isNull, reason: 'it has no day');
      await tester.enterText(find.byType(TextField).first, 'parkrun');
      await tester.tap(find.text('Sat'));
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final PlanCommitment run = c.slots.commitments!.single;
      expect((run.label, run.weekday), ('parkrun', DateTime.saturday));
      expect(run.distanceMeters, isNull);

      await tester.tap(find.text('parkrun, Saturdays'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('parkrun, Saturdays').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove it'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(c.slots.commitments, isEmpty);
    });

    testWidgets('another kind of plan drops what would make it this one', (
      tester,
    ) async {
      final c = await pumpSummary(
        tester,
        IntakeSlots(
          shape: PlanShape.block,
          goalDistanceMeters: 21097.5,
          eventDate: race,
          currentWeeklyMeters: 30000,
          longestRecentMeters: 12000,
          daysPerWeek: 3,
        ),
        now: now,
      );
      await tester.tap(find.text('For a race'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('I want to keep a routine'));
      await tester.pumpAndSettle();
      expect(find.text('A routine'), findsOneWidget);
      expect(find.text('Race day'), findsNothing);
      expect(shapeOf(profileFrom(c.slots)), PlanShape.rhythm);
      expect(c.slots.currentWeeklyMeters, 30000);
    });
  });

  const sizes = <(Size, double)>[
    (Size(393, 852), 1),
    (Size(320, 568), 1),
    (Size(320, 568), 1.5),
    (Size(430, 932), 1.5),
    (Size(852, 393), 1),
    (Size(852, 393), 1.5),
  ];

  void bothInView(WidgetTester tester, Size size, String why) {
    expect(tester.takeException(), isNull, reason: why);
    for (final label in <String>['Change the race', 'Build without a race']) {
      final Finder button = find.widgetWithText(PillButton, label);
      expect(button.hitTestable(), findsOneWidget, reason: why);
      final Rect at = tester.getRect(button);
      expect(at.height, greaterThanOrEqualTo(44));
      expect(at.top, greaterThanOrEqualTo(0));
      expect(at.bottom, lessThanOrEqualTo(size.height));
      expect(at.right, lessThanOrEqualTo(size.width));
    }
  }

  for (final (Size size, double text) in sizes) {
    final why = '$size, text x$text';

    testWidgets('both ways on from a refused race are in view as it is heard, '
        'at $why', (tester) async {
      final c = controllerOf(<IntakeSlots>[
        const IntakeSlots(),
        IntakeSlots(
          goalDistanceMeters: 10000,
          eventDate: DateTime(2026, 10, 21),
        ),
      ]);
      await pump(tester, c, size: size, text: text);
      await say(tester, 'A 10k on 21 October');
      bothInView(tester, size, why);
      // The composer's edge does not cut the lower one.
      expect(
        tester.getRect(find.widgetWithText(PillButton, 'Build without a race')),
        predicate<Rect>(
          (r) => r.bottom <= tester.getRect(find.byType(MessageComposer)).top,
        ),
        reason: why,
      );
    });

    testWidgets('and on the summary, with the reason beside them, at $why', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpSummary(
        tester,
        IntakeSlots(
          shape: PlanShape.block,
          goalDistanceMeters: 10000,
          eventDate: DateTime(2026, 10, 21),
          currentWeeklyMeters: 30000,
          longestRecentMeters: 12000,
          daysPerWeek: 4,
          timeTrialDistanceMeters: 5000,
          timeTrialDuration: const Duration(minutes: 25),
        ),
        now: now,
        size: size,
      );
      bothInView(tester, size, why);
      expect(
        tester.getRect(find.text(kRaceTooCloseMessage)).bottom,
        lessThanOrEqualTo(
          tester
              .getRect(find.widgetWithText(PillButton, 'Change the race'))
              .top,
        ),
        reason: why,
      );
    });
  }

  testWidgets('a race too far for one build says what the plan will be', (
    tester,
  ) async {
    await pumpSummary(
      tester,
      IntakeSlots(
        shape: PlanShape.block,
        goalDistanceMeters: 42195,
        eventDate: DateTime(2027, 6, 27),
      ),
      now: now,
    );
    // Mon 5 October to Sun 27 June.
    expect(
      find.text(
        'Your race is a long way off, so the plan is 38 weeks: 14 easy base '
        'weeks, then a 24-week build.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a line that grows as it is put right does not push the question '
      'off the end', (tester) async {
    final c = controllerOf(<IntakeSlots>[
      const IntakeSlots(),
      const IntakeSlots(goalDistanceMeters: 21097.5),
      const IntakeSlots(currentWeeklyMeters: 23000),
    ]);
    await pump(tester, c, size: const Size(393, 520));
    await say(tester, 'A half');
    await say(tester, '32k a week');
    c.correct(
      PlanAnswer.weekly,
      (s) => withAnswer(
        s,
        PlanAnswer.weekly,
        const IntakeSlots(currentWeeklyMeters: 32000),
      ),
    );
    await tester.pumpAndSettle();
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    expect(scroll.position.extentAfter, 0);
  });
}
