import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/auth/data/fake_auth.dart';
import 'package:mgk_lift/src/features/auth/domain/account.dart';
import 'package:mgk_lift/src/features/coaching/data/supabase_coach_memory.dart';
import 'package:mgk_lift/src/features/legal/data/account_deletion_service.dart';
import 'package:mgk_lift/src/features/settings/domain/unit_preferences.dart';
import 'package:mgk_lift/src/features/settings/presentation/account_name_sheet.dart';
import 'package:mgk_lift/src/features/settings/presentation/account_screen.dart';
import 'package:mgk_lift/src/features/settings/presentation/credits_screen.dart';
import 'package:mgk_lift/src/features/settings/presentation/settings_screen.dart';
import 'package:mgk_lift/src/features/sync/domain/sync_status.dart';
import 'package:mgk_lift/src/features/sync/presentation/backup_scheduler.dart';
import 'package:mgk_lift/src/features/tracking/domain/rest_alerts.dart';

import '../tracking/phone_sizes.dart';

const String _longName = 'Bartholomew Featherstonehaugh';
const String _longAddress = 'bartholomew.featherstonehaugh@example.com';

/// The most Settings and the account can have to say, on the phones they are
/// held to: 320 by 568, text at 2x, and both.
void main() {
  final refused = BackupStatus(
    state: BackupState.failed,
    pending: SyncPending(
      workouts: 2,
      lastSyncedAt: DateTime(2027, 1, 13),
      rejected: const <RejectedWorkout>[
        RejectedWorkout(
          id: 'w',
          name: 'Push',
          isTemplate: false,
          detail: '22003: numeric field overflow',
        ),
      ],
    ),
  );

  SettingsScreen settings({ValueChanged<bool>? onCoach}) => SettingsScreen(
    initial: const UnitPreferences(),
    store: InMemoryUnitPreferences(),
    isSignedIn: true,
    email: _longAddress,
    name: _longName,
    planLabel: 'Subscribed',
    backup: ValueNotifier<BackupStatus>(refused),
    coachMemory: FakeCoachMemory(),
    useCoach: true,
    onUseCoachChanged: onCoach ?? (_) {},
    restAlerts: FakeRestAlerts(isAllowed: true),
    onShowAround: () {},
  );

  AccountScreen account(FakeAuth auth, BackupStatus status) => AccountScreen(
    email: _longAddress,
    name: _longName,
    backup: ValueNotifier<BackupStatus>(status),
    planLabel: 'Subscribed',
    onSyncNow: () {},
    onSignIn: () {},
    onRestorePurchases: () async {},
    onManageSubscription: () {},
    onSignOut: () {},
    auth: auth,
    deleter: FakeAccountDeleter(),
  );

  FakeAuth signedIn({AuthFailure? nameFailure}) {
    final auth = FakeAuth(
      account: const Account(id: 'u', email: _longAddress, name: _longName),
      nameFailure: nameFailure,
    );
    addTearDown(auth.dispose);
    return auth;
  }

  for (final phone in kTightPhones) {
    group(phone.name, () {
      testWidgets('Settings, to its foot', (tester) async {
        await pumpPhone(tester, settings(), size: phone.size, text: phone.text);
        await scrollThrough(tester);
        expect(find.text('Credits').hitTestable(), findsOneWidget);
        expect(
          find.text('MGKFitness: Lift $kAppVersion · MGKCodes').hitTestable(),
          findsOneWidget,
        );
      });

      testWidgets('each sheet Settings opens', (tester) async {
        await pumpPhone(tester, settings(), size: phone.size, text: phone.text);
        for (final row in <Finder>[
          find.text('Weight'),
          find.text('Distance'),
          find.text('Rest timer alerts'),
          find.byTooltip('What is sent'),
        ]) {
          await bringIntoView(tester, row);
          await tester.tap(row);
          await tester.pumpAndSettle();
          expect(find.byType(SheetPage), findsOneWidget);
          Navigator.of(tester.element(find.byType(SheetPage))).pop();
          await tester.pumpAndSettle();
        }
      });

      for (final (name, status) in <(String, BackupStatus)>[
        ('refused', refused),
        (
          'running',
          const BackupStatus(
            state: BackupState.running,
            pending: SyncPending(workouts: 2, lastSyncedAt: null),
          ),
        ),
        (
          'expired',
          const BackupStatus(
            state: BackupState.expired,
            pending: SyncPending(workouts: 2, lastSyncedAt: null),
          ),
        ),
      ]) {
        testWidgets('the account, backup $name', (tester) async {
          tester.view.physicalSize = phone.size;
          tester.view.devicePixelRatio = 1;
          final screen = account(signedIn(), status);
          if (name == 'running') {
            // Its spinner never settles.
            tester.platformDispatcher.textScaleFactorTestValue = phone.text;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            addTearDown(tester.view.reset);
            await tester.pumpWidget(MaterialApp(home: screen));
            await tester.pump(const Duration(seconds: 1));
            await tester.drag(find.byType(ListView), const Offset(0, -600));
            await tester.pump(const Duration(seconds: 1));
            return;
          }
          await pumpPhone(tester, screen, size: phone.size, text: phone.text);
          await scrollThrough(tester);
          expect(find.text('Delete account').hitTestable(), findsOneWidget);
        });
      }

      testWidgets('the name, with the keyboard up and a save that failed', (
        tester,
      ) async {
        await pumpPhone(
          tester,
          account(
            signedIn(nameFailure: AuthFailure.unavailable),
            const BackupStatus(),
          ),
          size: phone.size,
          text: phone.text,
        );
        await bringIntoView(tester, find.widgetWithText(LiftRow, 'Name'));
        await tester.tap(find.widgetWithText(LiftRow, 'Name'));
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pumpAndSettle();
        final field = tester.getRect(find.byKey(AccountNameSheet.fieldKey));
        expect(field.bottom, lessThanOrEqualTo(phone.size.height - 260));

        await tester.ensureVisible(find.text('SAVE'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('SAVE'));
        await tester.pumpAndSettle();
        expect(find.text('Your name did not save. Try again.'), findsOneWidget);
      });

      testWidgets('Credits, to its foot', (tester) async {
        await pumpPhone(
          tester,
          const CreditsScreen(),
          size: phone.size,
          text: phone.text,
        );
        await bringIntoView(
          tester,
          find.text('github.com/MGKCodes/mgk-fitness'),
        );
        await scrollThrough(tester);
        expect(
          find.text('github.com/MGKCodes/mgk-fitness').hitTestable(),
          findsOneWidget,
        );
      });
    });
  }

  testWidgets('a screen reader is told what each row is and is set to', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final flips = <bool>[];
    await pumpPhone(tester, settings(onCoach: flips.add));

    expect(find.bySemanticsLabel('Weight, Kilograms'), findsOneWidget);
    expect(find.bySemanticsLabel('Preferences'), findsOneWidget);
    expect(
      find.bySemanticsLabel('$_longName, $_longAddress, Subscribed'),
      findsOneWidget,
    );
    final coach = find.bySemanticsLabel(
      'Use the AI coach, On. What you write is sent to OpenRouter.',
    );
    await bringIntoView(tester, find.text('Use the AI coach'));
    expect(
      tester.getSemantics(coach),
      isSemantics(hasToggledState: true, isToggled: true, hasTapAction: true),
    );
    // The words press the switch too, as the whole row did.
    await tester.tap(find.text('Use the AI coach'));
    expect(flips, <bool>[false]);
    handle.dispose();
  });
}
