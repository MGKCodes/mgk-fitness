import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_conversation.dart';
import 'package:mgk_lift/src/features/planning/domain/coach_planner.dart';
import 'package:mgk_lift/src/features/planning/domain/intake_flow.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_builder.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_intake.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_proposal.dart';
import 'package:mgk_lift/src/features/planning/domain/planned_movement.dart';
import 'package:mgk_lift/src/features/planning/presentation/ask_coach_sheet.dart';
import 'package:mgk_lift/src/features/planning/presentation/swap_sheet.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/presentation/exercise_thumb.dart';

import '../tracking/phone_sizes.dart';

/// Each ask waits for its own answer.
class _Planner implements CoachPlanner {
  final List<String> sent = <String>[];
  final List<bool> fromPlan = <bool>[];
  final List<Completer<SwapProposal>> answers = <Completer<SwapProposal>>[];

  @override
  Future<SwapProposal> swap({
    required String message,
    required Session session,
    bool fromPlan = false,
  }) {
    sent.add(message);
    this.fromPlan.add(fromPlan);
    answers.add(Completer<SwapProposal>());
    return answers.last.future;
  }

  @override
  Future<IntakeTurn> intake({
    required IntakeProgress progress,
    required List<PlannerTurn> history,
  }) => throw UnimplementedError();

  @override
  Future<PlanProposal> plan({
    required PlanIntake intake,
    required List<int> weekdays,
    required List<String> catalogue,
    List<String> violations = const <String>[],
    bool different = false,
  }) => throw UnimplementedError();
}

const _two = SwapProposal(
  reply: 'Two that keep the press and spare the shoulder.',
  replaces: 'Barbell Bench Press',
  options: <SwapOption>[
    SwapOption(
      name: 'Incline Dumbbell Press',
      sets: 3,
      reps: 8,
      why: 'Your hands turn, so the shoulder does not.',
    ),
    SwapOption(name: 'Chest Dips', sets: 3, reps: 10, why: ''),
  ],
);

void main() {
  late _Planner planner;
  PlannedMovement? chosen;
  var closed = false;

  setUp(() {
    planner = _Planner();
    chosen = null;
    closed = false;
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(393, 852),
    double text = 1,
  }) async {
    await pumpPhone(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              chosen = await SwapSheet.show(
                context,
                planner: planner,
                session: Session(
                  id: 's',
                  name: 'Push',
                  startedAt: DateTime(2027, 1, 14),
                ),
                movement: 'Barbell Bench Press',
                log: const <Session>[],
              );
              closed = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
      size: size,
      text: text,
    );
    await tester.tap(find.text('open'));
    // The orb breathes for as long as the coach is asked.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('it asks at once, and says who it is asking', (tester) async {
    await open(tester);
    expect(planner.sent, <String>['I want to swap out Barbell Bench Press.']);
    // Opened from a session, which is what it is unless Plan says otherwise.
    expect(planner.fromPlan, <bool>[false]);
    expect(find.text('INSTEAD OF BARBELL BENCH PRESS'), findsOneWidget);
    expect(find.text('Asking your coach…'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
  });

  testWidgets('an offer has its drawing and reason, and one tap takes it', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    planner.answers.last.complete(_two);
    await tester.pumpAndSettle();

    expect(find.text(_two.reply), findsOneWidget);
    expect(find.text('3 sets of 10'), findsWidgets);
    expect(find.textContaining('×'), findsNothing);
    expect(
      tester
          .widgetList<ExerciseThumb>(find.byType(ExerciseThumb))
          .map((t) => t.asset),
      everyElement(isNotNull),
    );
    expect(
      find.bySemanticsLabel(
        'Incline Dumbbell Press, 3 sets of 8, '
        'Your hands turn, so the shoulder does not.',
      ),
      findsOneWidget,
    );
    expect(closed, isFalse, reason: 'nothing changes until one is tapped');

    await tester.tap(find.text('Incline Dumbbell Press'));
    await tester.pumpAndSettle();
    expect(chosen?.name, 'Incline Dumbbell Press');
    expect((chosen?.sets, chosen?.reps), (3, 8));
    semantics.dispose();
  });

  testWidgets('a reply with nothing to offer is still an answer', (
    tester,
  ) async {
    await open(tester);
    planner.answers.last.complete(
      const SwapProposal(reply: 'Honestly, skip it today.'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Honestly, skip it today.'), findsOneWidget);
    expect(find.byType(ExerciseThumb), findsNothing);
  });

  testWidgets('a failure is said, and a reason asks again', (tester) async {
    await open(tester);
    planner.answers.last.completeError(
      const PlanException(PlanFailure.unavailable),
    );
    await tester.pumpAndSettle();
    expect(find.text(PlanFailure.unavailable.message), findsOneWidget);

    await tester.enterText(find.byType(TextField), ' shoulder hurts ');
    await tester.tap(find.byTooltip('Ask'));
    await tester.pump();
    expect(
      planner.sent.last,
      'I want to swap out Barbell Bench Press. shoulder hurts',
    );
    expect(find.byType(ConversationWait), findsOneWidget);
    expect(find.text(PlanFailure.unavailable.message), findsNothing);
    planner.answers.last.complete(_two);
    await tester.pumpAndSettle();
    // The field is empty again, and an empty ask is an ask.
    await tester.tap(find.byTooltip('Ask'));
    await tester.pump();
    expect(planner.sent.last, 'I want to swap out Barbell Bench Press.');
  });

  testWidgets('the field stands clear of the keyboard', (tester) async {
    await open(tester);
    planner.answers.last.complete(_two);
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.byType(TextField)).dy,
      lessThanOrEqualTo(852 - 336),
    );
  });

  testWidgets('the shell takes a line under its title and a foot', (
    tester,
  ) async {
    await pumpPhone(
      tester,
      Scaffold(
        body: AskCoachSheet(
          title: 'Change this week',
          subtitle: 'From today on',
          hint: 'Two days this week',
          onAsk: (_) {},
          footer: const Text('foot'),
          children: const <Widget>[Text('body')],
        ),
      ),
    );
    expect(find.text('CHANGE THIS WEEK'), findsOneWidget);
    expect(find.text('From today on'), findsOneWidget);
    expect(find.text('foot'), findsOneWidget);
  });

  for (final phone in kTightPhones) {
    testWidgets('fits, keyboard up as well, ${phone.name}', (tester) async {
      await open(tester, size: phone.size, text: phone.text);
      expect(tester.takeException(), isNull, reason: 'waiting');
      planner.answers.last.complete(_two);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'answered');

      tester.view.viewInsets = const FakeViewPadding(bottom: 253);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'My shoulder aches. ' * 12,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'keyboard');
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chest Dips'));
      await tester.pumpAndSettle();
      expect(chosen?.name, 'Chest Dips');
    });
  }
}
