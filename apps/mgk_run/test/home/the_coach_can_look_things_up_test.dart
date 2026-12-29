import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/preview/fake_purchases.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/data/coach_service.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_lookup.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_off.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_subscription.dart';
import 'package:mgk_run/src/features/coaching/data/entitlement_repository.dart';
import 'package:mgk_run/src/features/coaching/presentation/ai_consent_sheet.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_conversation.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_gate_sheet.dart';
import 'package:mgk_run/src/features/history/data/drift_run_repository.dart';
import 'package:mgk_run/src/features/history/data/run_editor.dart';
import 'package:mgk_run/src/features/history/domain/run_draft.dart';
import 'package:mgk_run/src/features/coaching/presentation/purchase_screen.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/legal/domain/disclaimer_store.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Asks for one run and for the best times, and keeps what it was given.
class _Asks implements CoachChatClient, CoachLookupChatClient {
  _Asks(this.day);

  final DateTime day;
  final List<String> answers = <String>[];

  @override
  Future<ChatTurn> chat({
    required String brief,
    required List<ChatMessage> history,
    required String message,
  }) => throw StateError('asked without lookups');

  @override
  Future<ChatTurn> chatWithLookups({
    required String brief,
    required List<ChatMessage> history,
    required String message,
    required DateTime askedAt,
    required LookupAnswerer answer,
    void Function(List<CoachLookup> round)? onLookUp,
  }) async {
    final round = <CoachLookup>[DayLookup(day), const RecordsLookup()];
    onLookUp?.call(round);
    for (final lookup in round) {
      answers.add((await answer(lookup, askedAt)).text);
    }
    return ChatTurn(reply: 'Noted.', lookedUp: round);
  }
}

/// The coach's function. It asks for one lookup on every call before [refusedAt],
/// and refuses that one.
class _Refuses implements FunctionsClient {
  _Refuses(this.status, this.code, {required this.refusedAt});

  final int status;
  final String code;
  final int refusedAt;
  int calls = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName != #invoke) {
      return super.noSuchMethod(invocation);
    }
    calls++;
    if (calls == refusedAt) {
      return Future<FunctionResponse>.error(
        FunctionException(
          status: status,
          details: <String, dynamic>{'error': code},
        ),
      );
    }
    return Future<FunctionResponse>.value(
      FunctionResponse(
        status: 200,
        data: <String, dynamic>{
          'reply': null,
          'intent': null,
          'look_up': <Object?>[
            <String, dynamic>{
              'name': 'get_records',
              'arguments': <String, dynamic>{},
            },
          ],
        },
      ),
    );
  }
}

class _Auth implements GoTrueClient {
  @override
  User? get currentUser => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A phone that goes on saying yes after the server has said no, which is what
/// an account that still reads as agreed leaves behind.
class _StillAgreed extends InMemoryAiConsentStore {
  @override
  Future<void> refusedByAccount() async {}
}

class _Client implements SupabaseClient {
  _Client(this.functions);

  @override
  final FunctionsClient functions;

