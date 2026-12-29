import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/coaching/data/supabase_coach.dart';
import 'package:mgk_lift/src/features/coaching/data/supabase_coach_memory.dart';
import 'package:mgk_lift/src/features/coaching/domain/coach.dart';
import 'package:mgk_lift/src/features/coaching/domain/coach_memory.dart';
import 'package:mgk_lift/src/features/coaching/domain/coach_questions.dart';
import 'package:mgk_lift/src/features/coaching/presentation/ai_consent_sheet.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_conversation.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_history_sheet.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_memory_screen.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// The conversation in Lift's look (piece L6 of docs/lift-3.0.0.md).

final DateTime _now = DateTime(2027, 1, 14, 18);

CoachTurn _turn(
  String id,
  String body, {
  bool fromCoach = false,
  DateTime? at,
  CoachAsk? ask,
}) => CoachTurn(
  id: id,
  body: body,
  fromCoach: fromCoach,
  at: at ?? _now,
  ask: ask,
);

/// Fails until told otherwise.
class _Patchy implements CoachService {
  bool up = false;
  final List<String> asked = <String>[];
  final Set<String> askedIn = <String>{};

  @override
  Future<String> ask(String message, {required String conversationId}) async {
    asked.add(message);
    askedIn.add(conversationId);
    if (!up) throw const CoachException(CoachFailure.unavailable);
    return 'Landmine press.';
  }
}

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(393, 852),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget screen(
    List<CoachTurn> turns, {
    CoachService? coach,
    CoachQuestions? questions,
  }) => CoachScreen(
    coach: coach ?? FakeCoach(),
    transcript: FakeCoachTranscript(turns: turns, openId: 'lift:open'),
    questions: questions,
    asTab: true,
    now: _now,
  );

  Rect turn(WidgetTester tester, String text) =>
      tester.getRect(find.widgetWithText(ConversationTurn, text));

  Future<void> send(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
  }

  testWidgets("the lifter's words are a white block on the right, the coach's "
      'are text across the ground', (tester) async {
    final long = 'word ' * 40;
    await pump(
      tester,
      screen(<CoachTurn>[
        _turn('a', long),
        _turn('b', 'Then rest.', fromCoach: true),
      ]),
    );
    final block = find.descendant(
      of: find.widgetWithText(ConversationTurn, long),
      matching: find.byType(DecoratedBox),
    );
    expect(tester.getRect(block).right, 393 - AppSpacing.screen);
    expect(tester.getRect(block).width, lessThanOrEqualTo(393 * 0.75));
    expect(
      (tester.widget<DecoratedBox>(block).decoration as BoxDecoration).color,
      AppColors.textPrimary,
    );

    expect(turn(tester, 'Then rest.').left, AppSpacing.screen);
    expect(
      find.descendant(
        of: find.widgetWithText(ConversationTurn, 'Then rest.'),
        matching: find.byType(DecoratedBox),
      ),
      findsNothing,
    );
  });

  testWidgets('a day is named once, above the first thing said on it', (
    tester,
  ) async {
    await pump(
      tester,
      screen(<CoachTurn>[
        _turn('a', 'One', at: DateTime(2027, 1, 13, 23, 50)),
        _turn('b', 'Two', at: DateTime(2027, 1, 13, 23, 55), fromCoach: true),
        _turn('c', 'Three', at: DateTime(2027, 1, 14, 0, 5)),
      ]),
    );
    expect(find.text('YESTERDAY'), findsOneWidget);
    expect(find.text('TODAY'), findsOneWidget);
    final today = tester.getRect(find.text('TODAY'));
    expect(today.top, greaterThan(turn(tester, 'Two').top));
    expect(today.bottom, lessThan(turn(tester, 'Three').top));
  });

  testWidgets('a long conversation opens on its latest turn, and stays on it', (
    tester,
  ) async {
    await pump(
      tester,
      screen(<CoachTurn>[
        for (var i = 0; i < 20; i++)
          _turn('t$i', 'Turn $i. ${'More of it. ' * 6}', fromCoach: i.isOdd),
        _turn('last', 'The latest thing said.', fromCoach: true),
      ], coach: FakeCoach(reply: 'And the newest.')),
      size: const Size(320, 568),
    );
    final field = tester.getRect(find.byType(ConversationField));
    expect(
      turn(tester, 'The latest thing said.').top,
      greaterThan(CoachHeading.heightOf(asTab: true)),
    );
    expect(
      turn(tester, 'The latest thing said.').bottom,
      lessThanOrEqualTo(field.top),
    );

    await send(tester, 'And now?');
    expect(
      turn(tester, 'And the newest.').bottom,
      lessThanOrEqualTo(field.top),
    );
    expect(turn(tester, 'And the newest.').top, greaterThan(64));
  });

  testWidgets('a failed turn keeps the question, says why, and can be asked '
      'again', (tester) async {
    final coach = _Patchy();
    await pump(tester, screen(<CoachTurn>[_turn('a', 'Hi')], coach: coach));
    await send(tester, 'What instead?');

    expect(find.text('What instead?'), findsOneWidget);
    expect(
      find.widgetWithText(
        ConversationFailure,
        CoachFailure.unavailable.message,
      ),
      findsOneWidget,
    );
    expect(
      tester.getRect(find.byType(ConversationFailure)).top,
      greaterThanOrEqualTo(turn(tester, 'What instead?').bottom - 1),
    );

    coach.up = true;
    await send(tester, 'What instead?');
    expect(coach.asked, <String>['What instead?', 'What instead?']);
    expect(coach.askedIn, <String>{'lift:open'});
    expect(find.byType(ConversationFailure), findsNothing);
    expect(find.text('Landmine press.'), findsOneWidget);
  });

  testWidgets('"Try again" sends the same question, without saying it twice', (
    tester,
  ) async {
    final coach = _Patchy();
    await pump(tester, screen(<CoachTurn>[_turn('a', 'Hi')], coach: coach));
    await send(tester, 'What instead?');
    await tester.enterText(find.byType(TextField), 'Half a thou');

    // Still down: it says so again, and can be tried again.
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('What instead?'), findsOneWidget);
    expect(find.byType(ConversationFailure), findsOneWidget);

    coach.up = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(coach.asked, List<String>.filled(3, 'What instead?'));
    expect(coach.askedIn, <String>{'lift:open'});
    expect(find.text('What instead?'), findsOneWidget);
    expect(find.text('Landmine press.'), findsOneWidget);
    expect(find.byType(ConversationFailure), findsNothing);
    expect(find.text('Try again'), findsNothing);
    // What was being written is still there.
    expect(find.text('Half a thou'), findsOneWidget);
  });

  testWidgets('"Try again" is offered only where it could go differently', (
    tester,
  ) async {
    for (final failure in CoachFailure.values) {
      await tester.pumpWidget(const SizedBox.shrink());
      await pump(
        tester,
        screen(<CoachTurn>[
          _turn('a', 'Hi'),
        ], coach: FakeCoach(failWith: failure)),
      );
      await send(tester, 'What instead?');
      expect(find.text(failure.message), findsOneWidget);
      expect(
        find.text('Try again'),
        failure == CoachFailure.serverError ||
                failure == CoachFailure.unavailable
            ? findsOneWidget
            : findsNothing,
        reason: failure.name,
      );
    }
  });

  testWidgets('a question asked for the lifter leaves what they were writing', (
    tester,
  ) async {
    final questions = CoachQuestions();
    addTearDown(questions.dispose);
    final coach = FakeCoach();
    await pump(
      tester,
      screen(<CoachTurn>[_turn('a', 'Hi')], coach: coach, questions: questions),
    );
    await tester.enterText(find.byType(TextField), 'Half a thou');
    questions.ask('Why has my bench stalled?');
    await tester.pumpAndSettle();
    expect(coach.asked, <String>['Why has my bench stalled?']);
    expect(find.text('Half a thou'), findsOneWidget);

    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(coach.asked.last, 'Half a thou');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  testWidgets('back in the app inside half an hour, the conversation goes on; '
      'after it, the next thing said starts another', (tester) async {
    for (final (Duration away, bool goesOn) in const <(Duration, bool)>[
      (Duration(minutes: 20), true),
      (Duration(minutes: 31), false),
    ]) {
      final coach = FakeCoach();
      await tester.pumpWidget(const SizedBox.shrink());
      await pump(
        tester,
        screen(<CoachTurn>[
          _turn('a', 'Before', at: DateTime.now().subtract(away)),
        ], coach: coach),
      );
      for (final state in const <AppLifecycleState>[
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      // What was said stays on screen either way.
      expect(find.text('Before'), findsOneWidget);
      await send(tester, 'After');
      expect(coach.askedIn.single == 'lift:open', goesOn, reason: '$away');
    }
  });

  testWidgets('a value asked for is chosen on a wheel, or declined', (
    tester,
  ) async {
    final coach = FakeCoach();
    final turns = <CoachTurn>[
      _turn('a', 'What do you weigh?', fromCoach: true, ask: CoachAsk.weightKg),
    ];
    await pump(tester, screen(turns, coach: coach));
    await tester.drag(find.text('80 kg'), const Offset(0, -88));
    await tester.pumpAndSettle();
    await tester.tap(find.text('THAT IS ME'));
    await tester.pumpAndSettle();
    expect(coach.asked, <String>['82 kg']);
    expect(find.byType(ConversationWheel), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await pump(tester, screen(turns, coach: coach));
    await tester.tap(find.text('Prefer not to say'));
    await tester.pumpAndSettle();
    expect(coach.asked.last, 'Prefer not to say');
  });

  group('fits', () {
    for (final (String what, Size size, double scale)
        in const <(String, Size, double)>[
          ('320 by 568', Size(320, 568), 1),
          ('twice the text size', Size(390, 844), 2),
          ('320 by 568 at twice the text size', Size(320, 568), 2),
        ]) {
      testWidgets('$what, with a long question, a long reply, tags and a '
          'wheel', (tester) async {
        final question = 'My shoulder hurts on every press I try. ' * 8;
        final reply = 'Swap the overhead work for a landmine press. ' * 20;
        for (final last in <CoachTurn>[
          CoachTurn(
            id: 'c',
            body: 'Which?',
            fromCoach: true,
            at: _now,
            suggestions: const <String>[
              'A landmine or a corner to put the end of a bar in',
              'Neither',
            ],
          ),
          _turn('c', 'Weight?', fromCoach: true, ask: CoachAsk.weightKg),
        ]) {
          await tester.pumpWidget(const SizedBox.shrink());
          await pump(
            tester,
            screen(<CoachTurn>[
              _turn('a', question),
              _turn('b', reply, fromCoach: true),
              last,
            ]),
            size: size,
            scale: scale,
          );
          expect(tester.takeException(), isNull);
        }
        for (final said in <String>[question, reply]) {
          final box = tester.getRect(
            find.descendant(
              of: find.widgetWithText(ConversationTurn, said),
              matching: find.byType(SelectableText),
            ),
          );
          expect(box.left, greaterThanOrEqualTo(AppSpacing.screen));
          expect(box.right, lessThanOrEqualTo(size.width - AppSpacing.screen));
        }
      });

      testWidgets("$what, on the coach's other screens", (tester) async {
        final past = <CoachConversationSummary>[
          for (var i = 0; i < 6; i++)
            CoachConversationSummary(
              id: 'lift:$i',
              startedAt: _now,
              lastTurnAt: _now.subtract(Duration(days: i)),
              turns: 12,
              opening: 'Why has my bench stalled? Six sessions at 85 now.',
            ),
        ];
        for (final Widget child in <Widget>[
          for (final list in <List<CoachConversationSummary>>[
            past,
            const <CoachConversationSummary>[],
          ])
            Align(
              alignment: Alignment.bottomCenter,
              child: PastConversationsSheet(
                transcript: FakeCoachTranscript(past: list),
                now: _now,
              ),
            ),
          PastConversationScreen(
            transcript: FakeCoachTranscript(),
            summary: past.first,
            now: _now,
          ),
          CoachMemoryScreen(
            store: FakeCoachMemory(
              memory: CoachMemory(summary: 'Trains. ' * 60, updatedAt: _now),
            ),
            now: _now,
          ),
          const Align(
            alignment: Alignment.bottomCenter,
            child: AiConsentSheet(),
          ),
        ]) {
          await tester.pumpWidget(const SizedBox.shrink());
          await pump(tester, child, size: size, scale: scale);
          expect(tester.takeException(), isNull, reason: '$child');
        }

        // Both answers are in reach without scrolling, and the same size.
        final yes = tester.getRect(find.text(AiConsentSheet.agreeLabel));
        final no = tester.getRect(find.text(AiConsentSheet.notNowLabel));
        expect(yes.bottom, lessThan(size.height));
        expect(yes.center.dy, moreOrLessEquals(no.center.dy, epsilon: 1));
      });
    }
  });
}
