import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/preview/fake_purchases.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/data/entitlement_repository.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_subscription.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/week_adaptation.dart';
import 'package:mgk_run/src/features/coaching/presentation/chat_entry.dart';
import 'package:mgk_run/src/features/coaching/presentation/chat_widgets.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_conversation.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_gate_sheet.dart';
import 'package:mgk_run/src/features/coaching/presentation/purchase_screen.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/legal/domain/disclaimer_store.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_run/src/features/recording/presentation/run_summary_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

/// Answers everything with the same long reply, so a conversation scrolls.
class _Chat implements CoachChatClient {
  final List<String> asked = <String>[];

  @override
  Future<ChatTurn> chat({
    required String brief,
    required List<ChatMessage> history,
    required String message,
  }) async {
    asked.add(message);
    return ChatTurn(
      reply: 'Answer ${asked.length}. ${'Keep the easy runs easy. ' * 20}',
    );
  }
}

/// An entitlement the server can change mid-session.
class _Entitlements implements EntitlementRepository {
  _Entitlements(this.answer);

  CoachAccess answer;

  @override
  Future<CoachAccess> access() async => answer;

  @override
  Future<CoachSubscription> subscription() async => answer.isSubscribed
      ? const CoachSubscription(
          tier: CoachTier.coach,
          standing: SubscriptionStanding.active,
        )
      : CoachSubscription.none;
}

