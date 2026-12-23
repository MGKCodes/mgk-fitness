import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/preview/fake_purchases.dart';
import 'package:mgk_run/src/features/auth/presentation/form_pieces.dart';
import 'package:mgk_run/src/features/auth/presentation/sign_in_screen.dart';
import 'package:mgk_run/src/features/coaching/data/entitlement_repository.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_subscription.dart';
import 'package:mgk_run/src/features/coaching/presentation/purchase_screen.dart';
import 'package:mgk_run/src/features/legal/domain/account_deleter.dart';
import 'package:mgk_run/src/features/legal/presentation/delete_account_screen.dart';
import 'package:mgk_run/src/features/settings/domain/backup_consent.dart';
import 'package:mgk_run/src/features/settings/presentation/backup_consent_prompt.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// F18: five presses of Tab in a consent dialog never reached an answer. The
/// focus itself is `mgk_ui`'s and tested there; this is the screens where not
/// reaching a button, or reaching the wrong one, matters most.
class _Deleter implements AccountDeleter {
  int calls = 0;

  @override
  Future<AccountDeletionResult> deleteAccount({
    required DeletionScope scope,
  }) async {
    calls++;
    return const AccountDeletionResult(accountDeleted: true);
  }
}

class _NotBought implements EntitlementRepository {
  @override
  Future<CoachAccess> access() async => CoachAccess.free;

  @override
  Future<CoachSubscription> subscription() async => CoachSubscription.none;
}

void main() {
  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pump();
  }

  bool on(Finder target) {
    final BuildContext? at = FocusManager.instance.primaryFocus?.context;
    if (at == null) return false;
    return find
        .descendant(
          of: target,
          matching: find.byElementPredicate((Element e) => identical(e, at)),
        )
        .evaluate()
        .isNotEmpty;
  }

  /// Presses Tab until the focus is on [target], or fails.
  Future<void> tabTo(WidgetTester tester, Finder target) async {
    for (int i = 0; i < 25; i++) {
      await press(tester, LogicalKeyboardKey.tab);
      if (on(target)) return;
    }
    fail('Tab never reached $target');
  }

  final Map<
    String,
    (
      String yes,
      String no,
      Future<BackupConsent?> Function(BuildContext context) ask,
    )
  >
  questions =
      <String, (String, String, Future<BackupConsent?> Function(BuildContext))>{
        'at sign-in': (
          'Back it up',
          'Keep it on this phone only',
          askBackupConsent,
        ),
        'after some runs': (
          'Back them up',
          'Keep them on this phone only',
          (BuildContext context) => askKeepRunsSafe(context, runs: 3),
        ),
      };

  questions.forEach((String when, (String, String, Function) question) {
    final (String yes, String no, Function ask) = question;

    Future<List<BackupConsent?>> open(WidgetTester tester) async {
      final List<BackupConsent?> answers = <BackupConsent?>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Builder(
            builder: (BuildContext context) => Scaffold(
              body: PillButton(
                label: 'open',
                onPressed: () async =>
                    answers.add(await ask(context) as BackupConsent?),
              ),
            ),
          ),
        ),
      );
      await press(tester, LogicalKeyboardKey.tab);
      await press(tester, LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      return answers;
    }

    testWidgets('the backup question $when: yes, then no, then round again', (
      tester,
    ) async {
      final List<BackupConsent?> answers = await open(tester);
      // Nothing is chosen for you.
      await press(tester, LogicalKeyboardKey.enter);
      expect(answers, isEmpty);
      for (final String answer in <String>[yes, no, yes, no]) {
        await press(tester, LogicalKeyboardKey.tab);
        expect(on(find.widgetWithText(PillButton, answer)), isTrue);
      }
      expect(answers, isEmpty);
    });

    for (final (String answer, BackupConsent meaning)
        in <(String, BackupConsent)>[
          (yes, BackupConsent.granted),
          (no, BackupConsent.declined),
        ]) {
      testWidgets('the backup question $when: Enter on "$answer"', (
        tester,
      ) async {
        final List<BackupConsent?> answers = await open(tester);
        await tabTo(tester, find.widgetWithText(PillButton, answer));
        await press(tester, LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(answers, <BackupConsent>[meaning]);
        expect(on(find.widgetWithText(PillButton, 'open')), isTrue);
      });
    }
  });

  testWidgets('the paywall: both tiers, then Subscribe, in that order', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: PillButton(
              label: 'open',
              onPressed: () => PurchaseScreen.show(
                context,
                purchases: FakePurchases(),
                entitlements: _NotBought(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    Finder rowOf(String price) => find
        .ancestor(of: find.text(price), matching: find.byType(PressScale))
        .first;
    Finder subscribe() => find.ancestor(
      of: find.textContaining('Subscribe'),
      matching: find.byType(PillButton),
    );

    await tabTo(tester, rowOf('£0.99'));
    await press(tester, LogicalKeyboardKey.tab);
    expect(on(rowOf('£2.99')), isTrue);
    await press(tester, LogicalKeyboardKey.enter);
    expect(find.textContaining('£2.99/month'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.tab);
    expect(on(subscribe()), isTrue);
  });

  testWidgets('the three ways to sign in are walked top to bottom', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: SignInScreen(auth: FakeAuthRepository()),
      ),
    );
    await tester.pumpAndSettle();
    await tabTo(tester, find.widgetWithText(MarkPill, 'Continue with Apple'));
    for (final String next in <String>['Google', 'email']) {
      await press(tester, LogicalKeyboardKey.tab);
      expect(
        on(find.widgetWithText(MarkPill, 'Continue with $next')),
        isTrue,
        reason: next,
      );
    }
  });

  group('deleting the account', () {
    Future<_Deleter> open(WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final _Deleter deleter = _Deleter();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: DeleteAccountScreen(
            auth: FakeAuthRepository(
              signedIn: true,
              email: 'runner@example.com',
            ),
            deleter: deleter,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return deleter;
    }

    Finder button() => find.widgetWithText(MarkPill, "Delete this app's data");

    testWidgets('the button is out of reach until the word is typed', (
      tester,
    ) async {
      final _Deleter deleter = await open(tester);
      for (int i = 0; i < 25; i++) {
        await press(tester, LogicalKeyboardKey.tab);
        expect(on(button()), isFalse);
        // Not Enter on everything: one of the stops leaves the page.
      }
      // Told to press it all the same, it does nothing.
      Actions.maybeInvoke(
        tester.element(
          find.descendant(of: button(), matching: find.byType(CustomPaint)),
        ),
        const ActivateIntent(),
      );
      await tester.pumpAndSettle();
      expect(deleter.calls, 0);
    });

    testWidgets('Enter in the field deletes nothing, on the button it does', (
      tester,
    ) async {
      final _Deleter deleter = await open(tester);
      await tester.enterText(find.byType(TextField), 'DELETE');
      await tester.pump();
      await press(tester, LogicalKeyboardKey.enter);
      expect(deleter.calls, 0);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(deleter.calls, 0);

      await tabTo(tester, button());
      expect(deleter.calls, 0);
      await press(tester, LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(deleter.calls, 1);
    });
  });
}
