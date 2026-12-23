/// **The tour, over the app as it is in 2.0.0** (package S7, second half).
///
/// `arrival.dart` walks to each step from the welcome at one size. This opens
/// the shell with the tour on one step, so every step can be drawn on the
/// narrowest and the widest phone, with text at one and a half times, and on
/// its side: what matters is that the lit control and the card never cover each
/// other. Today and the week are drawn with a plan as well, since a session's
/// tile is much taller than an empty day's.
///
/// Regenerate with:
///
///     flutter test test/plates/tour_f.dart
library;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/preview/fake_coach_service.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/history/data/run_editor.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/onboarding/domain/walkthrough_script.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';

import 'arrival_f.dart' show kSideways, notchAtBothSides;
import 'fixture.dart';
import 'plate.dart';

const List<(String, Size, double)> _sizes = <(String, Size, double)>[
  ('', kPhone, 1),
  ('-320', kSmallPhone, 1),
  ('-320-large', kSmallPhone, 1.5),
  ('-large', kPhone, 1.5),
  ('-430', kMaxPhone, 1),
  ('-sideways', kSideways, 1),
];

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> draw(
    WidgetTester tester,
    String name,
    TourStep step, {
    required Size size,
    required double text,
    bool onAPlan = false,
    bool ranToday = false,
  }) async {
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = DriftPlanStore(db);
    if (onAPlan) await seedPlan(store);
    final runs = <RunSummary>[
      if (ranToday)
        RunSummary(
          id: 'today',
          startedAt: DateTime.now(),
          duration: const Duration(minutes: 31),
          distanceMeters: 5600,
          points: plateRoute(3),
        ),
      if (onAPlan) ...plateLog(),
    ];
    await plate(
      tester,
      name,
      HomeShell(
        auth: onAPlan
            ? FakeAuthRepository(signedIn: true, email: 'runner@example.com')
            : FakeAuthRepository(),
        planStore: store,
        historySource: () async => runs,
        coach: FakeCoachService(),
        runEditor: RunEditor(db: db),
        access: onAPlan ? CoachAccess.subscribed : CoachAccess.free,
        walkthroughOnOpen: true,
        walkthroughFrom: step,
      ),
      size: size,
      pixelRatio: 2,
      drive: (tester) async {
        if (size == kSideways) notchAtBothSides(tester);
        await rest(tester);
      },
    );
  }

  for (final (String at, Size size, double text) in _sizes) {
    for (final TourStep step in TourStep.values) {
      testWidgets('tour-f-${step.name}$at', (tester) async {
        await draw(
          tester,
          'tour-f-${step.name}$at',
          step,
          size: size,
          text: text,
        );
      });
    }
    for (final TourStep step in <TourStep>[
      TourStep.today,
      TourStep.week,
      TourStep.settings,
      TourStep.start,
    ]) {
      testWidgets('tour-f-plan-${step.name}$at', (tester) async {
        await draw(
          tester,
          'tour-f-plan-${step.name}$at',
          step,
          size: size,
          text: text,
          onAPlan: true,
        );
      });
    }
    testWidgets('tour-f-start-unlit$at', (tester) async {
      await draw(
        tester,
        'tour-f-start-unlit$at',
        TourStep.start,
        size: size,
        text: text,
        onAPlan: true,
        ranToday: true,
      );
    });
  }
}
