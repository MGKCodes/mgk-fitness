import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

  // --- Questions -------------------------------------------------------------

  Widget asking(Future<void> Function(BuildContext) ask) => Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => ask(context),
          child: const Text('ask'),
        ),
      ),
    ),
  );
  Future<void> press(WidgetTester tester, String label) async {
    final Finder row = find.text(label);
    if (row.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        row,
        120,
        scrollable: find.byType(Scrollable).last,
      );
    }
    await tester.ensureVisible(row.first);
    await tester.pumpAndSettle();
    await tester.tap(row.first);
    await tester.pumpAndSettle();
  }

  Future<void> toAccount(WidgetTester tester) async {
    await tester.tap(find.textContaining('Alexandria').first);
    await tester.pumpAndSettle();
  }

  /// Each question: the page it is asked over, how to get it asked, its first
  /// words (its field, where it is a field), and every answer.
  final List<
    (
      String,
      Widget Function(),
      Future<void> Function(WidgetTester),
      Finder,
      List<String>,
    )
  >
  questions =
      <
        (
          String,
          Widget Function(),
          Future<void> Function(WidgetTester),
          Finder,
          List<String>,
        )
      >[
        (
          'a copy of the training',
          () => asking(askBackupConsent),
          (tester) => press(tester, 'ask'),
          find.textContaining('Your runs, routes, your plan and what'),
          <String>['Back it up', 'Keep it on this phone only'],
        ),
        (
          'keeping runs safe',
          () => asking((context) => askKeepRunsSafe(context, runs: 3)),
          (tester) => press(tester, 'ask'),
          find.textContaining("You've recorded 3 runs"),
          <String>['Back them up', 'Keep them on this phone only'],
        ),
        (
          'withdrawing from the coach',
          pages['legal']!,
          (tester) => press(tester, 'Coach and AI'),
          find.textContaining('Nothing more goes to the AI provider'),
          <String>['Withdraw', 'Keep it'],
        ),
        (
          'the name',
          settings,
          (tester) async {
            await toAccount(tester);
            await press(tester, 'Coach calls you');
          },
          find.byType(TextField),
          <String>['Save', 'Cancel'],
        ),
        (
          'signing out',
          settings,
          (tester) async {
            await toAccount(tester);
            await press(tester, 'Sign out');
          },
          find.textContaining('Your runs stay on this device. Sign'),
          <String>['Sign out', 'Stay signed in'],
        ),
        (
          'signing out and erasing',
          settings,
          (tester) async {
            await toAccount(tester);
            await press(tester, 'Sign out');
            await tester.ensureVisible(find.byType(Switch));
            await tester.pumpAndSettle();
            await tester.tap(find.byType(Switch));
            await tester.pumpAndSettle();
          },
          find.textContaining('are removed from this phone. Anything'),
          <String>['Sign out', 'Stay signed in'],
        ),
      ];

  for (final (
        String name,
        Widget Function() page,
        Future<void> Function(WidgetTester) ask,
        Finder words,
        List<String> answers,
      )
      in questions) {
    for (final Size size in const <Size>[
      Size(320, 568),
      Size(375, 667),
      Size(393, 852),
      Size(852, 393),
    ]) {
      for (final double text in <double>[1, 1.5, 2]) {
        testWidgets('$name, ${size.width.toInt()} by ${size.height.toInt()} at '
            '$text: every answer is on screen, with words over them', (
          tester,
        ) async {
          await open(tester, page(), size: size, text: text);
          await ask(tester);

          final Finder dialog = find.byType(StatementDialog);
          expect(dialog, findsOneWidget);
          final Rect screen = Offset.zero & size;
          for (final String answer in answers) {
            final Finder button = find.descendant(
              of: dialog,
              matching: find.ancestor(
                of: find.text(answer),
                matching: find.byType(PressScale),
              ),
            );
            expect(button.hitTestable(), findsOneWidget, reason: answer);
            final Rect box = tester.getRect(button);
            expect(screen.expandToInclude(box), screen, reason: answer);
            // Not cut by the view it is in, either.
            for (final Element view
                in find
                    .ancestor(of: button, matching: find.byType(Scrollable))
                    .evaluate()) {
              final Rect room = tester.getRect(find.byWidget(view.widget));
              expect(room.expandToInclude(box), room, reason: answer);
            }
          }

          final Rect line = tester.getRect(words);
          final Rect room = tester.getRect(
            find.ancestor(of: words, matching: find.byType(Scrollable)).first,
          );
          final double seen = line.intersect(room).height;
          expect(
            seen,
            greaterThanOrEqualTo(math.min(line.height, 2 * 24 * text) - 0.01),
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('the name can be saved with the keyboard up, either way round', (
    tester,
  ) async {
    for (final (Size size, double keys) in const <(Size, double)>[
      (Size(320, 568), 253),
      (Size(852, 393), 200),
    ]) {
      await open(tester, settings(), size: size);
      await toAccount(tester);
      await press(tester, 'Coach calls you');
      tester.view.viewInsets = FakeViewPadding(bottom: keys);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.widgetWithText(PillButton, 'Save')).bottom,
        lessThanOrEqualTo(size.height - keys),
      );
      tester.view.resetViewInsets();
    }
  });

  testWidgets('a long name is never broken inside a word', (tester) async {
    for (final double text in <double>[1, 1.5, 2]) {
      await open(tester, settings(), size: const Size(320, 568), text: text);
      const String name = 'Alexandria Featherstonehaugh';
      final Finder title = find.text(name);
      final RenderParagraph drawn = tester.renderObject<RenderParagraph>(
        find.descendant(of: title, matching: find.byType(RichText)),
      );
      for (final (int from, int to) in const <(int, int)>[(0, 10), (11, 28)]) {
        expect(
          drawn.getBoxesForSelection(
            TextSelection(baseOffset: from, extentOffset: to),
          ),
          hasLength(1),
          reason: '${name.substring(from, to)} at $text',
        );
      }
      expect(
        drawn.textScaler.scale(drawn.text.style!.fontSize!),
        greaterThanOrEqualTo(13),
      );
    }
  });

  testWidgets('a section title is a heading of its own', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await open(tester, deleting(), size: const Size(393, 1600));
    for (final String title in <String>[
      'About your subscription',
      'How much',
      'About your login',
    ]) {
      expect(
        tester.getSemantics(find.text(title)),
        isSemantics(label: title, isHeader: true),
        reason: title,
      );
    }
    expect(
      tester.getSemantics(find.textContaining('does not cancel your')),
      isSemantics(isHeader: false),
    );
    handle.dispose();
  });

  testWidgets('the DELETE field suggests nothing', (tester) async {
    await open(tester, deleting(), size: const Size(393, 1600));
    expect(
      tester.widget<TextField>(find.byType(TextField)).enableSuggestions,
      isFalse,
    );
  });

  testWidgets('managing the subscription is marked as leaving the app, on both '
      'pages that offer it', (tester) async {
    for (final Widget page in <Widget>[settings(), deleting()]) {
      await open(tester, page, size: const Size(393, 1600));
      if (page is SettingsScreen) await toAccount(tester);
      final Finder row = find.ancestor(
        of: find.text('Manage subscription'),
        matching: find.byType(PressScale),
      );
      expect(
        find.descendant(of: row, matching: find.byIcon(Icons.open_in_new)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.byIcon(Icons.chevron_right)),
        findsNothing,
      );
    }
  });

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

  @override
  Future<void> forget() async {}
}

class _Health implements WorkoutSource {
  @override
  Future<bool> requestAccess() async => true;

  @override
  Future<List<HealthWorkout>> since(DateTime from) async =>
      const <HealthWorkout>[];
}
