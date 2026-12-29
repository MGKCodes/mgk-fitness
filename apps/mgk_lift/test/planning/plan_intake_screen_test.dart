import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_conversation.dart';
import 'package:mgk_lift/src/features/planning/domain/coach_planner.dart';
import 'package:mgk_lift/src/features/planning/domain/intake_flow.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_intake.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_builder.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_proposal.dart';
import 'package:mgk_lift/src/features/planning/presentation/plan_intake_screen.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';

import '../tracking/phone_sizes.dart';

/// A planner that extracts whatever it is told to, so a test can drive the
/// flow one field at a time instead of asserting against a fixed transcript.
class _Planner implements CoachPlanner {
  _Planner({this.extract = const PlanIntake(), this.reply = 'Noted.'});

  final PlanIntake extract;
  final String reply;

  @override
  Future<IntakeTurn> intake({
    required IntakeProgress progress,
    required List<PlannerTurn> history,
  }) async => IntakeTurn(reply: reply, extracted: extract);

  @override
  Future<PlanProposal> plan({
    required PlanIntake intake,
    required List<int> weekdays,
    required List<String> catalogue,
    List<String> violations = const <String>[],
    bool different = false,
  }) => throw UnimplementedError();

  @override
  Future<SwapProposal> swap({
    required String message,
    required Session session,
    bool fromPlan = false,
  }) => throw UnimplementedError();
}

/// Answers when it is told to, or not at all, and keeps what it was sent.
class _HeldPlanner extends _Planner {
  final Completer<IntakeTurn> turn = Completer<IntakeTurn>();
  List<PlannerTurn>? sent;

  @override
  Future<IntakeTurn> intake({
    required IntakeProgress progress,
    required List<PlannerTurn> history,
  }) {
    sent = history;
    return turn.future;
  }
}

const IntakeProgress _all = IntakeProgress(
  plan: PlanIntake(
    daysPerWeek: 4,
    equipment: 'A full gym',
    injuryNotes: 'none',
    goal: 'Get stronger',
  ),
);

Widget wrap(Widget child) => MaterialApp(home: child);

