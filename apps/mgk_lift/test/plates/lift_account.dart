/// The real screens round a lifter's account (piece L8 of
/// docs/lift-3.0.0.md). Every name and address is made up.
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_account.dart
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_auth/mgk_auth.dart' show EmailFailure;
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/auth/data/fake_auth.dart';
import 'package:mgk_lift/src/features/auth/domain/account.dart';
import 'package:mgk_lift/src/features/auth/presentation/sign_in_screen.dart';
import 'package:mgk_lift/src/features/coaching/data/supabase_coach_memory.dart';
import 'package:mgk_lift/src/features/entitlement/domain/entitlement.dart';
import 'package:mgk_lift/src/features/legal/data/account_deletion_service.dart';
import 'package:mgk_lift/src/features/legal/domain/account_deleter.dart';
import 'package:mgk_lift/src/features/legal/domain/legal_copy.dart';
import 'package:mgk_lift/src/features/legal/presentation/delete_account_screen.dart';
import 'package:mgk_lift/src/features/legal/presentation/legal_document_screen.dart';
import 'package:mgk_lift/src/features/legal/presentation/legal_screen.dart';
import 'package:mgk_lift/src/features/legal/presentation/medical_disclaimer_screen.dart';
import 'package:mgk_lift/src/features/onboarding/presentation/welcome_screen.dart';
import 'package:mgk_lift/src/features/purchases/domain/purchases.dart';
import 'package:mgk_lift/src/features/purchases/presentation/sales_screen.dart';
import 'package:mgk_lift/src/features/settings/domain/unit_preferences.dart';
import 'package:mgk_lift/src/features/settings/presentation/account_screen.dart';
import 'package:mgk_lift/src/features/settings/presentation/credits_screen.dart';
import 'package:mgk_lift/src/features/settings/presentation/settings_screen.dart';
import 'package:mgk_lift/src/features/sync/domain/sync_status.dart';
import 'package:mgk_lift/src/features/sync/presentation/backup_scheduler.dart';
import 'package:mgk_lift/src/features/tracking/domain/rest_alerts.dart';
import 'package:mgk_ui/mgk_ui.dart' show DestructiveButton, EmailSignInSteps;

import '../tracking/phone_sizes.dart' show bringIntoView;
import 'plate.dart';

final DateTime _now = DateTime(2027, 1, 14, 18, 30);

const String _address = 'sam@example.com';

const Account _sam = Account(id: 'u', email: _address, name: 'Sam Lifter');

/// The whole of a page that scrolls, on a phone's width.
const Size _long = Size(393, 1300);

