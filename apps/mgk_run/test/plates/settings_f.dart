/// **Settings, the legal pages, and every way of leaving, in the look of
/// 2.0.0** (package S7, second half).
///
/// `account.dart` walks these from Settings at one size. This draws each screen
/// on its own, in every state it has, and its main one on the narrowest and the
/// widest phone, with text at one and a half times, and on its side.
///
/// **None of these is a store picture**, and none has a price in it.
///
/// Regenerate with:
///
///     flutter test test/plates/settings_f.dart
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_auth/mgk_auth.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/preview/fake_purchases.dart';
import 'package:mgk_run/src/features/auth/presentation/form_pieces.dart';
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
import 'package:mgk_run/src/features/settings/presentation/settings_screen.dart';
import 'package:mgk_ui/mgk_ui.dart' show DeletionChoice;
import 'package:mgk_units/mgk_units.dart';

import 'arrival_f.dart' show kSideways, notchAtBothSides;
import 'fixture.dart';
import 'plate.dart';

/// What each screen's main state is drawn at, beside 393.
const List<(String, Size, double)> _sizes = <(String, Size, double)>[
  ('', kPhone, 1),
  ('-320', kSmallPhone, 1),
  ('-320-large', kSmallPhone, 1.5),
  ('-large', kPhone, 1.5),
  ('-430', kMaxPhone, 1),
  ('-sideways', kSideways, 1),
];

const CoachSubscription _coach = CoachSubscription(
  tier: CoachTier.coach,
  standing: SubscriptionStanding.active,
  store: BillingStore.appStore,
);

