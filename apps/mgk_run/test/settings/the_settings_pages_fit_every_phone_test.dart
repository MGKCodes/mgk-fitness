import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/preview/fake_purchases.dart';
import 'package:mgk_run/src/dev/dev_coach_model_controls.dart';
import 'package:mgk_run/src/dev/dev_persona_controls.dart';
import 'package:mgk_run/src/features/auth/presentation/form_pieces.dart';
import 'package:mgk_run/src/features/auth/presentation/photo_page.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_subscription.dart';
import 'package:mgk_run/src/features/health/domain/health_workout.dart';
import 'package:mgk_run/src/features/health/domain/workout_source.dart';
import 'package:mgk_run/src/features/legal/domain/account_deleter.dart';
import 'package:mgk_run/src/features/legal/presentation/delete_account_screen.dart';
import 'package:mgk_run/src/features/legal/presentation/legal_screen.dart';
import 'package:mgk_run/src/features/legal/presentation/medical_disclaimer_screen.dart';
import 'package:mgk_run/src/features/legal/presentation/privacy_policy_screen.dart';
import 'package:mgk_run/src/features/onboarding/domain/intro_store.dart';
import 'package:mgk_run/src/features/settings/domain/backup_consent.dart';
import 'package:mgk_run/src/features/settings/domain/backup_health.dart';
import 'package:mgk_run/src/features/settings/domain/profile_photo.dart';
import 'package:mgk_run/src/features/settings/domain/unit_settings.dart';
import 'package:mgk_run/src/features/settings/presentation/backup_consent_prompt.dart';
import 'package:mgk_run/src/features/settings/presentation/backup_screen.dart';
import 'package:mgk_run/src/features/settings/presentation/permissions_screen.dart';
import 'package:mgk_run/src/features/settings/presentation/settings_pieces.dart';
import 'package:mgk_run/src/features/settings/presentation/settings_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../plates/plate.dart' show loadInter;