  @override
  final GoTrueClient auth = _Auth();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Entitlements implements EntitlementRepository {
  CoachAccess answer = CoachAccess.subscribed;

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

/// The shell hands the conversation the phone's own database to look in.
void main() {
  testWidgets('a lookup is answered from the runs on the phone', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final real = DateTime.now();
    final day = DateTime(real.year, real.month, real.day - 40);
    final editor = RunEditor(db: db);
    await editor.add(
      RunDraft(
        startedAt: day.add(const Duration(hours: 8)),
        duration: const Duration(minutes: 30),
        distanceMeters: 5000,
        rpe: 7,
        avgHr: 151,
      ),
    );
    final chat = _Asks(day);

    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: HomeShell(
          aiConsent: InMemoryAiConsentStore.granted(),
          disclaimer: InMemoryDisclaimerStore(acknowledged: true),
          access: CoachAccess.subscribed,
          auth: FakeAuthRepository(signedIn: true, email: 'sam@example.com'),
          historySource: DriftRunRepository(db).fetchRuns,
          chatClient: chat,
          planStore: DriftPlanStore(db),
          runEditor: editor,
          initialTab: HomeTabs.coach,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'How did that one go?');
    await tester.tap(find.byIcon(Icons.arrow_upward).last);
    await tester.pumpAndSettle();

    expect(find.text('Noted.'), findsOneWidget);
    expect(find.textContaining('Looked at: your running on '), findsOneWidget);
    expect(chat.answers.first, contains('5 km in 30:00 at 6:00 /km'));
    expect(chat.answers.first, contains('7 out of 10'));
    expect(chat.answers.last, contains('Their longest run is 5 km.'));
    expect(chat.answers.join(), isNot(contains('151')));
  });

  group('a turn refused', () {
    const question = 'What is my best 5K?';

    Future<(_Refuses, _Entitlements, InMemoryAiConsentStore)> refused(
      WidgetTester tester,
      int status,
      String code, {
      required int onCall,
      bool phoneAgrees = true,
    }) async {
      final server = _Refuses(status, code, refusedAt: onCall);
      final entitlements = _Entitlements();
      final consent = phoneAgrees
          ? InMemoryAiConsentStore.granted()
          : _StillAgreed();
      if (!phoneAgrees) await consent.grant();
      await tester.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: HomeShell(
            aiConsent: consent,
            disclaimer: InMemoryDisclaimerStore(acknowledged: true),
            entitlements: entitlements,
            purchases: FakePurchases(),
            auth: FakeAuthRepository(signedIn: true, email: 'sam@example.com'),
            chatClient: CoachService(client: _Client(server), consent: consent),
            initialTab: HomeTabs.coach,
          ),
        ),
      );
      await tester.pumpAndSettle();
      // It lapsed after the shell last looked.
      if (status == 402 && phoneAgrees) entitlements.answer = CoachAccess.free;
      await tester.enterText(find.byType(TextField), question);
      await tester.tap(find.byIcon(Icons.arrow_upward).last);
      await tester.pumpAndSettle();
      expect(server.calls, onCall);
      return (server, entitlements, consent);
    }

    void theQuestionIsKept(WidgetTester tester) {
      expect(find.byType(CoachConversation), findsOneWidget);
      expect(find.widgetWithText(QuestionBubble, question), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        question,
      );
      expect(find.textContaining('permission'), findsNothing);
      expect(find.textContaining('part of the subscription'), findsNothing);
    }

    for (final (String moment, int onCall) in <(String, int)>[
      ('at the start', 1),
      ('part way', 2),
    ]) {
      testWidgets('$moment, with no subscription, is the door', (tester) async {
        final (_, entitlements, _) = await refused(
          tester,
          402,
          'not_entitled',
          onCall: onCall,
        );
        expect(find.byType(CoachConversation), findsNothing);
        expect(find.text(CoachGateSheet.title), findsOneWidget);
        expect(find.text(CoachGateSheet.seePlansLabel), findsOneWidget);

        entitlements.answer = CoachAccess.subscribed;
        await tester.tap(find.text(CoachGateSheet.seePlansLabel));
        await tester.pumpAndSettle();
        theQuestionIsKept(tester);
      });

      testWidgets('$moment, with no permission, is the step that asks for it', (
        tester,
      ) async {
        await refused(tester, 403, 'consent_required', onCall: onCall);
        expect(find.byType(CoachConversation), findsNothing);
        expect(find.text(CoachOff.title), findsOneWidget);

        await tester.tap(find.text(CoachOff.action));
        await tester.pumpAndSettle();
        await tester.tap(find.text(AiConsentSheet.agreeLabel));
        await tester.pumpAndSettle();
        theQuestionIsKept(tester);
      });
    }

    testWidgets('while the phone still reads subscribed offers the paywall, '
        'and then says why', (tester) async {
      final (server, _, _) = await refused(
        tester,
        402,
        'not_entitled',
        onCall: 1,
        phoneAgrees: false,
      );
      expect(find.text(CoachGateSheet.title), findsOneWidget);

      await tester.tap(find.text(CoachGateSheet.seePlansLabel));
      await tester.pumpAndSettle();
      expect(find.byType(PurchaseScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Our server does not find a subscription'),
        findsOneWidget,
      );
      expect(find.textContaining('Restore'), findsOneWidget);
      expect(find.widgetWithText(QuestionBubble, question), findsOneWidget);

      // Asked again and answered, the line has gone and it was asked once.
      await tester.tap(find.byIcon(Icons.arrow_upward).last);
      await tester.pumpAndSettle();
      expect(server.calls, greaterThan(1));
      expect(find.widgetWithText(QuestionBubble, question), findsOneWidget);
      expect(find.textContaining('Our server does not find'), findsNothing);
    });

    testWidgets('while the phone still reads agreed says why', (tester) async {
      await refused(
        tester,
        403,
        'consent_required',
        onCall: 1,
        phoneAgrees: false,
      );
      expect(find.text(CoachOff.title), findsOneWidget);

      await tester.tap(find.text(CoachOff.action));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Our server does not have your permission'),
        findsOneWidget,
      );
      expect(find.widgetWithText(QuestionBubble, question), findsOneWidget);
    });
  });
}
