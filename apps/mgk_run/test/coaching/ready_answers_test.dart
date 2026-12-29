// Answers to tap in the setup conversation: the distances for a goal, a
// calendar for race day and the seven days, under the question the coach says
// it asked. A tap is an answer in words, and what goes into the plan is what
// was tapped.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/data/coach_mappers.dart';
import 'package:mgk_run/src/features/coaching/domain/intake_conversation.dart';
import 'package:mgk_run/src/features/coaching/domain/intake_slots.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
import 'package:mgk_run/src/features/coaching/presentation/onboarding_controller.dart';
import 'package:mgk_run/src/features/coaching/presentation/onboarding_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_answers.dart';
import 'package:mgk_run/src/features/coaching/presentation/ready_answers.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// Says each turn in order, and keeps what it was sent.
class _Coach implements CoachClient {
  _Coach(this.turns);

  final List<IntakeTurn> turns;
  final List<List<IntakeMessage>> heard = <List<IntakeMessage>>[];
  final List<IntakeSlots> known = <IntakeSlots>[];
  Object? fails;
  int _n = 0;

  @override
  Future<IntakeTurn> intake({
    required IntakeSlots slots,
    required List<IntakeMessage> history,
  }) async {
    heard.add(List<IntakeMessage>.of(history));
    known.add(slots);
    if (fails case final Object error) {
      fails = null;
      throw error;
    }
    return turns[_n < turns.length ? _n++ : turns.length - 1];
  }
}

IntakeTurn _asks(String? asking, {IntakeSlots heard = const IntakeSlots()}) =>
    IntakeTurn(reply: 'A question?', extracted: heard, asking: asking);

