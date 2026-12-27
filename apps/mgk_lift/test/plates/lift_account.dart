/// The real screens round a lifter's account (piece L8 of
/// docs/lift-3.0.0.md). Every name and address is made up.
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_account.dart
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/auth/data/fake_auth.dart';
import 'package:mgk_lift/src/features/auth/domain/account.dart';
import 'package:mgk_lift/src/features/coaching/data/supabase_coach_memory.dart';
import 'package:mgk_lift/src/features/legal/data/account_deletion_service.dart';
import 'package:mgk_lift/src/features/settings/domain/unit_preferences.dart';
import 'package:mgk_lift/src/features/settings/presentation/account_screen.dart';
import 'package:mgk_lift/src/features/settings/presentation/credits_screen.dart';
import 'package:mgk_lift/src/features/settings/presentation/settings_screen.dart';
import 'package:mgk_lift/src/features/sync/domain/sync_status.dart';
import 'package:mgk_lift/src/features/sync/presentation/backup_scheduler.dart';
import 'package:mgk_lift/src/features/tracking/domain/rest_alerts.dart';

import '../tracking/phone_sizes.dart' show bringIntoView;
import 'plate.dart';

final DateTime _now = DateTime(2027, 1, 14, 18, 30);

const Account _sam = Account(
  id: 'u',
  email: 'sam@example.com',
  name: 'Sam Lifter',
);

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
}
