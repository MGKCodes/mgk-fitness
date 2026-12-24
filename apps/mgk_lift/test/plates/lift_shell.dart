/// The real shell, with its four tabs (decision 0013).
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_shell.dart
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/preview/fakes.dart';
import 'package:mgk_lift/src/features/auth/data/fake_auth.dart';
import 'package:mgk_lift/src/features/auth/domain/account.dart';
import 'package:mgk_lift/src/features/coaching/data/supabase_coach.dart';
import 'package:mgk_lift/src/features/coaching/domain/coach.dart';
import 'package:mgk_lift/src/features/home/domain/lift_tab.dart';
import 'package:mgk_lift/src/features/home/presentation/lift_shell.dart';
import 'package:mgk_lift/src/features/onboarding/domain/walkthrough_script.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan_store.dart';
import 'package:mgk_lift/src/features/planning/domain/week_of_workouts.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';

import 'plate.dart';

/// A Thursday evening.
final DateTime _now = DateTime(2026, 8, 6, 18, 30);

final SavedWorkout _push = SavedWorkout(
  id: 'w-push',
  name: 'Push',
  movements: const <TemplateMovement>[
    TemplateMovement('Barbell Bench Press', sets: 3, repTarget: 8),
    TemplateMovement('Incline Dumbbell Press', sets: 3, repTarget: 10),
    TemplateMovement('Cable Fly', sets: 3, repTarget: 12),
  ],
  savedAt: DateTime(2026, 7),
);

LiftShell _shell(
  LiftTab tab, {
  bool owned = false,
  bool note = false,
  CoachTranscript? transcript,
  WalkthroughStep? step,
}) => LiftShell(
  recorder: FakeSessionRecorder(),
  history: FakeHistory(sampleLog(_now)),
  library: InMemoryWorkoutLibrary(<SavedWorkout>[_push]),
  plans: owned
      ? InMemoryStandingPlanStore(
          weekOfWorkouts(
            id: 'plan',
            byWeekday: <int, SavedWorkout>{
              DateTime.monday: _push,
              DateTime.thursday: _push,
            },
          ),
        )
      : null,
  coach: FakeCoach(),
  transcript: transcript,
  auth: owned
      ? FakeAuth(
          account: const Account(id: 'u', email: 'lifter@example.com'),
        )
      : null,
  isEntitled: owned,
  hasCoachNote: note,
  today: _now,
  initialTab: tab,
  walkthroughOnOpen: step != null,
  walkthroughFrom: step ?? WalkthroughStep.today,
);

/// Long enough for a tab's entrances and what it loads.
Future<void> _settled(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  Future<void> draw(
    WidgetTester tester,
    String name,
    Widget shell, {
    Size size = kPhone,
  }) => plate(tester, name, shell, size: size, drive: _settled);

  testWidgets('door', (tester) async {
    await draw(tester, 's-1-coach-door', _shell(LiftTab.coach));
  });
  testWidgets('door, small', (tester) async {
    await draw(
      tester,
      's-2-coach-door-small',
      _shell(LiftTab.coach),
      size: kSmallPhone,
    );
  });
  testWidgets('conversation', (tester) async {
    await draw(
      tester,
      's-3-coach',
      _shell(LiftTab.coach, owned: true, transcript: FakeCoachTranscript()),
    );
  });
  testWidgets('conversation, nothing said', (tester) async {
    await draw(tester, 's-4-coach-empty', _shell(LiftTab.coach, owned: true));
  });
  testWidgets('Today', (tester) async {
    await draw(
      tester,
      's-5-today',
      _shell(LiftTab.today, owned: true, note: true),
    );
  });
  testWidgets('Plan', (tester) async {
    await draw(tester, 's-6-plan', _shell(LiftTab.plan, owned: true));
  });
  testWidgets('You', (tester) async {
    await draw(tester, 's-7-you', _shell(LiftTab.you, owned: true));
  });
  testWidgets('walkthrough, at the coach', (tester) async {
    await draw(
      tester,
      's-8-walkthrough-coach',
      _shell(LiftTab.today, step: WalkthroughStep.coach),
    );
  });
}
