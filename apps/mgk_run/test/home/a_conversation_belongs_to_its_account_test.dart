import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_auth/mgk_auth.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_drift_store.dart';
import 'package:mgk_run/src/features/coaching/data/coach_mappers.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_client.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_memory.dart';
import 'package:mgk_run/src/features/coaching/domain/intake_conversation.dart';
import 'package:mgk_run/src/features/coaching/domain/intake_slots.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/history/data/drift_run_repository.dart';
import 'package:mgk_run/src/features/history/data/run_editor.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/legal/domain/disclaimer_store.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// Keeps what it was sent, and answers when it is told to.
class _Coach implements CoachChatClient, CoachSummariseClient {
  final List<({String brief, List<String> history, String message})> sent =
      <({String brief, List<String> history, String message})>[];
  final List<List<String>> summarised = <List<String>>[];

  /// Set to hold the next reply, or the next summary, back.
  Completer<ChatTurn>? reply;
  Completer<String?>? summary;

  @override
  Future<ChatTurn> chat({
    required String brief,
    required List<ChatMessage> history,
    required String message,
  }) async {
    sent.add((
      brief: brief,
      history: <String>[for (final m in history) m.text],
      message: message,
    ));
    return await (reply?.future ??
        Future<ChatTurn>.value(ChatTurn(reply: 'Reply ${sent.length}.')));
  }

  @override
  Future<String?> summarise({
    String? previous,
    required List<ChatMessage> transcript,
  }) async {
    summarised.add(<String>[for (final m in transcript) m.text]);
    return await (summary?.future ?? Future<String?>.value());
  }
}

/// Writes plans when it is told to, and keeps who was signed in as each was
/// asked for.
class _Planner implements PlanClient {
  _Planner(this._who);

  final String? Function() _who;
  final List<String> asked = <String>[];

  /// The questions still being thought about, while [slow].
  final List<Completer<void>> _held = <Completer<void>>[];
  bool slow = false;

  void answer() {
    slow = false;
    for (final question in _held) {
      question.complete();
    }
    _held.clear();
  }

  Future<void> _think(String what) async {
    asked.add('$what as ${_who()}');
    if (!slow) return;
    final question = Completer<void>();
    _held.add(question);
    await question.future;
  }

  @override
  Future<PlanSkeleton?> proposeSkeleton({
    required RunnerProfile profile,
    List<String> violations = const <String>[],
  }) async {
    await _think('plan');
    return null;
  }

  @override
  Future<TrainingWeek?> proposeWeek({
    required SkeletonWeek slot,
    required RunnerProfile profile,
    List<String> violations = const <String>[],
    int? raceWeekday,
  }) async {
    await _think('week');
    return null;
  }

  @override
  Future<TrainingWeek?> proposeAdaptation({
    required TrainingWeek week,
    required SkeletonWeek slot,
    required RunnerProfile profile,
    required String request,
  }) async {
    await _think('change');
    return null;
  }
}

/// Reads every goal as a half marathon three months off.
class _Goals implements CoachClient, CoachSetGoalClient {
  @override
  Future<IntakeTurn> intake({
    required IntakeSlots slots,
    required List<IntakeMessage> history,
  }) => throw UnimplementedError();

  @override
  Future<GoalChange?> setGoal(String request) async => GoalChange(
    goalDistanceMeters: 21097.5,
    eventDate: DateTime.now().add(const Duration(days: 90)),
  );
}

/// Every table, as `PhoneRunnerData` has it.
class _Phone implements LocalTrainingData {
  _Phone(this._db);

  final AppDatabase _db;

  @override
  Future<bool> isEmpty() async {
    for (final table in _db.allTables) {
      if ((await (_db.select(table)..limit(1)).get()).isNotEmpty) return false;
    }
    return true;
  }

  @override
  Future<void> eraseAll() => _db.transaction(() async {
    for (final table in _db.allTables.toList().reversed) {
      await _db.delete(table).go();
    }
  });
}