void main() {
  /// What the phone says about location, as `Geolocator` numbers it.
  var location = 2;

  setUp(() {
    location = 2; // while in use
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter.baseflow.com/geolocator'),
          (call) async => call.method == 'checkPermission' ? location : null,
        );
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter.baseflow.com/geolocator'),
          null,
        );
  });

  Future<void> draw(
    WidgetTester tester,
    String name,
    Widget screen, {
    Size size = kPhone,
    double textScale = 1,
    TargetPlatform platform = TargetPlatform.iOS,
    Future<void> Function(WidgetTester tester)? then,
  }) async {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await plate(
      tester,
      name,
      screen,
      size: size,
      pixelRatio: 2,
      platform: platform,
      drive: (tester) async {
        if (size == kSideways) notchAtBothSides(tester);
        await settle(tester);
        await then?.call(tester);
        await settle(tester);
      },
    );
  }

  /// [screen] at every size.
  void everySize(
    String name,
    Widget Function() screen, {
    Future<void> Function(WidgetTester tester)? then,
  }) {
    for (final (String at, Size size, double text) in _sizes) {
      testWidgets('$name$at', (tester) async {
        await draw(
          tester,
          '$name$at',
          screen(),
          size: size,
          textScale: text,
          then: then,
        );
      });
    }
  }

  Future<void> toFoot(WidgetTester tester) async {
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -3000));
    await settle(tester);
  }

  Future<void> into(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(
      target,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(target);
    await settle(tester);
  }

  // --- The index -------------------------------------------------------------

  Widget settings({
    String? email = 'sam@example.com',
    String? name = 'Sam',
    CoachSubscription subscription = _coach,
    BackupConsent backup = BackupConsent.granted,
    bool cues = false,
  }) => pushed(
    SettingsScreen(
      unit: UnitSystem.metric,
      settings: InMemoryUnitSettings(),
      auth: FakeAuthRepository(
        signedIn: email != null,
        email: email,
        name: name,
      ),
      deleter: const _Deletes(),
      memberSince: DateTime(2026, 6, 14),
      introStore: InMemoryIntroStore(done: true, name: name),
      consentStore: InMemoryBackupConsent(backup),
      backupHealthStore: InMemoryBackupHealth(const BackupHealth()),
      eraseThisPhone: () async {},
      entitlements: FakeEntitlements.of(subscription),
      photoStore: const _NoPhoto(),
      health: _Health(),
      onShowAround: () {},
      spokenCues: cues,
      onSpokenCues: (_) {},
    ),
  );

  everySize('settings-f', settings);
  everySize(
    'settings-f-cues',
    () => settings(cues: true),
    then: (tester) async {
      final Finder row = find.text('Spoken cues');
      await into(tester, row);
      await Scrollable.ensureVisible(tester.element(row), alignment: 0.5);
    },
  );
  everySize(
    'settings-f-cues-sheet',
    settings,
    then: (tester) async {
      await into(tester, find.text('Spoken cues'));
      await tester.tap(find.text('Spoken cues'));
    },
  );

  for (final (String name, Widget Function() screen)
      in <(String, Widget Function())>[
        (
          'signed-out',
          () => settings(
            email: null,
            subscription: CoachSubscription.none,
            backup: BackupConsent.unknown,
          ),
        ),
        (
          'signed-out-no-name',
          () => settings(
            email: null,
            name: null,
            subscription: CoachSubscription.none,
            backup: BackupConsent.unknown,
          ),
        ),
        ('no-name', () => settings(name: null)),
        ('free', () => settings(subscription: CoachSubscription.none)),
        (
          'payment-failed',
          () => settings(
            subscription: const CoachSubscription(
              tier: CoachTier.premiumCoach,
              standing: SubscriptionStanding.billingRetry,
              store: BillingStore.appStore,
            ),
          ),
        ),
        (
          'ended',
          () => settings(
            subscription: const CoachSubscription(
              tier: CoachTier.coach,
              standing: SubscriptionStanding.ended,
              store: BillingStore.appStore,
            ),
          ),
        ),
      ]) {
    testWidgets('settings, $name', (tester) async {
      await draw(tester, 'settings-f-$name', screen());
    });
  }

  testWidgets('settings, a long name and address on a small phone', (
    tester,
  ) async {
    await draw(
      tester,
      'settings-f-long-name-320-large',
      settings(
        name: 'Alexandria Featherstonehaugh',
        email: 'alexandria.featherstonehaugh@example.com',
      ),
      size: kSmallPhone,
      textScale: 1.5,
    );
  });

  everySize(
    'settings-f-units',
    settings,
    then: (tester) async {
      await into(tester, find.text('Distance'));
      await tester.tap(find.text('Distance'));
    },
  );

  everySize(
    'settings-f-name',
    settings,
    then: (tester) async {
      await tester.tap(find.text('Sam').first);
      await settle(tester);
      await tester.ensureVisible(find.text('Coach calls you'));
      await tester.tap(find.text('Coach calls you'));
    },
  );

  Future<void> toSignOut(WidgetTester tester) async {
    await tester.tap(find.text('Sam').first);
    await settle(tester);
    await tester.scrollUntilVisible(
      find.text('Sign out'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Sign out'));
    await settle(tester);
    await tester.tap(find.text('Sign out'));
    await settle(tester);
  }

  everySize('sign-out-f', settings, then: toSignOut);
  everySize(
    'sign-out-f-erase',
    settings,
    then: (tester) async {
      await toSignOut(tester);
      await tester.ensureVisible(find.byType(Switch));
      await tester.tap(find.byType(Switch));
    },
  );

  // --- Backing up ------------------------------------------------------------

  Widget backup({
    BackupConsent consent = BackupConsent.granted,
    BackupHealth health = const BackupHealth(),
    bool busy = false,
    bool offElsewhere = false,
    bool deleteOwed = false,
  }) => pushed(
    BackupScreen(
      consent: consent,
      health: health,
      busy: busy,
      offElsewhere: offElsewhere,
      deleteOwed: deleteOwed,
      onChanged: (_) {},
    ),
  );

  final BackupHealth worked = const BackupHealth().succeededAt(
    DateTime(2026, 12, 21),
  );
  final BackupHealth failed = worked.failedAt(DateTime(2026, 12, 22));

  everySize('backup-f', () => backup(health: worked));
  everySize('backup-f-failed', () => backup(health: failed));
  everySize(
    'backup-f-off-elsewhere',
    () => backup(consent: BackupConsent.declined, offElsewhere: true),
  );
  everySize(
    'backup-f-delete-owed',
    () => backup(consent: BackupConsent.declined, deleteOwed: true),
  );
  for (final (String name, Widget Function() screen)
      in <(String, Widget Function())>[
        ('off', () => backup(consent: BackupConsent.declined)),
        ('never-run', backup),
        ('busy', () => backup(busy: true)),
      ]) {
    testWidgets('backing up, $name', (tester) async {
      await draw(tester, 'backup-f-$name', screen());
    });
  }

  /// A question asked over a page, which is all it needs behind it.
  Widget asking(Future<void> Function(BuildContext context) ask) => Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => unawaited(ask(context)),
          child: const Text('ask'),
        ),
      ),
    ),
  );
  Future<void> ask(WidgetTester tester) => tester.tap(find.text('ask'));

  everySize('backup-ask-f', () => asking(askBackupConsent), then: ask);
  everySize(
    'keep-runs-safe-f',
    () => asking((context) => askKeepRunsSafe(context, runs: 3)),
    then: ask,
  );

  // --- Permissions -----------------------------------------------------------

  Widget permissions() => pushed(PermissionsScreen(health: _Health()));

  everySize('permissions-f', permissions);
  testWidgets('permissions, its foot', (tester) async {
    await draw(
      tester,
      'permissions-f-foot-320-large',
      permissions(),
      size: kSmallPhone,
      textScale: 1.5,
      then: toFoot,
    );
  });
  testWidgets('permissions, on Android', (tester) async {
    await draw(
      tester,
      'permissions-f-android',
      permissions(),
      platform: TargetPlatform.android,
    );
  });
  testWidgets('permissions, location refused for good', (tester) async {
    location = 1;
    await draw(tester, 'permissions-f-refused', permissions());
  });
  testWidgets('permissions, Health asked', (tester) async {
    await draw(
      tester,
      'permissions-f-health',
      permissions(),
      then: (tester) => tester.tap(find.text('Apple Health')),
    );
  });

  // --- Privacy & legal -------------------------------------------------------

  Widget legal({bool signedIn = true, AiConsentStore? consent}) => pushed(
    LegalScreen(
      auth: FakeAuthRepository(
        signedIn: signedIn,
        email: signedIn ? 'sam@example.com' : null,
      ),
      deleter: const _Deletes(),
      aiConsent: consent ?? InMemoryAiConsentStore.granted(),
    ),
  );

  everySize('legal-f', legal);
  testWidgets('legal, signed out', (tester) async {
    await draw(tester, 'legal-f-signed-out', legal(signedIn: false));
  });
  testWidgets('legal, the coach not agreed to', (tester) async {
    await draw(
      tester,
      'legal-f-not-agreed',
      legal(consent: InMemoryAiConsentStore()),
    );
  });

  Future<void> toWithdraw(WidgetTester tester) async {
    await into(tester, find.text('Coach and AI'));
    await tester.tap(find.text('Coach and AI'));
  }

  everySize('legal-f-withdraw', legal, then: toWithdraw);
  testWidgets('legal, withdrawn', (tester) async {
    await draw(
      tester,
      'legal-f-withdrawn',
      legal(),
      then: (tester) async {
        await toWithdraw(tester);
        await settle(tester);
        await tester.tap(find.text('Withdraw'));
      },
    );
  });

  everySize('disclaimer-f', () => pushed(const MedicalDisclaimerScreen()));
  everySize(
    'disclaimer-f-gate',
    () =>
        pushed(MedicalDisclaimerScreen(onAcknowledge: () {}, onDecline: () {})),
  );
  everySize('privacy-f', () => pushed(const PrivacyPolicyScreen()));
  testWidgets('the policy, further down', (tester) async {
    await draw(
      tester,
      'privacy-f-middle',
      pushed(const PrivacyPolicyScreen()),
      then: (tester) => into(tester, find.text('Health data')),
    );
  });
  testWidgets('the policy, its end', (tester) async {
    await draw(
      tester,
      'privacy-f-foot',
      pushed(const PrivacyPolicyScreen()),
      then: (tester) async {
        for (var i = 0; i < 8; i++) {
          await toFoot(tester);
        }
      },
    );
  });
  testWidgets('the policy, on a tablet', (tester) async {
    await draw(
      tester,
      'privacy-f-tablet',
      pushed(const PrivacyPolicyScreen()),
      size: const Size(820, 1180),
    );
  });

  // --- Deleting the account --------------------------------------------------

  Widget deleting({
    AccountDeleter deleter = const _Deletes(),
    CoachSubscription subscription = _coach,
    bool signedIn = true,
    LocalTrainingData? phone,
  }) => pushed(
    DeleteAccountScreen(
      auth: FakeAuthRepository(
        signedIn: signedIn,
        email: signedIn ? 'sam@example.com' : null,
      ),
      deleter: deleter,
      entitlements: FakeEntitlements.of(subscription),
      consentStore: InMemoryBackupConsent(BackupConsent.granted),
      localData: LocalDataGuard(
        owner: InMemoryLocalDataOwner('fake-user'),
        data: phone ?? _Training(),
      ),
      purchases: FakePurchases(),
      openUrl: (_) async => true,
    ),
  );

  Future<void> armed(
    WidgetTester tester, {
    bool keepPhone = false,
    bool wide = false,
  }) async {
    if (wide) {
      await into(tester, find.byKey(DeletionChoice.wideKey));
      await tester.tap(find.byKey(DeletionChoice.wideKey));
      await settle(tester);
    }
    if (keepPhone) {
      await into(tester, find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await settle(tester);
    }
    await into(tester, find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'DELETE');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    await into(tester, find.byType(MarkPill));
    await into(tester, find.text('Keep my account'));
  }

  Future<void> deleteIt(
    WidgetTester tester, {
    bool keepPhone = false,
    bool wide = false,
  }) async {
    await armed(tester, keepPhone: keepPhone, wide: wide);
    await tester.tap(find.byType(MarkPill));
    await settle(tester);
  }

  everySize('delete-f', deleting);
  everySize('delete-f-armed', deleting, then: armed);
  // The switch the other way, with the longer sentence under it.
  everySize(
    'delete-f-keeping',
    deleting,
    then: (tester) async {
      await into(tester, find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await settle(tester);
      await into(tester, find.textContaining('stay on this phone'));
    },
  );
  everySize(
    'delete-f-kept',
    () => deleting(subscription: CoachSubscription.none),
    then: (tester) async {
      await deleteIt(tester, keepPhone: true);
      await into(tester, find.textContaining('still on this phone'));
    },
  );
  everySize(
    'delete-f-everything',
    deleting,
    then: (tester) async {
      await into(tester, find.byKey(DeletionChoice.wideKey));
      await tester.tap(find.byKey(DeletionChoice.wideKey));
    },
  );
  for (final (
        String name,
        Widget Function() screen,
        Future<void> Function(WidgetTester) then,
      )
      in <(String, Widget Function(), Future<void> Function(WidgetTester))>[
        (
          'no-subscription',
          () => deleting(subscription: CoachSubscription.none),
          settle,
        ),
        (
          'everything-armed',
          deleting,
          (tester) => armed(tester, keepPhone: true, wide: true),
        ),
        ('busy', () => deleting(deleter: const _NeverAnswers()), deleteIt),
        (
          'refused',
          () => deleting(
            signedIn: false,
            subscription: CoachSubscription.none,
            deleter: const _Refuses(
              'Please sign in again, then retry the deletion.',
            ),
          ),
          deleteIt,
        ),
      ]) {
    testWidgets('delete, $name', (tester) async {
      await draw(tester, 'delete-f-$name', screen(), then: then);
    });
  }

  const _Deletes keptForLift = _Deletes(
    AccountDeletionResult(
      accountDeleted: false,
      retainedReason: 'other_app_data',
    ),
  );
  everySize(
    'delete-f-done',
    () => deleting(deleter: keptForLift),
    then: deleteIt,
  );
  for (final (
        String name,
        Widget Function() screen,
        Future<void> Function(WidgetTester) then,
      )
      in <(String, Widget Function(), Future<void> Function(WidgetTester))>[
        (
          'login-too',
          () => deleting(subscription: CoachSubscription.none),
          deleteIt,
        ),
        (
          'everything',
          () => deleting(subscription: CoachSubscription.none),
          (tester) => deleteIt(tester, wide: true),
        ),
        (
          'login-stuck',
          () => deleting(
            subscription: CoachSubscription.none,
            deleter: const _Deletes(
              AccountDeletionResult(accountDeleted: false),
            ),
          ),
          (tester) => deleteIt(tester, keepPhone: true),
        ),
        (
          'phone-not-erased',
          () => deleting(
            subscription: CoachSubscription.none,
            phone: _WillNotErase(),
          ),
          deleteIt,
        ),
      ]) {
    testWidgets('deleted, $name', (tester) async {
      await draw(tester, 'delete-f-done-$name', screen(), then: then);
    });
  }
}

class _Deletes implements AccountDeleter {
  const _Deletes([
    this.result = const AccountDeletionResult(accountDeleted: true),
  ]);

  final AccountDeletionResult result;

  @override
  Future<AccountDeletionResult> deleteAccount({
    required DeletionScope scope,
  }) async => result;
}

class _NeverAnswers implements AccountDeleter {
  const _NeverAnswers();

  @override
  Future<AccountDeletionResult> deleteAccount({required DeletionScope scope}) =>
      Completer<AccountDeletionResult>().future;
}

class _Refuses implements AccountDeleter {
  const _Refuses(this.message);

  final String message;

  @override
  Future<AccountDeletionResult> deleteAccount({
    required DeletionScope scope,
  }) async => throw AccountDeletionException(message);
}

class _Training implements LocalTrainingData {
  bool _has = true;

  @override
  Future<bool> isEmpty() async => !_has;

  @override
  Future<void> eraseAll() async => _has = false;
}

class _WillNotErase implements LocalTrainingData {
  @override
  Future<bool> isEmpty() async => false;

  @override
  Future<void> eraseAll() async => throw StateError('the disk is full');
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