/// Settings, the legal pages and deleting the account on the narrowest phone,
/// the ordinary one and the widest, at ordinary and large text, and sideways.
void main() {
  Future<void> open(
    WidgetTester tester,
    Widget screen, {
    required Size size,
    double text = 1,
    FakeViewPadding padding = FakeViewPadding.zero,
  }) async {
    await loadInter();
    tester.view
      ..devicePixelRatio = 1
      ..padding = padding
      ..viewPadding = padding
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.dark,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => screen)),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Widget settings() => SettingsScreen(
    unit: UnitSystem.metric,
    settings: InMemoryUnitSettings(),
    auth: FakeAuthRepository(
      signedIn: true,
      email: 'somebody.with.a.long.address@example.com',
      name: 'Alexandria Featherstonehaugh',
    ),
    deleter: const _Deletes(),
    introStore: InMemoryIntroStore(done: true, name: 'Alexandria'),
    consentStore: InMemoryBackupConsent(BackupConsent.granted),
    backupHealthStore: InMemoryBackupHealth(const BackupHealth()),
    eraseThisPhone: () async {},
    entitlements: FakeEntitlements.of(_failing),
    photoStore: const _NoPhoto(),
    health: _Health(),
    onShowAround: () {},
  );

  Widget deleting() => DeleteAccountScreen(
    auth: FakeAuthRepository(signedIn: true, email: 'sam@example.com'),
    deleter: const _Deletes(),
    entitlements: FakeEntitlements.of(_failing),
    consentStore: InMemoryBackupConsent(BackupConsent.granted),
    purchases: FakePurchases(),
    openUrl: (_) async => true,
  );

  final Map<String, Widget Function()> pages = <String, Widget Function()>{
    'settings': settings,
    'backup': () => BackupScreen(
      consent: BackupConsent.granted,
      health: const BackupHealth().failedAt(DateTime(2026, 12, 22)),
      busy: false,
      onChanged: (_) {},
    ),
    'permissions': () => PermissionsScreen(health: _Health()),
    'legal': () => LegalScreen(
      auth: FakeAuthRepository(signedIn: true, email: 'sam@example.com'),
      deleter: const _Deletes(),
      aiConsent: InMemoryAiConsentStore.granted(),
    ),
    'the disclaimer': () => const MedicalDisclaimerScreen(),
    'the policy': () => const PrivacyPolicyScreen(),
    'deleting the account': deleting,
  };

  /// The smallest letters on screen, before the reader's own text size. The
  /// debug build's tools at the foot of Settings never ship.
  double smallest(WidgetTester tester) {
    double least = double.infinity;
    final Finder tools = find.descendant(
      of: find.byWidgetPredicate(
        (w) => w is DevPersonaSection || w is DevCoachModelSection,
      ),
      matching: find.byType(RichText),
      skipOffstage: false,
    );
    final Set<Element> skipped = tools.evaluate().toSet();
    for (final Element element in find.byType(RichText).evaluate()) {
      if (skipped.contains(element)) continue;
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

  pages.forEach((String name, Widget Function() page) {
    for (final Size size in const <Size>[
      Size(320, 568),
      Size(393, 852),
      Size(430, 932),
    ]) {
      for (final double text in <double>[1, 1.5]) {
        testWidgets('$name, ${size.width.toInt()} wide at $text: top to '
            'bottom, with the way back in view', (tester) async {
          await open(tester, page(), size: size, text: text);
          final ScrollableState list = tester.state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(FadeUnderBar),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          for (int i = 0; i < 300; i++) {
            expect(tester.takeException(), isNull);
            expect(smallest(tester), greaterThanOrEqualTo(13));
            final ScrollPosition at = list.position;
            if (at.pixels >= at.maxScrollExtent) break;
            at.jumpTo(
              (at.pixels + size.height / 2).clamp(0, at.maxScrollExtent),
            );
            await tester.pumpAndSettle();
          }
          expect(list.position.pixels, list.position.maxScrollExtent);

          final Finder back = find.byType(BackButton).hitTestable();
          expect(back, findsOneWidget);
          expect(tester.getSize(back).shortestSide, greaterThanOrEqualTo(44));
          await tester.tap(back);
          await tester.pumpAndSettle();
          expect(find.text('open'), findsOneWidget);
        });
      }
    }

    testWidgets('$name sideways is a column clear of the notch', (
      tester,
    ) async {
      await open(
        tester,
        page(),
        size: const Size(852, 393),
        padding: const FakeViewPadding(left: 59, right: 59, bottom: 21),
      );
      final Iterable<Rect> words = find
          .descendant(
            of: find.byType(FadeUnderBar),
            matching: find.byType(Text),
          )
          .evaluate()
          .map((e) => tester.getRect(find.byWidget(e.widget)));
      expect(words, isNotEmpty);
      for (final Rect line in words) {
        expect(line.left, greaterThanOrEqualTo(226));
        expect(line.right, lessThanOrEqualTo(626));
      }
    });
  });

  testWidgets('the version is at the foot of a tall screen, and never over a '
      'row on a short one', (tester) async {
    final Finder version = find.textContaining('MGKCodes');

    await open(tester, settings(), size: const Size(430, 3000));
    expect(tester.getRect(version).bottom, greaterThan(2900));

    await open(tester, settings(), size: const Size(320, 568));
    expect(version.hitTestable(), findsNothing);
  });

  for (final (String name, Future<void> Function(BuildContext) ask, String no)
      in <(String, Future<void> Function(BuildContext), String)>[
        (
          'a copy of the training',
          askBackupConsent,
          'Keep it on this phone only',
        ),
        (
          'keeping runs safe',
          (context) => askKeepRunsSafe(context, runs: 3),
          'Keep them on this phone only',
        ),
      ]) {
    testWidgets('$name: both answers can be reached on a small phone at large '
        'text', (tester) async {
      await open(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => ask(context),
                child: const Text('ask'),
              ),
            ),
          ),
        ),
        size: const Size(320, 568),
        text: 1.5,
      );
      await tester.tap(find.text('ask'));
      await tester.pumpAndSettle();
      expect(find.byType(StatementDialog), findsOneWidget);
      await tester.ensureVisible(find.text(no));
      await tester.pumpAndSettle();
      await tester.tap(find.text(no));
      await tester.pumpAndSettle();
      expect(find.byType(StatementDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('each part of the policy is a heading to a screen reader', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await open(tester, const PrivacyPolicyScreen(), size: const Size(393, 852));
    for (final String title in <String>[
      'Privacy policy',
      'What we collect',
      'Health data',
      'Who we share it with',
      'Contact',
    ]) {
      if (find.text(title).evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          find.text(title),
          300,
          scrollable: find.byType(Scrollable).last,
          maxScrolls: 200,
        );
      }
      expect(
        tester.getSemantics(find.text(title)),
        isSemantics(label: title, isHeader: true),
        reason: title,
      );
    }
    handle.dispose();
  });

  testWidgets('how much to delete is one of two, and says which', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await open(tester, deleting(), size: const Size(393, 1600));
    void chosen({required bool wide}) {
      for (final (Key key, bool on) in <(Key, bool)>[
        (DeletionChoice.narrowKey, !wide),
        (DeletionChoice.wideKey, wide),
      ]) {
        expect(
          tester.getSemantics(find.byKey(key)),
          isSemantics(
            isButton: true,
            isInMutuallyExclusiveGroup: true,
            isSelected: on,
          ),
        );
      }
    }

    chosen(wide: false);
    await tester.tap(find.byKey(DeletionChoice.wideKey));
    await tester.pumpAndSettle();
    chosen(wide: true);
    // Not by colour alone.
    expect(find.byIcon(Icons.warning_amber_rounded), findsNWidgets(2));
    handle.dispose();
  });

  testWidgets("Health's answer is read out", (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await open(
      tester,
      PermissionsScreen(health: _Health()),
      size: const Size(393, 852),
    );
    await tester.tap(find.text('Apple Health'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.byType(NoticeLine)),
      isSemantics(isLiveRegion: true),
    );
    handle.dispose();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}

const CoachSubscription _failing = CoachSubscription(
  tier: CoachTier.premiumCoach,
  standing: SubscriptionStanding.billingRetry,
  store: BillingStore.appStore,
);

class _Deletes implements AccountDeleter {
  const _Deletes();

  @override
  Future<AccountDeletionResult> deleteAccount({
    required DeletionScope scope,
  }) async => const AccountDeletionResult(accountDeleted: true);
}

class _NoPhoto implements ProfilePhotoStore {
  const _NoPhoto();

  @override
  Future<File?> read() async => null;

  @override
  Future<File?> write(File source) async => null;

  @override
  Future<void> clear() async {}
}

class _Health implements WorkoutSource {
  @override
  Future<bool> requestAccess() async => true;

  @override
  Future<List<HealthWorkout>> since(DateTime from) async =>
      const <HealthWorkout>[];
}