void main() {
  group('the options under the newest question', () {
    testWidgets('offer the field the flow is still missing', (tester) async {
      await tester.pumpWidget(
        wrap(
          PlanIntakeScreen(
            planner: _Planner(),
            opener: IntakeField.days.question,
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final o in IntakeField.days.options) {
        expect(find.text(o), findsOneWidget);
      }
    });

    testWidgets('follow what is answered, not what comes next in a list', (
      tester,
    ) async {
      // Somebody who says "4 days, home gym" in one sentence is asked about
      // injuries next, not equipment - the whole reason the flow returns the
      // first MISSING field rather than the next in a script.
      await tester.pumpWidget(
        wrap(
          PlanIntakeScreen(
            planner: _Planner(
              extract: const PlanIntake(
                daysPerWeek: 4,
                equipment: 'Home, with weights',
              ),
            ),
            opener: IntakeField.days.question,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('4 days'));
      await tester.pumpAndSettle();

      expect(find.text('Nothing to work around'), findsOneWidget);
      expect(find.text('A full gym'), findsNothing);
    });

    testWidgets('are gone while the lifter has spoken last', (tester) async {
      // Options hanging under somebody's own message offer to answer a
      // question that has not been asked yet.
      await tester.pumpWidget(
        wrap(
          PlanIntakeScreen(
            planner: _Planner(reply: ''),
            opener: IntakeField.days.question,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('4 days'));
      await tester.pumpAndSettle();

      expect(find.byType(ConversationTags), findsNothing);
    });

    testWidgets('a tapped option is sent verbatim', (tester) async {
      // The transcript is what the coach reads back, so it has to say what was
      // offered rather than a paraphrase of it. The planner extracts the
      // answer here so the options move on to the next field — left
      // unlearned, the same row would still be offered and the text would be
      // on screen twice for a reason that is not this one.
      await tester.pumpWidget(
        wrap(
          PlanIntakeScreen(
            planner: _Planner(extract: const PlanIntake(daysPerWeek: 5)),
            opener: IntakeField.days.question,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('5 or more'));
      await tester.pumpAndSettle();

      expect(find.text('5 or more'), findsOneWidget);
    });
  });

  group('skipping', () {
    testWidgets('a declined field is not asked again', (tester) async {
      // The coach extracts nothing from "prefer not to say", so without the
      // local decline the same question would come straight back.
      await tester.pumpWidget(
        wrap(
          PlanIntakeScreen(
            planner: _Planner(),
            initialKnown: const IntakeProgress(
              plan: PlanIntake(daysPerWeek: 4, injuryNotes: 'none'),
            ),
            opener: IntakeField.equipment.question,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Prefer not to say'));
      await tester.pumpAndSettle();

      // The question stays in the scrollback, because it was asked. What must
      // not happen is being asked it a second time: the options move on to the
      // goal, which is what is genuinely still missing.
      expect(find.text(IntakeField.equipment.question), findsOneWidget);
      for (final o in IntakeField.goal.options) {
        expect(find.text(o), findsOneWidget);
      }
    });

    testWidgets('days offers no way out, because a plan needs it', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          PlanIntakeScreen(
            planner: _Planner(),
            opener: IntakeField.days.question,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Prefer not to say'), findsNothing);
    });
  });

  group('the button', () {
    testWidgets('is absent while anything is still unknown', (tester) async {
      await tester.pumpWidget(
        wrap(
          PlanIntakeScreen(
            planner: _Planner(),
            opener: IntakeField.days.question,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('BUILD MY PLAN'), findsNothing);
    });

    testWidgets('appears the moment nothing is left to ask', (tester) async {
      // Not when the coach decides the conversation is over: somebody who has
      // answered enough should not have to keep chatting to get out.
      await tester.pumpWidget(
        wrap(
          PlanIntakeScreen(
            planner: _Planner(),
            initialKnown: const IntakeProgress(
              plan: PlanIntake(
                daysPerWeek: 4,
                equipment: 'A full gym',
                injuryNotes: 'none',
                goal: 'Get stronger',
              ),
            ),
            opener: 'That is everything I need.',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('BUILD MY PLAN'), findsOneWidget);
      expect(find.byType(ConversationTags), findsNothing);
    });

    testWidgets('does not wait on weekdays the shell already defaults', (
      tester,
    ) async {
      // PlanIntake.missing still names "which weekdays" for the coach to
      // extract from prose, and LiftShell._buildPlan defaults it when it is
      // absent. Gating the button on it as well, as PlanIntake.isComplete did,
      // left a lifter with a full progress bar and no way forward.
      await tester.pumpWidget(
        wrap(
          PlanIntakeScreen(
            planner: _Planner(),
            initialKnown: const IntakeProgress(
              plan: PlanIntake(
                daysPerWeek: 3,
                equipment: 'Bodyweight only',
                injuryNotes: 'none',
                goal: 'Build muscle',
              ),
            ),
            opener: 'Ready.',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('BUILD MY PLAN'), findsOneWidget);
    });
  });

  group('the bar', () {
    testWidgets('counts answers rather than position', (tester) async {
      await tester.pumpWidget(
        wrap(
          PlanIntakeScreen(
            planner: _Planner(),
            initialKnown: const IntakeProgress(
              plan: PlanIntake(daysPerWeek: 4, equipment: 'A full gym'),
            ),
            opener: IntakeField.injuries.question,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final bar = tester.widget<StepProgress>(find.byType(StepProgress));
      expect(bar.step, 2);
      expect(bar.total, IntakeField.values.length);
    });
  });

  group('while the coach answers', () {
    testWidgets('it says so, takes nothing else, and cannot be left', (
      tester,
    ) async {
      final planner = _HeldPlanner();
      await pumpPhone(
        tester,
        PlanIntakeScreen(planner: planner, opener: IntakeField.days.question),
      );
      await tester.enterText(find.byType(TextField), '  3 days, home gym ');
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();

      // The opener and what was typed, trimmed, and nothing more.
      expect(planner.sent!.map((t) => (t.text, t.fromCoach)), <Object>[
        (IntakeField.days.question, true),
        ('3 days, home gym', false),
      ]);
      expect(find.byType(ConversationWait), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      expect(tester.widget<PopScope>(find.byType(PopScope)).canPop, isFalse);

      planner.turn.complete(
        const IntakeTurn(reply: 'Noted.', extracted: PlanIntake()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Noted.'), findsOneWidget);
      expect(tester.widget<PopScope>(find.byType(PopScope)).canPop, isTrue);
    });

    testWidgets('a failure is said, under the question it was about', (
      tester,
    ) async {
      final planner = _HeldPlanner();
      await pumpPhone(
        tester,
        PlanIntakeScreen(planner: planner, opener: IntakeField.days.question),
      );
      await tester.tap(find.text('3 days'));
      await tester.pump();
      planner.turn.completeError(const PlanException(PlanFailure.unavailable));
      await tester.pumpAndSettle();

      expect(find.text(PlanFailure.unavailable.message), findsOneWidget);
      expect(find.text('3 days'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
    });
  });

  testWidgets('the count of answers is said in words', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPhone(
      tester,
      PlanIntakeScreen(planner: _Planner(), initialKnown: _all),
    );
    expect(find.bySemanticsLabel('4 of 4 answered'), findsOneWidget);
    semantics.dispose();
  });

  for (final phone in kTightPhones) {
    testWidgets('fits, ${phone.name}', (tester) async {
      await pumpPhone(
        tester,
        PlanIntakeScreen(
          planner: _Planner(),
          opener: IntakeField.days.question,
        ),
        size: phone.size,
        text: phone.text,
      );
      expect(tester.takeException(), isNull);
      await scrollThrough(tester);
      expect(find.text('5 or more').hitTestable(), findsOneWidget);
    });

    testWidgets('fits ready to build with the keyboard up, ${phone.name}', (
      tester,
    ) async {
      await pumpPhone(
        tester,
        PlanIntakeScreen(
          planner: _Planner(),
          opener: 'That is everything I need.',
          initialKnown: _all,
        ),
        size: phone.size,
        text: phone.text,
      );
      await tester.showKeyboard(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 253);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Also my knee. ' * 20);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Typing survived the button moving out of the keyboard's way.
      expect(
        tester
            .state<EditableTextState>(
              find.descendant(
                of: find.byType(TextField),
                matching: find.byType(EditableText),
              ),
            )
            .widget
            .focusNode
            .hasFocus,
        isTrue,
      );
      await scrollThrough(tester);
      expect(
        find.widgetWithText(SlabButton, 'BUILD MY PLAN').hitTestable(),
        findsOneWidget,
      );
    });
  }
}
