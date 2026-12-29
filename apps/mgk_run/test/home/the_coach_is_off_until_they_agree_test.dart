import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/preview/fake_coach_service.dart';
import 'package:mgk_run/preview/fake_plan_client.dart';
import 'package:mgk_run/preview/fake_purchases.dart';
import 'package:mgk_run/src/features/coaching/data/entitlement_repository.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/data/plan_store.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_off.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_subscription.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/presentation/adjust_reasons_sheet.dart';
import 'package:mgk_run/src/features/coaching/presentation/ai_consent_sheet.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_conversation.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/home/presentation/plan_tab.dart';
import 'package:mgk_run/src/features/home/presentation/today_coach_line.dart';
import 'package:mgk_run/src/features/legal/domain/disclaimer_store.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_run/src/features/recording/presentation/run_summary_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// **A subscriber whose yes was to version 1, opening 2.0.0.**
///
/// The coach is off and says so where it would have spoken. The question comes
/// up when they go to use it and at no other time, and nothing else changes.
void main() {
  late InMemoryAiConsentStore consent;
  late InMemoryPlanStore plans;

  setUp(() {
    consent = InMemoryAiConsentStore(userId: () => 'fake-user')
      ..seed('fake-user', AiConsent(version: 1, at: DateTime.utc(2026, 10)));
    plans = InMemoryPlanStore();
  });

  final aRun = RunSummary(
    id: 'run-1',
    startedAt: DateTime.now().subtract(const Duration(days: 1)),
    duration: const Duration(minutes: 27, seconds: 45),
    distanceMeters: 5230,
    avgPaceSecondsPerKm: 318,
  );

  /// Under way, with a session every day, so today always has one.
  Future<void> aPlan() async {
    final today = DateTime.now();
    await PlanRepository(
      store: plans,
      now: () => today.subtract(const Duration(days: 14)),
    ).create(
      RunnerProfile(
        goalDistanceMeters: 42195,
        eventDate: today.add(const Duration(days: 98)),
        currentWeeklyMeters: 50000,
        longestRecentMeters: 18000,
        daysPerWeek: 7,
        availableWeekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
      ),
    );
  }

  /// Nothing missed, which would put its own question in place of the line.
  final everyDayUntilToday = <RunSummary>[
    for (var ago = 1; ago <= 14; ago++)
      RunSummary(
        id: 'run-$ago',
        startedAt: DateTime.now().subtract(Duration(days: ago)),
        duration: const Duration(hours: 2),
        distanceMeters: 21000,
        avgPaceSecondsPerKm: 343,
      ),
  ];

  Future<void> pumpShell(
    WidgetTester tester, {
    int tab = HomeTabs.today,
    CoachAccess access = CoachAccess.subscribed,
    EntitlementRepository? entitlements,
    List<RunSummary> runs = const <RunSummary>[],
  }) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: HomeShell(
          auth: FakeAuthRepository(signedIn: true, email: 'sam@example.com'),
          // A tier that is pinned is never read, so one or the other.
          access: entitlements == null ? access : null,
          entitlements: entitlements,
          aiConsent: consent,
          disclaimer: InMemoryDisclaimerStore(acknowledged: true),
          coach: FakeCoachService(),
          planClient: FakePlanClient(),
          planStore: plans,
          historySource: () async => runs,
          initialTab: tab,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Finder tabCalled(String name) =>
      find.descendant(of: find.byType(IconTabBar), matching: find.text(name));
  final sheet = find.byType(AiConsentSheet);
  final line = find.widgetWithText(CoachBar, CoachOff.line);

  testWidgets('opening the app asks nothing, and nor does looking round', (
    tester,
  ) async {
    await aPlan();
    await pumpShell(tester, runs: <RunSummary>[aRun]);
    for (final name in <String>['Plan', 'Coach', 'You', 'Today']) {
      await press(tester, tabCalled(name));
      expect(sheet, findsNothing, reason: name);
    }
    expect(consent.answerFor('fake-user')!.version, 1);
  });

  testWidgets('a subscriber Apple bills is sent to the App Store, on an '
      'Android phone too', (tester) async {
    await pumpShell(
      tester,
      entitlements: const FakeEntitlements.of(
        CoachSubscription(
          tier: CoachTier.coach,
          standing: SubscriptionStanding.active,
          store: BillingStore.appStore,
        ),
      ),
    );
    await press(tester, tabCalled('Coach'));

    expect(
      find.textContaining('You can cancel it in the App Store.'),
      findsOneWidget,
    );
    expect(find.textContaining('Google Play'), findsNothing);
  });

  testWidgets('the Coach tab says it is off, that they still pay, and holds '
      'the way to the question', (tester) async {
    await pumpShell(tester);
    await press(tester, tabCalled('Coach'));

    expect(find.text(CoachOff.title), findsOneWidget);
    expect(find.textContaining(CoachOff.rest), findsOneWidget);
    // No row to say which store, so this phone's: a test runs as Android.
    expect(
      find.textContaining('You can cancel it in Google Play.'),
      findsOneWidget,
    );

    await press(tester, find.widgetWithText(PillButton, CoachOff.action));
    expect(find.text(AiConsentSheet.askedAgain), findsOneWidget);

    await press(tester, find.text(AiConsentSheet.notNowLabel));
    expect(find.text(CoachOff.title), findsOneWidget);
    // Nothing is sent or deleted.
    expect(consent.answerFor('fake-user')!.version, 1);
    expect(consent.withdrawals, 0);

    await press(tester, find.widgetWithText(PillButton, CoachOff.action));
    await press(tester, find.text(AiConsentSheet.agreeLabel));
    expect(find.byType(CoachConversation), findsOneWidget);
    expect(consent.answerFor('fake-user')!.version, 2);
  });

  testWidgets('somebody never asked is not told they are asked again', (
    tester,
  ) async {
    consent = InMemoryAiConsentStore(userId: () => 'fake-user');
    await pumpShell(tester, tab: HomeTabs.coach);
    await press(tester, find.widgetWithText(PillButton, CoachOff.action));

    expect(sheet, findsOneWidget);
    expect(find.text(AiConsentSheet.askedAgain), findsNothing);
  });

  testWidgets('its line on Today and on Plan says so and opens the question', (
    tester,
  ) async {
    await aPlan();
    await pumpShell(tester, runs: everyDayUntilToday);
    for (final (String name, Type screen) in <(String, Type)>[
      ('Today', TodayCoachLine),
      ('Plan', PlanTab),
    ]) {
      await press(tester, tabCalled(name));
      final here = find.descendant(of: find.byType(screen), matching: line);
      expect(here, findsOneWidget, reason: name);
      await press(tester, here);
      expect(sheet, findsOneWidget, reason: name);
      await press(tester, find.text(AiConsentSheet.notNowLabel));
      // The bar they pressed already says it, so it is not said twice.
      expect(find.text(CoachOff.statement), findsNothing, reason: name);
      expect(here, findsOneWidget, reason: name);
    }

    // And goes once they agree.
    await press(tester, line.last);
    await press(tester, find.text(AiConsentSheet.agreeLabel));
    for (final name in <String>['Today', 'Plan']) {
      await press(tester, tabCalled(name));
      expect(line, findsNothing, reason: name);
    }
  });

  testWidgets('on a run too, where what the app found in it stays', (
    tester,
  ) async {
    await pumpShell(tester, tab: HomeTabs.you, runs: <RunSummary>[aRun]);
    await tester.scrollUntilVisible(
      find.text('5.23 km').hitTestable(),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await press(tester, find.text('5.23 km').last);
    expect(find.byType(RunSummaryScreen), findsOneWidget);

    await tester.ensureVisible(line);
    await tester.pumpAndSettle();
    await press(tester, line);
    expect(sheet, findsOneWidget);
    await press(tester, find.text(AiConsentSheet.notNowLabel));
    expect(find.byType(RunSummaryScreen), findsOneWidget);
    expect(find.text(CoachOff.statement), findsNothing);
    expect(line, findsOneWidget);
  });

  testWidgets('"Adjust this week" asks before it asks for a reason', (
    tester,
  ) async {
    await aPlan();
    await pumpShell(tester, tab: HomeTabs.plan);
    await press(tester, find.text('Adjust this week'));

    expect(sheet, findsOneWidget);
    expect(find.byType(AdjustReasonsSheet), findsNothing);
    await press(tester, find.text(AiConsentSheet.notNowLabel));
    expect(find.byType(AdjustReasonsSheet), findsNothing);
    // The coach's bar is just above the button and says it already.
    expect(find.text(CoachOff.statement), findsNothing);
    expect(line.hitTestable(), findsOneWidget);

    await press(tester, find.text('Adjust this week'));
    await press(tester, find.text(AiConsentSheet.agreeLabel));
    expect(find.byType(AdjustReasonsSheet), findsOneWidget);
  });

  testWidgets('building a plan says so when they say no', (tester) async {
    await pumpShell(tester, tab: HomeTabs.plan);
    await press(tester, find.text('Build a plan'));
    await press(tester, find.text(AiConsentSheet.notNowLabel));

    expect(find.text(CoachOff.statement), findsOneWidget);
    expect(find.text('Build a plan'), findsOneWidget);
  });

  testWidgets('somebody with no subscription sees what they saw before', (
    tester,
  ) async {
    await aPlan();
    await pumpShell(tester, access: CoachAccess.free);
    for (final name in <String>['Today', 'Plan']) {
      await press(tester, tabCalled(name));
      expect(line, findsNothing, reason: name);
    }
    expect(find.byType(CoachBar), findsWidgets);
  });

  testWidgets('taken back, the lines say so again and the tab asks again', (
    tester,
  ) async {
    await consent.grant();
    await aPlan();
    await pumpShell(tester);
    expect(line, findsNothing);

    await consent.withdraw();
    await press(tester, tabCalled('Plan'));
    expect(line, findsOneWidget);
    await press(tester, tabCalled('Coach'));
    await press(tester, find.widgetWithText(PillButton, CoachOff.action));
    expect(sheet, findsOneWidget);
    // An answer taken back is not an older answer.
    expect(find.text(AiConsentSheet.askedAgain), findsNothing);
  });
}
