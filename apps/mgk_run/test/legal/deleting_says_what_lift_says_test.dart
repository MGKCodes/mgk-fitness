import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_auth/mgk_auth.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/preview/fake_purchases.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_subscription.dart';
import 'package:mgk_run/src/features/legal/domain/account_deleter.dart';
import 'package:mgk_run/src/features/legal/presentation/delete_account_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// Run draws the suite's deletion page in its own look, so its words are a
/// copy. This holds the copy to the shared widgets that Lift still shows.
void main() {
  testWidgets('every shared sentence is on the page, word for word', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(800, 3000);
    addTearDown(tester.view.reset);

    Future<Set<String>> wordsOf(Widget page) async {
      await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: page));
      await tester.pumpAndSettle();
      return tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data ?? '')
          .where((words) => words.isNotEmpty)
          .toSet();
    }

    final Set<String> shared = await wordsOf(
      Scaffold(
        body: Column(
          children: <Widget>[
            StillBillingNotice(store: 'the App Store', onManage: () {}),
            DeletionChoice(
              wide: false,
              onChanged: (_) {},
              otherApp: 'MGKFitness: Lift',
              holds:
                  'Your runs, routes and splits, your runner profile and '
                  'plans, and your coach conversations, with what the coach '
                  'remembered about you.',
            ),
            PhoneCopySwitch(
              value: true,
              onChanged: (_) {},
              erasing:
                  'Your runs, plan, coach conversations, name and photo are '
                  'removed from this phone as well.',
              keeping: _keeping,
            ),
          ],
        ),
      ),
    );
    final Set<String> page = await wordsOf(
      DeleteAccountScreen(
        auth: FakeAuthRepository(signedIn: true, email: 'sam@example.com'),
        deleter: _Never(),
        entitlements: FakeEntitlements.of(
          const CoachSubscription(
            tier: CoachTier.coach,
            standing: SubscriptionStanding.active,
            store: BillingStore.appStore,
          ),
        ),
        localData: LocalDataGuard(
          owner: InMemoryLocalDataOwner('fake-user'),
          data: _Training(),
        ),
        purchases: FakePurchases(),
        openUrl: (_) async => true,
      ),
    );

    // `SectionLabel` prints capitals; the words are what has to match.
    Set<String> plain(Set<String> words) => <String>{
      for (final String each in words) each.toLowerCase(),
    };
    expect(shared, hasLength(greaterThanOrEqualTo(9)));
    expect(plain(shared).difference(plain(page)), isEmpty);

    // With the switch off, the sentence that says what is lost by it.
    expect(find.text(_keeping), findsNothing);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text(_keeping), findsOneWidget);
  });
}

const String _keeping =
    'Your runs and plan stay on this phone. Your name, your photo, your coach '
    'conversations, what the coach remembered from them and the injuries in '
    'your profile are removed from it. Nothing on it is backed up any more.';

class _Never implements AccountDeleter {
  @override
  Future<AccountDeletionResult> deleteAccount({required DeletionScope scope}) =>
      throw UnimplementedError();
}

class _Training implements LocalTrainingData {
  @override
  Future<bool> isEmpty() async => false;

  @override
  Future<void> eraseAll() async {}
}
