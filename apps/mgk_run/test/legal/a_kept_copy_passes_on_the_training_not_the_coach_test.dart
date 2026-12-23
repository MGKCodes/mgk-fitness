import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_auth/mgk_auth.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/auth/presentation/form_pieces.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_drift_store.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_store.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/data/plan_store.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_memory.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/history/data/drift_run_repository.dart';
import 'package:mgk_run/src/features/history/data/run_editor.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/legal/domain/account_deleter.dart';
import 'package:mgk_run/src/features/legal/domain/disclaimer_store.dart';
import 'package:mgk_run/src/features/legal/presentation/delete_account_screen.dart';
import 'package:mgk_run/src/features/onboarding/domain/intro_store.dart';
import 'package:mgk_run/src/features/settings/data/phone_runner_data.dart';
import 'package:mgk_run/src/features/settings/domain/backup_consent.dart';
import 'package:mgk_run/src/features/settings/domain/backup_health.dart';
import 'package:mgk_run/src/features/settings/domain/profile_photo.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// **A copy kept after its account is deleted passes on the training, and not
/// what somebody told the coach** (ADR-0055).
///
/// The next account to sign in claims the phone, and was given the first
/// runner's conversations, summary and injury notes with the runs. The real
/// shell, screen and database.
void main() {
  late AppDatabase db;
  late DriftCoachMemoryStore memory;
  late InMemoryIntroStore intro;
  late InMemoryBackupConsent consent;
  late PhoneRunnerData phone;
  late _Photo photo;
  late LocalDataGuard guard;
  late FakeAuthRepository auth;
  late _Coach coach;
  late _Sent sent;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    memory = DriftCoachMemoryStore(db);
    intro = InMemoryIntroStore(done: true);
    consent = InMemoryBackupConsent(BackupConsent.granted);
    phone = PhoneRunnerData(
      db: db,
      photo: photo = _Photo(),
      intro: intro,
      consent: consent,
      backupHealth: InMemoryBackupHealth(),
    );
    guard = LocalDataGuard(owner: InMemoryLocalDataOwner('sam'), data: phone);
    auth = FakeAuthRepository(signedIn: true, email: 'sam@example.com')
      ..userId = 'sam';
    coach = _Coach();
    sent = _Sent();
  });
  tearDown(() => db.close());

  Future<void> samTrains() async {
    await db.upsertRun(
      RunsCompanion.insert(
        id: 'run-1',
        startedAt: DateTime.now().subtract(const Duration(days: 2)),
        endedAt: Value(DateTime.now().subtract(const Duration(days: 2))),
        durationS: 1800,
        distanceM: 5230,
        source: 'gps',
        type: 'outdoor',
      ),
    );
    await PlanRepository(store: DriftPlanStore(db)).create(
      RunnerProfile(
        goalDistanceMeters: 10000,
        eventDate: DateTime.now().add(const Duration(days: 100)),
        currentWeeklyMeters: 30000,
        longestRecentMeters: 12000,
        daysPerWeek: 4,
        availableWeekdays: const <int>{2, 4, 6, 7},
        injuryNotes: 'August knee',
      ),
    );
    await memory.appendTurn(
      conversationId: 'talk',
      role: CoachRole.user,
      text: 'My August knee is back.',
      at: DateTime.now().subtract(const Duration(minutes: 5)),
    );
    await memory.saveSummary(
      CoachSummary(
        text: 'Hurt their knee in August.',
        updatedAt: DateTime.now(),
      ),
    );
    await intro.writeName('Samantha');
  }

  Future<void> pump(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: ValueListenableBuilder<int>(
          // What `AuthGate` does.
          valueListenable: guard.erasures,
          builder: (_, generation, _) => HomeShell(
            key: ValueKey<int>(generation),
            localData: guard,
            aiConsent: InMemoryAiConsentStore.granted(),
            disclaimer: InMemoryDisclaimerStore(acknowledged: true),
            access: CoachAccess.subscribed,
            auth: auth,
            consentStore: consent,
            historySource: DriftRunRepository(db).fetchRuns,
            runEditor: RunEditor(db: db),
            planStore: DriftPlanStore(db),
            planBackup: sent,
            memoryStore: memory,
            memoryMirror: sent,
            chatClient: coach,
            initialTab: HomeTabs.coach,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> deleteKeepingTheCopy(WidgetTester tester) async {
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => DeleteAccountScreen(
              auth: auth,
              deleter: const _Deleter(),
              consentStore: consent,
              localData: guard,
              coachMemory: phone,
            ),
          ),
        )
        .ignore();
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'DELETE');
    await tester.pump();
    await tester.tap(find.widgetWithText(MarkPill, "Delete this app's data"));
    await tester.pumpAndSettle();
    expect(find.textContaining('have been removed from it'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
  }

  Future<void> alexSignsIn(WidgetTester tester) async {
    expect(await guard.mayUse('alex'), isTrue, reason: 'claimed, not asked');
    await consent.write(BackupConsent.granted);
    auth.userId = 'alex';
    await auth.signIn(email: 'alex@example.com', password: 'password');
    await tester.pumpAndSettle();
  }

  testWidgets('the next account gets the runs and the plan, and no more', (
    tester,
  ) async {
    await samTrains();
    await pump(tester);
    expect(find.text('My August knee is back.'), findsOneWidget);

    await deleteKeepingTheCopy(tester);
    sent.words.clear();
    await alexSignsIn(tester);

    // The runs and the plan.
    expect(await DriftRunRepository(db).fetchRuns(), hasLength(1));
    final plan = (await PlanRepository(store: DriftPlanStore(db)).load())!;
    expect(plan.skeleton.weeks, isNotEmpty);
    expect(plan.profile.injuryNotes, isNull);

    // An empty Coach tab, and no conversation before it.
    expect(find.textContaining('knee'), findsNothing);
    // Only the coach's own first line, about today.
    final turns = await memory.recentTurns();
    expect(
      <CoachRole>[for (final turn in turns) turn.role],
      <CoachRole>[CoachRole.assistant],
    );
    expect(await memory.loadSummary(), isNull);
    final history = find.byTooltip('Previous conversations');
    if (history.evaluate().isNotEmpty) {
      await tester.tap(history);
      await tester.pumpAndSettle();
      expect(find.textContaining('knee'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    // Nothing of it goes up as Alex's.
    expect(sent.words, isNotEmpty, reason: 'the plan does');
    expect('${sent.words}', isNot(contains('August')));

    // And nothing of it reaches the coach.
    await tester.enterText(find.byType(TextField), 'How far today?');
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pumpAndSettle();
    expect(
      '${<String>[for (final m in coach.history) m.text]}',
      isNot(contains('August')),
    );
    expect(coach.brief, isNot(contains('August')));
    expect(coach.brief, isNot(contains('Samantha')));
    expect(await intro.readName(), isNull);
    expect(photo.held, isFalse);
  });

  testWidgets('a plan nobody asked to forget still works', (tester) async {
    await samTrains();
    final before = (await PlanRepository(store: DriftPlanStore(db)).load())!;
    await pump(tester);
    await deleteKeepingTheCopy(tester);
    await alexSignsIn(tester);
    final plans = PlanRepository(store: DriftPlanStore(db));
    final after = (await plans.load())!;
    expect(
      <Object>[for (final w in after.skeleton.weeks) w.volumeMeters.round()],
      <Object>[for (final w in before.skeleton.weeks) w.volumeMeters.round()],
    );
    expect(await plans.today(after), isNotNull);
  });

  testWidgets('signing out without erasing keeps it for its owner', (
    tester,
  ) async {
    await samTrains();
    await pump(tester);
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(await guard.mayUse('alex'), isFalse);
    expect(await memory.loadSummary(), isNotNull);
    expect(await guard.mayUse('sam'), isTrue);
  });
}

class _Photo extends Fake implements ProfilePhotoStore {
  bool held = true;

  @override
  Future<File?> read() async => null;

  @override
  Future<void> forget() async => held = false;
}

class _Coach implements CoachChatClient {
  String brief = '';
  List<ChatMessage> history = const <ChatMessage>[];

  @override
  Future<ChatTurn> chat({
    required String brief,
    required List<ChatMessage> history,
    required String message,
  }) async {
    this.brief = brief;
    this.history = history;
    return const ChatTurn(reply: 'Easy.');
  }
}

/// Every word a catch-up found to send.
class _Sent extends Fake implements PlanBackup, CoachMemoryMirror {
  final List<String> words = <String>[];

  @override
  Future<void> catchUp(
    Future<Object?> Function() onPhone, {
    bool Function()? wanted,
    Future<void> Function(Unsent change)? sent,
    Future<void> Function(int change)? summarySent,
  }) async {
    switch (await onPhone()) {
      case final PlanOnPhone it:
        words.add('plan ${it.plan.id} ${it.plan.profile.injuryNotes}');
      case final MemoryOnPhone it:
        words.addAll(<String>[
          ?it.summary?.text,
          for (final turn in it.turns) turn.text,
        ]);
    }
  }
}

class _Deleter implements AccountDeleter {
  const _Deleter();

  @override
  Future<AccountDeletionResult> deleteAccount({
    required DeletionScope scope,
  }) async => const AccountDeletionResult(accountDeleted: true);
}