/// **One runner's words must not reach the next** (ADR-0035).
///
/// The real shell and the real database. The shell is built again when the
/// phone is erased, which is what `AuthGate` does.
void main() {
  const String secret = 'My left knee has hurt since August.';

  late AppDatabase db;
  late DriftCoachMemoryStore memory;
  late InMemoryLocalDataOwner owner;
  late LocalDataGuard guard;
  late FakeAuthRepository auth;
  late _Coach coach;
  late _Planner planner;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    memory = DriftCoachMemoryStore(db);
    owner = InMemoryLocalDataOwner();
    guard = LocalDataGuard(owner: owner, data: _Phone(db));
    auth = FakeAuthRepository(signedIn: true, email: 'sam@example.com')
      ..userId = 'sam';
    coach = _Coach();
    planner = _Planner(() => auth.currentUserId);
  });
  tearDown(() => db.close());

  Future<void> pump(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    expect(await guard.mayUse('sam'), isTrue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: ValueListenableBuilder<int>(
          valueListenable: guard.erasures,
          builder: (_, generation, _) => HomeShell(
            key: ValueKey<int>(generation),
            localData: guard,
            aiConsent: InMemoryAiConsentStore.granted(),
            disclaimer: InMemoryDisclaimerStore(acknowledged: true),
            access: CoachAccess.subscribed,
            auth: auth,
            historySource: DriftRunRepository(db).fetchRuns,
            runEditor: RunEditor(db: db),
            planStore: DriftPlanStore(db),
            memoryStore: memory,
            chatClient: coach,
            coach: _Goals(),
            planClient: planner,
            initialTab: HomeTabs.coach,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> goTo(WidgetTester tester, String tab) async {
    await tester.tap(
      find.descendant(of: find.byType(IconTabBar), matching: find.text(tab)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> say(WidgetTester tester, String message) async {
    await tester.enterText(find.byType(TextField), message);
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> signIn(WidgetTester tester, String id) async {
    auth.userId = id;
    await auth.signIn(email: '$id@example.com', password: 'password');
    await tester.pumpAndSettle();
  }

  Future<void> signOut(WidgetTester tester, {bool erase = false}) async {
    await auth.signOut();
    if (erase) await guard.erase();
    await tester.pumpAndSettle();
  }

  /// The phone as the next runner opens it: their first question, and all that
  /// went with it.
  Future<void> nothingOfSams(WidgetTester tester) async {
    expect(find.textContaining('knee'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    coach
      ..reply = null
      ..summary = null;
    final before = coach.sent.length;
    await say(tester, 'Is my knee plan right?');
    await tester.pumpAndSettle();
    final asked = coach.sent.skip(before).single;
    expect(asked.history, isEmpty);
    expect(asked.brief, isNot(contains('August')));
  }

  testWidgets('another account signing in is shown none of it', (tester) async {
    await pump(tester);
    await say(tester, secret);
    await tester.pumpAndSettle();
    expect(find.text(secret), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'And the knee on hills?');

    await signOut(tester);
    expect(find.textContaining('knee'), findsNothing);
    await signIn(tester, 'alex');

    // `AuthGate` is about to ask Alex about the training here. Until it has,
    // the page behind the question has none of Sam's words on it.
    expect(await guard.mayUse('alex'), isFalse);
    expect(find.textContaining('knee'), findsNothing);
    await goTo(tester, 'Today');
    await goTo(tester, 'Coach');
    expect(find.textContaining('knee'), findsNothing);

    // Theirs to do: erase it and carry on.
    await guard.eraseFor('alex');
    await tester.pumpAndSettle();
    await nothingOfSams(tester);
    expect(await memory.recentTurns(), hasLength(2));
  });

  testWidgets('the same account coming back finds its conversation', (
    tester,
  ) async {
    await pump(tester);
    await say(tester, secret);
    await tester.pumpAndSettle();
    await signOut(tester);
    await signIn(tester, 'sam');

    expect(find.text(secret), findsOneWidget);
    expect(find.text('Reply 1.'), findsOneWidget);
    await say(tester, 'And on hills?');
    await tester.pumpAndSettle();
    expect(coach.sent.last.history, <String>[secret, 'Reply 1.']);
  });

  for (final bool reading in <bool>[false, true]) {
    testWidgets('${reading ? 'one read back' : 'the list of them'} closes when '
        'the account goes', (tester) async {
      // One that ended last week.
      await memory.appendTurn(
        conversationId: 'last week',
        role: CoachRole.user,
        text: secret,
        at: DateTime.now().subtract(const Duration(days: 7)),
      );
      await pump(tester);
      await tester.tap(find.byTooltip('Previous conversations'));
      await tester.pumpAndSettle();
      if (reading) {
        await tester.tap(find.text(secret));
        await tester.pumpAndSettle();
        expect(find.textContaining('This conversation has ended'), findsOne);
      }
      expect(find.textContaining('knee'), findsWidgets);

      // A session that expires, with nobody pressing anything.
      await signOut(tester);
      expect(find.text('Previous conversations'), findsNothing);
      expect(find.textContaining('This conversation has ended'), findsNothing);
      expect(find.textContaining('knee'), findsNothing);
      await signIn(tester, 'alex');
      expect(find.textContaining('knee'), findsNothing);
    });
  }

  testWidgets('a reply that lands after the phone is erased goes nowhere', (
    tester,
  ) async {
    await pump(tester);
    final late = coach.reply = Completer<ChatTurn>();
    await say(tester, secret);
    expect(coach.sent, hasLength(1));

    // Signed out with "Also remove my data from this phone", or the account
    // deleted: both sign out and then erase.
    await signOut(tester, erase: true);
    late.complete(const ChatTurn(reply: 'Rest the knee you hurt in August.'));
    await tester.pumpAndSettle();
    expect(await memory.recentTurns(), isEmpty);

    await signIn(tester, 'alex');
    await nothingOfSams(tester);
  });

  testWidgets('nor does what the coach was still remembering', (tester) async {
    await pump(tester);
    await say(tester, secret);
    await tester.pumpAndSettle();
    final late = coach.summary = Completer<String?>();
    await goTo(tester, 'You');
    expect(coach.summarised, hasLength(1));

    await signOut(tester, erase: true);
    late.complete('Their left knee has hurt since August.');
    await tester.pumpAndSettle();
    expect(await memory.loadSummary(), isNull);

    await signIn(tester, 'alex');
    await goTo(tester, 'Coach');
    await nothingOfSams(tester);
  });

  testWidgets('a question still being asked is not sent as somebody else', (
    tester,
  ) async {
    await pump(tester);
    final held = Completer<void>();
    // The brief reads the database, and the account changes meanwhile.
    unawaited(db.transaction(() => held.future));
    await say(tester, secret);
    expect(coach.sent, isEmpty);
    unawaited(auth.signOut());
    auth.userId = 'alex';
    await auth.signIn(email: 'alex@example.com', password: 'password');
    held.complete();
    await tester.pumpAndSettle();
    expect(coach.sent, isEmpty);
  });

  Future<void> samHasAPlan() =>
      PlanRepository(store: DriftPlanStore(db)).create(
        RunnerProfile(
          goalDistanceMeters: 10000,
          eventDate: DateTime.now().add(const Duration(days: 100)),
          currentWeeklyMeters: 30000,
          longestRecentMeters: 12000,
          daysPerWeek: 4,
          availableWeekdays: const <int>{2, 4, 6, 7},
          injuryNotes: 'left knee',
        ),
      );

  Future<List<String>> onThePhone() async => <String>[
    for (final table in db.allTables)
      if ((await db.select(table).get()).isNotEmpty) table.actualTableName,
  ];

  testWidgets(
    'a plan still being written when the phone is erased is not kept',
    (tester) async {
      await samHasAPlan();
      await pump(tester);
      coach.reply = Completer<ChatTurn>()
        ..complete(
          const ChatTurn(
            reply: 'Good.',
            intent: CoachIntent(kind: 'set_goal', request: 'a half'),
          ),
        );
      await say(tester, 'I entered a half');
      await tester.pumpAndSettle();
      planner
        ..slow = true
        ..asked.clear();
      await tester.tap(find.text('Change it'));
      await tester.pump(const Duration(seconds: 1));
      expect(planner.asked, <String>['plan as sam']);

      await signOut(tester, erase: true);
      planner.answer();
      await tester.pumpAndSettle();
      expect(await onThePhone(), isEmpty);
      expect(planner.asked, <String>['plan as sam']);

      await signIn(tester, 'alex');
      expect(await DriftPlanStore(db).loadActivePlan(), isNull);
    },
  );

  testWidgets('a change to a week is not asked for again as somebody else', (
    tester,
  ) async {
    await samHasAPlan();
    await pump(tester);
    coach.reply = Completer<ChatTurn>()
      ..complete(
        const ChatTurn(
          reply: 'All right.',
          intent: CoachIntent(kind: 'adapt_week', request: 'my knee is sore'),
        ),
      );
    planner
      ..slow = true
      ..asked.clear();
    await say(tester, 'my knee is sore');
    expect(planner.asked, <String>['change as sam']);

    await signOut(tester, erase: true);
    await signIn(tester, 'alex');
    planner.answer();
    await tester.pumpAndSettle();
    expect(planner.asked, <String>['change as sam']);
  });
}