Future<void> _draw(
  WidgetTester tester,
  String name,
  Widget child, {
  Size size = kPhone,
  double text = 1,
  double keyboard = 0,
  Future<void> Function()? then,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  Future<void> settle() async {
    for (var i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  // Nothing of the plate before this one is left in it.
  tester.view.resetViewInsets();
  await tester.pumpWidget(const SizedBox());
  await plate(
    tester,
    'acct-$name',
    child,
    size: size,
    drive: (tester) async {
      await settle();
      if (then != null) {
        await then();
        await settle();
      }
      if (keyboard > 0) {
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
        await settle();
      }
    },
  );
}

/// The smallest phone with the largest text.
Future<void> _tight(
  WidgetTester tester,
  String name,
  Widget child, {
  Future<void> Function()? then,
}) => _draw(tester, name, child, size: kSmallPhone, text: 2, then: then);

BackupStatus _saved() => BackupStatus(
  pending: SyncPending(
    workouts: 0,
    lastSyncedAt: _now.subtract(const Duration(minutes: 3)),
  ),
);

SettingsScreen _settings({
  BackupStatus? backup,
  bool signedIn = true,
  bool coach = true,
}) => SettingsScreen(
  initial: const UnitPreferences(),
  store: signedIn ? InMemoryUnitPreferences() : null,
  isSignedIn: signedIn,
  email: signedIn ? _sam.email : null,
  name: signedIn ? _sam.name : null,
  planLabel: signedIn ? 'Subscribed' : null,
  backup: ValueNotifier<BackupStatus>(backup ?? _saved()),
  coachMemory: FakeCoachMemory(),
  useCoach: coach,
  onUseCoachChanged: (_) {},
  restAlerts: FakeRestAlerts(isAllowed: true),
  onShowAround: () {},
  onSignIn: () {},
  now: _now,
);

AccountScreen _account(BackupStatus status, {String? name = 'Sam Lifter'}) =>
    AccountScreen(
      email: _sam.email,
      name: name,
      backup: ValueNotifier<BackupStatus>(status),
      planLabel: 'Subscribed',
      onSyncNow: () {},
      onSignIn: () {},
      onRestorePurchases: () async {},
      onManageSubscription: () {},
      onSignOut: () {},
      auth: FakeAuth(account: _sam, nameFailure: AuthFailure.unavailable),
      deleter: FakeAccountDeleter(),
      now: _now,
    );

void main() {
  testWidgets('settings', (tester) async {
    await _draw(tester, '1-settings-full', _settings(), size: _long);
    await _draw(tester, '1-settings-phone', _settings());
  });
  testWidgets('settings, signed out', (tester) async {
    await _draw(
      tester,
      '1-settings-signed-out',
      _settings(
        signedIn: false,
        coach: false,
        backup: const BackupStatus(
          state: BackupState.signedOut,
          pending: SyncPending(workouts: 9, lastSyncedAt: null),
        ),
      ),
    );
  });
  testWidgets('settings, backup needs the lifter', (tester) async {
    await _draw(
      tester,
      '1-settings-weight',
      _settings(
        backup: const BackupStatus(
          state: BackupState.expired,
          pending: SyncPending(workouts: 2, lastSyncedAt: null),
        ),
      ),
      then: () => tester.tap(find.text('Weight')),
    );
  });
  testWidgets('settings, small and large', (tester) async {
    await _tight(tester, '1-settings-small-large-text', _settings());
    await _tight(
      tester,
      '1-settings-small-large-text-coach',
      _settings(),
      then: () => bringIntoView(tester, find.text('Use the AI coach')),
    );
  });

  testWidgets('account', (tester) async {
    await _draw(tester, '2-account-full', _account(_saved()), size: _long);
  });
  testWidgets('account, backing up', (tester) async {
    await _draw(
      tester,
      '2-account-waiting',
      _account(
        const BackupStatus(
          state: BackupState.running,
          pending: SyncPending(workouts: 2, lastSyncedAt: null),
        ),
      ),
    );
  });
  testWidgets('account, backup failed', (tester) async {
    await _draw(
      tester,
      '2-account-failed',
      _account(
        const BackupStatus(
          state: BackupState.failed,
          pending: SyncPending(
            workouts: 2,
            lastSyncedAt: null,
            rejected: <RejectedWorkout>[
              RejectedWorkout(
                id: 'w',
                name: 'Push',
                isTemplate: false,
                detail: '22003: numeric field overflow',
              ),
            ],
          ),
        ),
      ),
    );
  });
  testWidgets('account, small and large', (tester) async {
    await _tight(tester, '2-account-small-large-text', _account(_saved()));
  });

  Future<void> rename(WidgetTester tester) async {
    await tester.ensureVisible(find.widgetWithText(LiftRow, 'Name'));
    await tester.tap(find.widgetWithText(LiftRow, 'Name'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('SAVE'));
  }

  testWidgets('the name', (tester) async {
    await _draw(
      tester,
      '3-name-failed',
      _account(_saved()),
      keyboard: 300,
      then: () => rename(tester),
    );
    await _tight(
      tester,
      '3-name-small-large-text',
      _account(_saved(), name: null),
      then: () async {
        final row = find.widgetWithText(LiftRow, 'Name');
        await bringIntoView(tester, row);
        await tester.tap(row);
      },
    );
  });

  testWidgets('credits', (tester) async {
    await _draw(tester, '4-credits-full', const CreditsScreen());
    await _tight(tester, '4-credits-small-large-text', const CreditsScreen());
  });

  SignInScreen signIn(FakeAuth auth, {bool email = false, int pending = 0}) =>
      SignInScreen(
        auth: auth,
        emailFirst: email,
        pendingWorkouts: pending,
        clock: () => _now,
      );

  Future<void> press(WidgetTester tester, Finder button) async {
    await tester.ensureVisible(button);
    await tester.tap(button);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> address(WidgetTester tester, String email) async {
    await tester.enterText(find.byKey(EmailSignInSteps.emailFieldKey), email);
    await press(tester, find.widgetWithText(FilledButton, 'Continue'));
  }

  Future<void> create(WidgetTester tester) async {
    await address(tester, _address);
    await tester.enterText(
      find.byKey(EmailSignInSteps.passwordFieldKey),
      'lifting-1',
    );
    await press(tester, find.widgetWithText(FilledButton, 'Create account'));
  }

  testWidgets('sign in, the choices', (tester) async {
    await _draw(tester, '5-signin-choices', signIn(FakeAuth(), pending: 9));
    await _draw(
      tester,
      '5-signin-failed',
      signIn(FakeAuth(failWith: AuthFailure.unavailable)),
      then: () => press(tester, find.text('Continue with Google')),
    );
    await _draw(
      tester,
      '5-signin-waiting',
      signIn(_SlowAuth()),
      then: () => press(tester, find.text('Continue with Apple')),
    );
    await _tight(
      tester,
      '5-signin-small-large-text',
      signIn(FakeAuth(), pending: 9),
    );
  });
  testWidgets('sign in, with an address', (tester) async {
    await _draw(
      tester,
      '5-signin-email',
      signIn(FakeAuth(), email: true),
      keyboard: 300,
    );
    await _draw(
      tester,
      '5-signin-email-failed',
      signIn(FakeAuth(emailFailure: EmailFailure.unavailable), email: true),
      then: () => address(tester, _address),
    );
    await _draw(
      tester,
      '5-signin-create',
      signIn(FakeAuth(), email: true),
      then: () async {
        await address(tester, _address);
        await tester.enterText(
          find.byKey(EmailSignInSteps.passwordFieldKey),
          'lifting',
        );
      },
    );
    await _draw(
      tester,
      '5-signin-code',
      signIn(FakeAuth(), email: true),
      then: () => create(tester),
    );
    await _draw(
      tester,
      '5-signin-name',
      signIn(FakeAuth(), email: true),
      then: () async {
        await create(tester);
        await tester.enterText(
          find.byKey(EmailSignInSteps.codeFieldKey),
          FakeAuth.code,
        );
      },
    );
    await _tight(
      tester,
      '5-signin-create-small-large-text',
      signIn(FakeAuth(), email: true),
      then: () => address(tester, _address),
    );
  });

  testWidgets('the welcome', (tester) async {
    final welcome = WelcomeScreen(onGetStarted: () {}, onHaveAccount: () {});
    await _draw(tester, '6-welcome-full', welcome);
    await _tight(tester, '6-welcome-small-large-text', welcome);
  });
  testWidgets('the medical disclaimer', (tester) async {
    final gate = MedicalDisclaimerScreen(
      onAcknowledge: () {},
      onDecline: () {},
    );
    await _draw(tester, '7-disclaimer-gate', gate);
    await _draw(
      tester,
      '7-disclaimer-reference',
      const MedicalDisclaimerScreen(),
    );
    await _tight(tester, '7-disclaimer-small-large-text', gate);
  });

  SalesScreen sales(Purchases store, {bool known = true}) => SalesScreen(
    flow: PurchaseFlow(
      purchases: store,
      gate: EntitlementGate(source: FakeEntitlements(Entitlement.none)),
    ),
    offers: known
        ? const <PurchaseOffer>[FakePurchases.coach, FakePurchases.premiumCoach]
        : const <PurchaseOffer>[],
    platform: TargetPlatform.iOS,
  );

  testWidgets('the sales screen', (tester) async {
    await _draw(tester, '8-sales-full', sales(FakePurchases()));
    await _draw(tester, '8-sales-loading', sales(_SlowStore(), known: false));
    await _draw(
      tester,
      '8-sales-failed',
      sales(FakePurchases(onRestore: PurchaseStatus.failed)),
      then: () => press(tester, find.text('Restore')),
    );
    await _draw(
      tester,
      '8-sales-small',
      sales(FakePurchases()),
      size: const Size(320, 568),
    );
    await _draw(
      tester,
      '8-sales-small-foot',
      sales(FakePurchases()),
      size: const Size(320, 568),
      then: () => tester.ensureVisible(find.text('Privacy')),
    );
    await _tight(tester, '8-sales-small-large-text', sales(FakePurchases()));
    await _tight(
      tester,
      '8-sales-small-large-text-foot',
      sales(FakePurchases()),
      then: () => tester.ensureVisible(find.text('Privacy')),
    );
  });

  FakeAuth samsAuth() => FakeAuth(account: _sam);
  DeleteAccountScreen delete(AccountDeleter deleter) => DeleteAccountScreen(
    auth: samsAuth(),
    deleter: deleter,
    eraseThisPhone: () async {},
    onManageSubscription: () {},
    platform: TargetPlatform.iOS,
  );
  Future<void> confirm(WidgetTester tester) async {
    await bringIntoView(tester, find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'DELETE');
    await tester.pump(const Duration(milliseconds: 300));
    await press(tester, find.byType(DestructiveButton));
  }

  testWidgets('the legal screens', (tester) async {
    final legal = LegalScreen(
      email: _address,
      auth: samsAuth(),
      deleter: FakeAccountDeleter(),
    );
    await _draw(tester, '9-legal-full', legal);
    await _tight(tester, '9-legal-small-large-text', legal);
    await _draw(
      tester,
      '9-document-full',
      const LegalDocumentScreen(document: privacyPolicy),
      size: _long,
    );
    await _tight(
      tester,
      '9-document-small-large-text',
      const LegalDocumentScreen(document: privacyPolicy),
    );
  });
  testWidgets('deleting an account', (tester) async {
    await _draw(
      tester,
      '10-delete-full',
      delete(FakeAccountDeleter()),
      size: _long,
    );
    await _draw(
      tester,
      '10-delete-waiting',
      delete(_SlowDeleter()),
      size: _long,
      then: () => confirm(tester),
    );
    await _draw(
      tester,
      '10-delete-failed',
      delete(_NoDeleter()),
      size: _long,
      then: () => confirm(tester),
    );
    await _draw(
      tester,
      '10-delete-done',
      delete(FakeAccountDeleter()),
      then: () => confirm(tester),
    );
    await _tight(
      tester,
      '10-delete-small-large-text',
      delete(FakeAccountDeleter()),
    );
    await _tight(
      tester,
      '10-delete-small-large-text-foot',
      delete(FakeAccountDeleter()),
      then: () => bringIntoView(tester, find.text('Keep my account')),
    );
  });
}

/// The server has not answered yet.
class _SlowDeleter implements AccountDeleter {
  @override
  Future<AccountDeletionResult> deleteAccount({required DeletionScope scope}) =>
      Completer<AccountDeletionResult>().future;
}

/// The server could not do it.
class _NoDeleter implements AccountDeleter {
  @override
  Future<AccountDeletionResult> deleteAccount({
    required DeletionScope scope,
  }) async => throw const AccountDeletionException(
    'The server could not complete the deletion.',
  );
}

/// The store has not answered yet.
class _SlowStore extends FakePurchases {
  @override
  Future<List<PurchaseOffer>> offers() =>
      Completer<List<PurchaseOffer>>().future;
}

/// Apple's sheet is up and has not answered.
class _SlowAuth extends FakeAuth {
  @override
  Future<ProviderOutcome> signInWithApple() =>
      Completer<ProviderOutcome>().future;
}
