import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_conversation.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_gate_sheet.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_coach_line.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/home/presentation/today_coach_line.dart';
import 'package:mgk_run/src/features/legal/domain/disclaimer_store.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// Answers at once, or holds every answer until [release].
class _Chat implements CoachChatClient {
  final List<String> asked = <String>[];
  Completer<void>? _hold;

  void hold() => _hold = Completer<void>();
  void release() {
    _hold?.complete();
    _hold = null;
  }

  @override
  Future<ChatTurn> chat({
    required String brief,
    required List<ChatMessage> history,
    required String message,
  }) async {
    asked.add(message);
    final int turn = asked.length;
    await _hold?.future;
    return ChatTurn(reply: 'Answer $turn.');
  }
}

/// A question that is put in the message box instead of being sent: the one
/// from the coach's line on Today or Plan always, and any other while the coach is answering.
void main() {
  late _Chat chat;
  setUp(() => chat = _Chat());

  Future<void> pumpShell(
    WidgetTester tester, {
    CoachAccess access = CoachAccess.subscribed,
    AiConsentStore? consent,
    bool acknowledged = true,
    int tab = HomeTabs.today,
  }) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = DriftPlanStore(db);
    // Built a week ago, so there is a session today whatever day it is.
    await PlanRepository(
      store: store,
      now: () => DateTime.now().subtract(const Duration(days: 7)),
    ).create(
      RunnerProfile(
        goalDistanceMeters: 42195,
        eventDate: DateTime.now().add(const Duration(days: 112)),
        currentWeeklyMeters: 40000,
        longestRecentMeters: 18000,
        daysPerWeek: 7,
        availableWeekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: HomeShell(
          aiConsent: consent ?? InMemoryAiConsentStore.granted(),
          disclaimer: InMemoryDisclaimerStore(acknowledged: acknowledged),
          access: access,
          auth: FakeAuthRepository(signedIn: true, email: 'sam@example.com'),
          historySource: () async => <RunSummary>[
            RunSummary(
              startedAt: DateTime.now().subtract(const Duration(days: 9)),
              duration: const Duration(minutes: 27, seconds: 45),
              distanceMeters: 5230,
              avgPaceSecondsPerKm: 318,
            ),
          ],
          chatClient: chat,
          planStore: store,
          initialTab: tab,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> goTo(WidgetTester tester, String tab) async {
    await tester.tap(
      find.descendant(of: find.byType(IconTabBar), matching: find.text(tab)),
    );
    // Not pumpAndSettle: a waiting coach's orb never stops.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> tapLine(WidgetTester tester) async {
    await tester.tap(find.byType(TodayCoachLine));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> send(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  TextEditingController box(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!;

  final question = startsWith('Tell me more about this ');

  group('the coach’s line on Today', () {
    testWidgets('opens the tab with its question ready, and sends nothing', (
      tester,
    ) async {
      await pumpShell(tester);
      await tapLine(tester);

      expect(find.byType(CoachConversation), findsOneWidget);
      expect(chat.asked, isEmpty);
      final text = box(tester).text;
      expect(text, question);
      expect(
        box(tester).selection,
        TextSelection.collapsed(offset: text.length),
      );

      await send(tester);
      expect(chat.asked, <String>[text]);
      expect(box(tester).text, isEmpty);
    });

    testWidgets('leaves an open conversation open', (tester) async {
      await pumpShell(tester);
      await goTo(tester, 'Coach');
      await tester.enterText(find.byType(TextField), 'How am I doing?');
      await send(tester);
      await goTo(tester, 'Today');
      await tapLine(tester);

      expect(chat.asked, <String>['How am I doing?']);
      expect(find.text('How am I doing?'), findsOneWidget);
      expect(find.text('Answer 1.'), findsOneWidget);
      expect(box(tester).text, question);
    });

    testWidgets('keeps what the runner had typed', (tester) async {
      await pumpShell(tester);
      await goTo(tester, 'Coach');
      await tester.enterText(find.byType(TextField), 'What about Tues');
      await goTo(tester, 'Today');
      await tapLine(tester);

      expect(chat.asked, isEmpty);
      expect(box(tester).text, 'What about Tues');
    });

    testWidgets('no permission yet: asked for it, and nothing is ready', (
      tester,
    ) async {
      await pumpShell(tester, consent: InMemoryAiConsentStore());
      await tapLine(tester);
      expect(find.byType(CoachConversation), findsNothing);
      expect(find.text('Not now'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();

      expect(chat.asked, isEmpty);
      expect(find.byType(CoachConversation), findsNothing);
      await goTo(tester, 'Coach');
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('no disclaimer yet: nothing is sent and nothing is ready', (
      tester,
    ) async {
      await pumpShell(tester, acknowledged: false);
      await tapLine(tester);
      expect(chat.asked, isEmpty);
      expect(find.byType(CoachConversation), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('no subscription: the door, and nothing is ready', (
      tester,
    ) async {
      await pumpShell(tester, access: CoachAccess.free);
      await tapLine(tester);
      expect(find.byType(CoachGateSheet), findsOneWidget);
      expect(chat.asked, isEmpty);
      expect(find.byType(CoachConversation), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });
  });

  group('the coach’s line on Plan', () {
    // Which question the line writes depends on the day the test is run.
    Future<void> tapPlanLine(WidgetTester tester) async {
      await tester.ensureVisible(find.byType(PlanCoachLine));
      await tester.pump();
      await tester.tap(find.byType(PlanCoachLine));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('opens the tab with its question ready, and sends nothing', (
      tester,
    ) async {
      await pumpShell(tester, tab: HomeTabs.plan);
      final String asks = tester
          .widget<PlanCoachLine>(find.byType(PlanCoachLine))
          .says
          .question;
      await tapPlanLine(tester);

      expect(find.byType(CoachConversation), findsOneWidget);
      expect(chat.asked, isEmpty);
      expect(box(tester).text, asks);
      expect(
        box(tester).selection,
        TextSelection.collapsed(offset: asks.length),
      );

      await send(tester);
      expect(chat.asked, <String>[asks]);
      expect(box(tester).text, isEmpty);
    });

    testWidgets('keeps what the runner had typed', (tester) async {
      await pumpShell(tester, tab: HomeTabs.plan);
      await goTo(tester, 'Coach');
      await tester.enterText(find.byType(TextField), 'What about Tues');
      await goTo(tester, 'Plan');
      await tapPlanLine(tester);

      expect(chat.asked, isEmpty);
      expect(box(tester).text, 'What about Tues');
    });

    testWidgets('no permission yet: asked for it, and nothing is ready', (
      tester,
    ) async {
      await pumpShell(
        tester,
        consent: InMemoryAiConsentStore(),
        tab: HomeTabs.plan,
      );
      await tapPlanLine(tester);
      expect(find.byType(CoachConversation), findsNothing);
      expect(find.text('Not now'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();

      expect(chat.asked, isEmpty);
      expect(find.byType(CoachConversation), findsNothing);
      await goTo(tester, 'Coach');
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('no disclaimer yet: nothing is sent and nothing is ready', (
      tester,
    ) async {
      await pumpShell(tester, acknowledged: false, tab: HomeTabs.plan);
      await tapPlanLine(tester);
      expect(chat.asked, isEmpty);
      expect(find.byType(CoachConversation), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('no subscription: the door, and nothing is ready', (
      tester,
    ) async {
      await pumpShell(tester, access: CoachAccess.free, tab: HomeTabs.plan);
      await tapPlanLine(tester);
      expect(find.byType(CoachGateSheet), findsOneWidget);
      expect(chat.asked, isEmpty);
      expect(find.byType(CoachConversation), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });
  });

  group('asking while the coach is answering', () {
    Future<void> askWhileWaiting(WidgetTester tester, {String? typed}) async {
      await pumpShell(tester, tab: HomeTabs.coach);
      chat.hold();
      await tester.enterText(find.byType(TextField), 'How am I doing?');
      await send(tester);
      expect(chat.asked, <String>['How am I doing?']);
      if (typed != null) box(tester).text = typed;

      await goTo(tester, 'You');
      await tester.tap(find.text('Ask about this'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(CoachConversation), findsOneWidget);
    }

    testWidgets('keeps the open question, and the new one waits its turn', (
      tester,
    ) async {
      await askWhileWaiting(tester);
      expect(find.text('How am I doing?'), findsOneWidget);
      final waiting = box(tester).text;
      expect(waiting, isNotEmpty);

      chat.release();
      await tester.pumpAndSettle();
      expect(find.text('How am I doing?'), findsOneWidget);
      expect(find.text('Answer 1.'), findsOneWidget);
      expect(chat.asked, hasLength(1));

      await send(tester);
      await tester.pumpAndSettle();
      expect(chat.asked, <String>['How am I doing?', waiting]);
    });

    testWidgets('and what was typed is kept', (tester) async {
      await askWhileWaiting(tester, typed: 'And Tues');
      expect(box(tester).text, 'And Tues');
      expect(find.text('How am I doing?'), findsOneWidget);
      chat.release();
      await tester.pumpAndSettle();
      expect(chat.asked, hasLength(1));
    });
  });
}
