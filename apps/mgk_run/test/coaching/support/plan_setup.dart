import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/domain/intake_conversation.dart';
import 'package:mgk_run/src/features/coaching/domain/intake_slots.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/presentation/onboarding_controller.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_summary_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

/// A coach that reads what it is told to, a turn at a time. The first is its
/// greeting. Past the end it reads nothing new.
class ScriptedCoach implements CoachClient {
  ScriptedCoach(
    this.turns, {
    this.replies = const <String>[],
    this.asking = const <String?>[],
  });

  final List<IntakeSlots> turns;
  final List<String> replies;

  /// Which answer each reply says it asked for. Past the end, it does not say.
  final List<String?> asking;

  /// Thrown instead of the next reply, once.
  Object? fails;

  /// The slots each turn was asked with.
  final List<IntakeSlots> asked = <IntakeSlots>[];
  int _n = 0;

  @override
  Future<IntakeTurn> intake({
    required IntakeSlots slots,
    required List<IntakeMessage> history,
  }) async {
    asked.add(slots);
    if (fails case final Object error) {
      fails = null;
      throw error;
    }
    final int n = _n++;
    return IntakeTurn(
      reply: n < replies.length ? replies[n] : 'Question ${n + 1}?',
      extracted: n < turns.length ? turns[n] : const IntakeSlots(),
      asking: n < asking.length ? asking[n] : null,
    );
  }
}

/// The summary over [slots], with everything it builds put in [built].
Future<OnboardingController> pumpSummary(
  WidgetTester tester,
  IntakeSlots slots, {
  required DateTime now,
  List<RunnerProfile>? built,
  UnitSystem unit = UnitSystem.metric,
  Size size = const Size(420, 1600),
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
  final controller = OnboardingController(
    coach: ScriptedCoach(const <IntakeSlots>[]),
    now: () => now,
    initialSlots: slots,
  );
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: PlanSummaryScreen(
        controller: controller,
        now: () => now,
        unit: unit,
        onBuild: (built ?? <RunnerProfile>[]).add,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

/// The button that says [label].
PillButton pill(WidgetTester tester, String label) =>
    tester.widget<PillButton>(find.widgetWithText(PillButton, label));
