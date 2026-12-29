/// **The coach's question, version 2, and the app while it is not answered**
/// (package R1 of 2.0.0).
///
/// The Settings row and the withdraw dialog are `legal-f` and
/// `legal-f-withdraw`, in `settings_f.dart`.
///
/// Regenerate with:
///
///     flutter test test/plates/consent_f.dart
library;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_off.dart';
import 'package:mgk_run/src/features/coaching/presentation/ai_consent_sheet.dart';
import 'package:mgk_run/src/features/home/presentation/plan_tab.dart';

import 'arrival_f.dart' show kSideways, notchAtBothSides;
import 'fixture.dart';
import 'plate.dart';

const Size _smallSideways = Size(568, 320);

const List<(String, Size, double)> _sizes = <(String, Size, double)>[
  ('', kPhone, 1),
  ('-320-large', kSmallPhone, 1.5),
  ('-sideways', kSideways, 1),
  ('-sideways-small-large', _smallSideways, 1.5),
];

/// For what sits under the question rather than being it.
const List<(String, Size, double)> _twoSizes = <(String, Size, double)>[
  ('', kPhone, 1),
  ('-320-large', kSmallPhone, 1.5),
];

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  AiConsentStore versionOne() =>
      InMemoryAiConsentStore.granted()
        ..seed('someone', AiConsent(version: 1, at: DateTime.utc(2026, 10)));

  void everySize(
    String name, {
    required AiConsentStore Function() consent,
    required Future<void> Function(WidgetTester tester) then,
    List<(String, Size, double)> sizes = _sizes,
  }) {
    for (final (String at, Size size, double text) in sizes) {
      testWidgets('$name$at', (tester) async {
        final store = DriftPlanStore(db);
        await seedPlan(store);
        tester.platformDispatcher.textScaleFactorTestValue = text;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await plate(
          tester,
          '$name$at',
          plateApp(db, store, plateLog(), aiConsent: consent()),
          size: size,
          pixelRatio: 2,
          drive: (tester) async {
            if (size == kSideways) notchAtBothSides(tester);
            await rest(tester);
            await then(tester);
            await settle(tester);
          },
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      });
    }
  }

  Future<void> toTab(WidgetTester tester, String tab) async {
    await tester.tap(find.text(tab).last);
    await settle(tester);
  }

  Future<void> toQuestion(WidgetTester tester) async {
    await toTab(tester, 'Coach');
    await tester.ensureVisible(find.text(CoachOff.action));
    await tester.tap(find.text(CoachOff.action));
    await settle(tester);
  }

  everySize('consent-f', consent: InMemoryAiConsentStore.new, then: toQuestion);
  everySize('consent-f-again', consent: versionOne, then: toQuestion);
  everySize(
    'consent-f-foot',
    consent: InMemoryAiConsentStore.new,
    sizes: _twoSizes,
    then: (tester) async {
      await toQuestion(tester);
      await tester.ensureVisible(find.text(AiConsentSheet.policyLabel));
    },
  );
  everySize(
    'consent-f-off',
    consent: versionOne,
    then: (tester) => toTab(tester, 'Coach'),
  );
  everySize(
    'consent-f-said-no',
    consent: versionOne,
    sizes: _twoSizes,
    then: (tester) async {
      await toTab(tester, 'Plan');
      final adjust = find.text('Adjust this week');
      await tester.scrollUntilVisible(
        adjust.hitTestable(),
        200,
        scrollable: find
            .descendant(
              of: find.byType(PlanTab),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await settle(tester);
      await tester.tap(adjust);
      await settle(tester);
      await tester.tap(find.text(AiConsentSheet.notNowLabel));
    },
  );
}