void main() {
  final DateTime now = DateTime(2026, 10, 20, 9);

  OnboardingController controller(_Coach coach) {
    final c = OnboardingController(
      coach: coach,
      now: () => now,
      initialSlots: const IntakeSlots(shape: PlanShape.block),
    );
    addTearDown(c.dispose);
    return c;
  }

  IntakeSlots Function(IntakeSlots) days(Set<int> on) =>
      (s) => withAnswer(
        s,
        PlanAnswer.days,
        IntakeSlots(daysPerWeek: on.length, availableWeekdays: on),
      );

  group('which question was asked', () {
    test('is read from the reply, by the name of its slot', () {
      IntakeTurn from(Object? asking) => intakeTurnFromResponse(
        <String, dynamic>{'reply': 'Which days?', 'asking': asking},
      );
      expect(from('days_per_week').asking, 'days_per_week');
      // A coach that does not say, or says it badly, is one that did not.
      expect(from(null).asking, isNull);
      expect(from(7).asking, isNull);
    });

    test('is the answer the app calls by that name', () async {
      final c = controller(_Coach(<IntakeTurn>[_asks('days_per_week')]));
      await c.start();
      expect(c.asking, PlanAnswer.days);
    });

    test('is nothing from a coach that did not say, or said "done"', () async {
      for (final String? said in <String?>[null, 'done', 'the weather']) {
        final c = controller(_Coach(<IntakeTurn>[_asks(said)]));
        await c.start();
        expect(c.asking, isNull, reason: '$said');
      }
    });

    test('is over once it has been answered', () async {
      final c = controller(
        _Coach(<IntakeTurn>[_asks('days_per_week'), _asks(null)]),
      );
      await c.start();
      await c.send('Tuesdays and Sundays');
      expect(c.asking, isNull);
    });
  });

  group('a pick', () {
    test('is said to the coach in words, and kept as it was tapped', () async {
      final coach = _Coach(<IntakeTurn>[
        _asks('days_per_week'),
        // The coach reads the words back wrong: three days, not four.
        _asks(
          'weekly_volume',
          heard: const IntakeSlots(
            daysPerWeek: 3,
            availableWeekdays: <int>{2, 4, 6},
          ),
        ),
      ]);
      final c = controller(coach);
      await c.start();
      await c.pick(
        PlanAnswer.days,
        'Tuesday, Thursday, Saturday and Sunday',
        days(<int>{2, 4, 6, 7}),
      );

      expect(c.messages[1].isUser, isTrue);
      expect(c.messages[1].text, 'Tuesday, Thursday, Saturday and Sunday');
      // The coach was sent the words, and the days already in the slots.
      expect(coach.heard.last.last.text, c.messages[1].text);
      expect(coach.known.last.daysPerWeek, 4);
      // What it made of them is not taken.
      expect(c.slots.daysPerWeek, 4);
      expect(c.slots.availableWeekdays, <int>{2, 4, 6, 7});
      // It is shown under the reply that followed, as a typed answer is, and
      // not as something the runner had to put right.
      expect(c.heardIn(c.messages.last), contains(PlanAnswer.days));
      expect(c.wasCorrected(PlanAnswer.days), isFalse);
      expect(c.asking, PlanAnswer.weekly);
    });

    test('is not undone by the coach repeating itself later', () async {
      const IntakeSlots wrong = IntakeSlots(
        daysPerWeek: 3,
        availableWeekdays: <int>{2, 4, 6},
      );
      final c = controller(
        _Coach(<IntakeTurn>[
          _asks('days_per_week'),
          _asks('weekly_volume', heard: wrong),
          _asks('longest_run', heard: wrong),
        ]),
      );
      await c.start();
      await c.pick(PlanAnswer.days, 'Four days', days(<int>{2, 4, 6, 7}));
      await c.send('About 30k');
      expect(c.slots.daysPerWeek, 4);
    });

    test('gives way to something new the runner says afterwards', () async {
      final c = controller(
        _Coach(<IntakeTurn>[
          _asks('days_per_week'),
          _asks('weekly_volume'),
          _asks(
            'longest_run',
            heard: const IntakeSlots(
              daysPerWeek: 5,
              availableWeekdays: <int>{1, 2, 4, 6, 7},
            ),
          ),
        ]),
      );
      await c.start();
      await c.pick(PlanAnswer.days, 'Four days', days(<int>{2, 4, 6, 7}));
      await c.send('Actually add Mondays. And about 30k a week');
      expect(c.slots.daysPerWeek, 5);
    });

    test('survives a turn that failed and was asked again', () async {
      final coach = _Coach(<IntakeTurn>[
        _asks('days_per_week'),
        _asks('weekly_volume', heard: const IntakeSlots(daysPerWeek: 2)),
      ]);
      final c = controller(coach);
      await c.start();
      coach.fails = Exception('no signal');
      await c.pick(PlanAnswer.days, 'Four days', days(<int>{2, 4, 6, 7}));
      expect(c.error, isNotNull);
      expect(c.asking, isNull);
      await c.retry();
      expect(c.slots.daysPerWeek, 4);
      expect(c.messages.where((m) => m.isUser), hasLength(1));
    });
  });

  test('a week is said as a runner would say it', () {
    expect(daysSaid(<int>{6}), 'Saturday');
    expect(daysSaid(<int>{7, 2}), 'Tuesday and Sunday');
    expect(
      daysSaid(<int>{2, 4, 6, 7}),
      'Tuesday, Thursday, Saturday and Sunday',
    );
    expect(daysSaid(<int>{1, 2, 3, 4, 5, 6, 7}), 'Every day');
  });

  group('on the screen', () {
    Future<OnboardingController> pump(
      WidgetTester tester,
      List<IntakeTurn> turns,
    ) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(393, 852);
      addTearDown(tester.view.reset);
      final c = controller(_Coach(turns));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: OnboardingScreen(
            controller: c,
            now: () => now,
            onReview: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      return c;
    }

    testWidgets('the days are tapped and sent together', (tester) async {
      final c = await pump(tester, <IntakeTurn>[
        _asks('days_per_week'),
        _asks('weekly_volume'),
      ]);
      expect(find.text('Or type your answer'), findsOneWidget);
      // Nothing to send until a day is tapped.
      expect(
        tester
            .widget<PillButton>(
              find.widgetWithText(PillButton, 'Tap the days you want to run'),
            )
            .onPressed,
        isNull,
      );
      for (final String day in <String>['Tue', 'Thu', 'Sat', 'Sun']) {
        await tester.tap(find.text(day));
        await tester.pump();
      }
      await tester.tap(find.text('Use these 4 days'));
      await tester.pumpAndSettle();

      expect(
        find.text('Tuesday, Thursday, Saturday and Sunday'),
        findsOneWidget,
      );
      expect(c.slots.availableWeekdays, <int>{2, 4, 6, 7});
      expect(c.slots.daysPerWeek, 4);
      // The next question is a figure: typed.
      expect(find.text('Tue'), findsNothing);
      expect(find.text('Type your answer'), findsOneWidget);
    });

    testWidgets('a distance is one tap', (tester) async {
      final c = await pump(tester, <IntakeTurn>[
        _asks('goal'),
        _asks('event_date'),
      ]);
      await tester.tap(find.text('Half'));
      await tester.pumpAndSettle();
      expect(find.text('A half marathon'), findsOneWidget);
      expect(c.slots.goalDistanceMeters, 21097.5);
      // And race day is a calendar away.
      expect(find.text('Pick the date'), findsOneWidget);
    });

    testWidgets('race day is picked on the calendar', (tester) async {
      final c = await pump(tester, <IntakeTurn>[
        _asks('event_date'),
        _asks('weekly_volume'),
      ]);
      await tester.tap(find.text('Pick the date'));
      await tester.pumpAndSettle();
      // It opens twelve weeks out, and that day is taken as it stands.
      await tester.tap(find.text('Choose Tue 12 Jan 2027'));
      // Twelve weeks on by the calendar, whatever the clocks did in between.
      await tester.pumpAndSettle();
      expect(c.slots.eventDate, DateTime(2027, 1, 12));
      expect(find.text('Tuesday 12 January 2027'), findsOneWidget);
    });

    testWidgets('they give way to the keyboard, and typing still answers', (
      tester,
    ) async {
      final c = await pump(tester, <IntakeTurn>[
        _asks('days_per_week'),
        _asks('weekly_volume', heard: const IntakeSlots(daysPerWeek: 3)),
      ]);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(find.text('Tue'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Three, any days');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(c.slots.daysPerWeek, 3);
    });

    testWidgets('a coach that does not say leaves only the field', (
      tester,
    ) async {
      await pump(tester, <IntakeTurn>[_asks(null)]);
      expect(find.byType(ReadyAnswers), findsNothing);
      expect(find.text('Type your answer'), findsOneWidget);
    });
  });
}