/// The coach has a tab (2.0.0), where it had a mark floating over the others.
void main() {
  late _Chat chat;
  setUp(() => chat = _Chat());

  List<RunSummary> aRun() => <RunSummary>[
    RunSummary(
      id: 'run-1',
      startedAt: DateTime.now().subtract(const Duration(days: 1)),
      duration: const Duration(minutes: 27, seconds: 45),
      distanceMeters: 5230,
      avgPaceSecondsPerKm: 318,
    ),
  ];

  Future<void> pumpShell(
    WidgetTester tester, {
    required EntitlementRepository entitlements,
    List<RunSummary> runs = const <RunSummary>[],
    FakeAuthRepository? auth,
    int tab = HomeTabs.today,
  }) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: HomeShell(
          auth:
              auth ??
              FakeAuthRepository(signedIn: true, email: 'sam@example.com'),
          aiConsent: InMemoryAiConsentStore.granted(),
          disclaimer: InMemoryDisclaimerStore(acknowledged: true),
          entitlements: entitlements,
          purchases: FakePurchases(),
          historySource: () async => runs,
          chatClient: chat,
          initialTab: tab,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> goTo(WidgetTester tester, String tab) async {
    // The tab's own label: "Coach" is also the title of the page it opens.
    await tester.tap(
      find.descendant(of: find.byType(IconTabBar), matching: find.text(tab)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> say(WidgetTester tester, String message) async {
    await tester.enterText(find.byType(TextField), message);
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pumpAndSettle();
  }

  final subscriber = _Entitlements(CoachAccess.subscribed);

  testWidgets('selecting Coach shows the conversation', (tester) async {
    await pumpShell(tester, entitlements: subscriber);
    expect(find.byType(CoachConversation), findsNothing);

    await goTo(tester, 'Coach');

    expect(find.byType(CoachConversation), findsOneWidget);
    expect(find.byType(MessageComposer), findsOneWidget);
    expect(find.byType(IconTabBar), findsOneWidget);
    expect(find.text('How has my training been going?'), findsOneWidget);
    expect(chat.asked, isEmpty, reason: 'looking is not asking');
  });

  testWidgets('and so does opening on it', (tester) async {
    await pumpShell(tester, entitlements: subscriber, tab: HomeTabs.coach);
    expect(find.byType(CoachConversation), findsOneWidget);
  });

  testWidgets('it keeps its place and a half-written message', (tester) async {
    await pumpShell(tester, entitlements: subscriber);
    await goTo(tester, 'Coach');
    await say(tester, 'How am I doing?');
    await say(tester, 'And the long run?');

    final scrollable = find
        .descendant(
          of: find.byType(ConversationView),
          matching: find.byType(Scrollable),
        )
        .first;
    double offset() =>
        tester.state<ScrollableState>(scrollable).position.pixels;
    expect(offset(), greaterThan(0), reason: 'long enough to have scrolled');
    await tester.drag(scrollable, const Offset(0, 150));
    await tester.pumpAndSettle();
    final left = offset();
    await tester.enterText(find.byType(TextField), 'What about Tues');

    await goTo(tester, 'Plan');
    expect(find.byType(CoachConversation), findsNothing);
    await goTo(tester, 'You');
    await goTo(tester, 'Coach');

    expect(offset(), left);
    expect(find.text('What about Tues'), findsOneWidget);
    expect(chat.asked, hasLength(2), reason: 'and nothing was sent');
  });

  testWidgets('without a subscription it is the door, on to the paywall', (
    tester,
  ) async {
    await pumpShell(tester, entitlements: _Entitlements(CoachAccess.free));
    await goTo(tester, 'Coach');

    expect(find.text(CoachGateSheet.title), findsOneWidget);
    expect(find.byType(CoachConversation), findsNothing);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text(CoachGateSheet.seePlansLabel));
    await tester.pumpAndSettle();
    expect(find.byType(PurchaseScreen), findsOneWidget);
    expect(
      find.byType(CoachGateSheet),
      findsNothing,
      reason: 'the door has said it already',
    );
  });

  testWidgets('a subscription bought elsewhere opens it on arrival', (
    tester,
  ) async {
    final entitlements = _Entitlements(CoachAccess.free);
    await pumpShell(tester, entitlements: entitlements);
    await goTo(tester, 'Coach');
    expect(find.text(CoachGateSheet.title), findsOneWidget);
    await goTo(tester, 'Today');

    entitlements.answer = CoachAccess.subscribed;
    await goTo(tester, 'Coach');

    expect(find.byType(CoachConversation), findsOneWidget);
  });

  testWidgets('a tier lost on resume does not close an open conversation, '
      'and shuts the door on the next visit', (tester) async {
    // A read that fails says free, so this is also a paying runner coming
    // back to the app with no signal.
    final entitlements = _Entitlements(CoachAccess.subscribed);
    await pumpShell(tester, entitlements: entitlements);
    await goTo(tester, 'Coach');
    await say(tester, 'How am I doing?');

    entitlements.answer = CoachAccess.free;
    // Every state a phone passes through: a text field on the screen checks
    // that none is skipped.
    for (final state in const <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.byType(CoachConversation), findsOneWidget);

    await goTo(tester, 'Today');
    await goTo(tester, 'Coach');
    expect(find.byType(CoachConversation), findsNothing);
    expect(find.text(CoachGateSheet.title), findsOneWidget);
  });

  testWidgets('its tab says when it has noticed something, until it is read', (
    tester,
  ) async {
    bool marked() => tester
        .widget<IconTabBar>(find.byType(IconTabBar))
        .unread
        .contains(HomeTabs.coach);
    await pumpShell(tester, entitlements: subscriber, runs: aRun());
    expect(marked(), isTrue);
    // Said, not only shown.
    expect(
      tester.getSemantics(find.text('Coach')),
      isSemantics(label: 'Coach', value: 'New'),
    );

    await goTo(tester, 'Coach');
    expect(marked(), isFalse);
    await goTo(tester, 'Today');
    expect(marked(), isFalse);
  });

  testWidgets('a question asked from a run closes the run and shows the tab', (
    tester,
  ) async {
    await pumpShell(
      tester,
      entitlements: subscriber,
      runs: aRun(),
      tab: HomeTabs.you,
    );
    await tester.scrollUntilVisible(
      find.text('5.23 km').hitTestable(),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5.23 km').last);
    await tester.pumpAndSettle();
    expect(find.byType(RunSummaryScreen), findsOneWidget);

    final ask = find.textContaining('Ask');
    await tester.ensureVisible(ask.last);
    await tester.pumpAndSettle();
    await tester.tap(ask.last);
    await tester.pumpAndSettle();

    // In the box for the runner to send, as from the coach's other lines.
    expect(chat.asked, isEmpty);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      contains('About my run on'),
    );
    expect(find.byType(RunSummaryScreen), findsNothing);
    expect(find.byType(CoachConversation), findsOneWidget);
    expect(find.byType(IconTabBar), findsOneWidget);
  });

  testWidgets('every control on it is big enough to press', (tester) async {
    await pumpShell(tester, entitlements: subscriber);
    await goTo(tester, 'Coach');
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });

  group('a proposal', () {
    PlannedSession run(int weekday, SessionKind kind, double km) =>
        PlannedSession(weekday: weekday, kind: kind, distanceMeters: km * 1000);

    Future<List<String>> pumpProposal(
      WidgetTester tester,
      List<SessionChange> changes, {
      UnitSystem unit = UnitSystem.metric,
    }) async {
      final called = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: ProposalCard(
              unit: unit,
              proposal: ChatProposal(
                week: TrainingWeek(
                  skeletonIndex: 1,
                  sessions: <PlannedSession>[
                    run(DateTime.tuesday, SessionKind.easy, 8),
                    run(DateTime.thursday, SessionKind.easy, 11),
                    for (final c in changes) ?c.after,
                  ],
                ),
                changes: changes,
              ),
              onApply: () => called.add('apply'),
              onDecline: () => called.add('decline'),
            ),
          ),
        ),
      );
      return called;
    }

    final shorter = SessionChange(
      weekday: DateTime.sunday,
      before: run(DateTime.sunday, SessionKind.long, 16),
      after: run(DateTime.sunday, SessionKind.long, 12),
    );

    testWidgets('shows now, instead and what the week comes to', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpProposal(tester, <SessionChange>[shorter]);

      for (final text in <String>[
        'Sunday', 'Now', 'Instead', 'Long run', '16', '12', //
        'Week total', '35', '31',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(
        find.bySemanticsLabel('Long run, now 16 km, instead 12 km'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('"Change it" and "Keep" call what Apply and No called', (
      tester,
    ) async {
      final called = await pumpProposal(tester, <SessionChange>[shorter]);

      await tester.tap(find.text('Change it'));
      await tester.pumpAndSettle();
      expect(called, <String>['apply']);

      await tester.tap(find.text('Keep 16'));
      await tester.pumpAndSettle();
      expect(called, <String>['apply', 'decline']);
    });

    testWidgets('its buttons go one above the other in large text', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 900);
      addTearDown(tester.view.reset);
      Offset at(String label) => tester.getCenter(find.text(label));

      await pumpProposal(tester, <SessionChange>[shorter]);
      expect(at('Change it').dy, at('Keep 16').dy);

      // At this width half a row breaks "Change" in two.
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(at('Change it').dy, lessThan(at('Keep 16').dy));
      expect(at('Change it').dx, at('Keep 16').dx);
    });

    testWidgets('names each day when there are several, and a day off', (
      tester,
    ) async {
      await pumpProposal(tester, <SessionChange>[
        SessionChange(
          weekday: DateTime.friday,
          before: run(DateTime.friday, SessionKind.threshold, 8),
          after: run(DateTime.friday, SessionKind.easy, 6),
        ),
        SessionChange(
          weekday: DateTime.sunday,
          before: run(DateTime.sunday, SessionKind.long, 16),
        ),
      ]);

      expect(find.text('This week'), findsOneWidget);
      expect(find.text('Friday'), findsOneWidget);
      expect(find.text('Threshold run to easy run'), findsOneWidget);
      expect(find.text('Sunday'), findsOneWidget);
      expect(find.text('Rest'), findsOneWidget);
      expect(find.text('Keep'), findsOneWidget);
      expect(find.text('25'), findsOneWidget, reason: '8 + 11 + 6');
      expect(find.text('43'), findsOneWidget, reason: '25 - 6 + 8 + 16');
    });
  });
}
