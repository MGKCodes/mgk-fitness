import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/data/plan_client.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/adjust_reasons_sheet.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/legal/domain/disclaimer_store.dart';

/// Records every message put to the coach. The reasons are pre-written
/// sentences, so what matters is that they arrive in the *conversation* — the
/// same place a typed one lands, and the place the transcript keeps.
class _RecordingChat implements CoachChatClient {
  final List<String> asked = <String>[];

  @override
  Future<ChatTurn> chat({
    required String brief,
    required List<ChatMessage> history,
    required String message,
  }) async {
    asked.add(message);
    return const ChatTurn(reply: 'Noted.');
  }
}

/// Records what it was asked for and answers with [revision] — standing in for
/// the model, so these tests are about the road a request travels rather than
/// about what a model says.
class _AdaptRecorder implements PlanClient {
  _AdaptRecorder(this.revision);

  final TrainingWeek? Function(TrainingWeek week) revision;
  final List<String> requests = <String>[];

  @override
  Future<TrainingWeek?> proposeAdaptation({
    required TrainingWeek week,
    required SkeletonWeek slot,
    required RunnerProfile profile,
    required String request,
  }) async {
    requests.add(request);
    return revision(week);
  }

  @override
  Future<PlanSkeleton?> proposeSkeleton({
    required RunnerProfile profile,
    List<String> violations = const <String>[],
  }) async => null;

  @override
  Future<TrainingWeek?> proposeWeek({
    required SkeletonWeek slot,
    required RunnerProfile profile,
    List<String> violations = const <String>[],
    int? raceWeekday,
  }) async => null;
}

/// Moves a kilometre between two easy days: the week still adds up, so the
/// validator lets it through.
TrainingWeek? validRevision(TrainingWeek week) {
  final sessions = week.sessions.toList();
  final easy = <int>[
    for (var i = 0; i < sessions.length; i++)
      if (sessions[i].kind == SessionKind.easy) i,
  ];
  if (easy.length < 2) return null;
  sessions[easy[0]] = PlannedSession(
    weekday: sessions[easy[0]].weekday,
    kind: SessionKind.easy,
    distanceMeters: sessions[easy[0]].distanceMeters - 1000,
  );
  sessions[easy[1]] = PlannedSession(
    weekday: sessions[easy[1]].weekday,
    kind: SessionKind.easy,
    distanceMeters: sessions[easy[1]].distanceMeters + 1000,
  );
  return TrainingWeek(skeletonIndex: week.skeletonIndex, sessions: sessions);
}

/// Three weeks ago, so the plan is under way on whatever day the suite runs.
/// A plan starts on the coming Monday (ADR-0034) and asks nothing of the days
/// before it, so one built "today" is a runner with no session yet on six days
/// of the week out of seven.
DateTime _underWay() => DateTime.now().subtract(const Duration(days: 21));

/// The category's loudest complaint is a plan that will not bend. Runio could
/// always bend one — but only for a runner willing to type a paragraph at the
/// coach. These cover the door onto that engine: it is one tap, and it changes
/// nothing without the runner's word.
///
/// **It is on the Plan tab, under the week it changes.** It was on Home's
/// today card until build 28. Home shows one day and this adjusts seven, so
/// the button asked about a week that was on another tab.
void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  RunnerProfile aProfile() => RunnerProfile(
    goalDistanceMeters: 42195,
    eventDate: DateTime.now().add(const Duration(days: 112)),
    currentWeeklyMeters: 40000,
    longestRecentMeters: 18000,
    daysPerWeek: 5,
    availableWeekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
  );

  final adjust = find.text('Adjust this week');

  /// To the Plan tab, by the nav bar, as a runner gets there.
  Future<void> openPlan(WidgetTester tester) async {
    await tester.tap(find.text('Plan').last);
    await tester.pumpAndSettle();
  }

  Future<_RecordingChat> pumpHome(
    WidgetTester tester, {
    bool withPlan = true,
    TrainingWeek? Function(TrainingWeek)? revision,
    RunnerProfile? profile,
    DateTime Function()? builtAt,
  }) async {
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final store = DriftPlanStore(db);
    if (withPlan) {
      await PlanRepository(
        store: store,
        now: builtAt ?? _underWay,
      ).create(profile ?? aProfile());
    }
    final chat = _RecordingChat();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: HomeShell(
          // Already agreed, and the disclaimer already read: what the coach
          // asks before it sends anything is pinned in
          // the_coach_asks_before_anything_leaves_test.dart.
          aiConsent: InMemoryAiConsentStore.granted(),
          disclaimer: InMemoryDisclaimerStore(acknowledged: true),
          // Pinned, because this drives a coach hand-off and the coach is
          // the paid half (ADR-0030). It ran unpinned -- therefore `free` --
          // until 2026-09-04, when the gate moved into `_askCoach`: five
          // tests were exercising six ungated doors into the paid product,
          // which is how the hole survived review.
          access: CoachAccess.subscribed,
          auth: FakeAuthRepository(
            signedIn: true,
            email: 'dev@mgkfitness.mgkcodes.com',
          ),
          historySource: () async => const [],
          chatClient: chat,
          planClient: _AdaptRecorder(revision ?? validRevision),
          planStore: store,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return chat;
  }

  testWidgets('the Plan tab offers a way to bend the week, under the week', (
    tester,
  ) async {
    await pumpHome(tester);
    expect(adjust, findsNothing, reason: 'not on Home any more');

    await openPlan(tester);

    expect(adjust, findsOneWidget);
    expect(
      tester.getTopLeft(adjust).dy,
      greaterThan(
        tester.getBottomLeft(find.textContaining(RegExp(r'^Sun \d'))).dy,
      ),
      reason: 'below the last day of the week it adjusts',
    );
  });

  testWidgets('and offers nothing to bend when there is no plan', (
    tester,
  ) async {
    await pumpHome(tester, withPlan: false);
    await openPlan(tester);
    expect(
      adjust,
      findsNothing,
      reason: 'a runner with no plan has no week to adjust',
    );
  });

  testWidgets('nor before the plan has started', (tester) async {
    // Built tomorrow, so its first Monday (ADR-0034) is still ahead whichever
    // day the suite runs on. Built today, it starts today on a Monday.
    await pumpHome(
      tester,
      builtAt: () => DateTime.now().add(const Duration(days: 1)),
    );
    await openPlan(tester);
    expect(adjust, findsNothing);
  });

  testWidgets('nor on race day, when the week is already run', (tester) async {
    final today = DateTime.now();
    await pumpHome(
      tester,
      profile: RunnerProfile(
        goalDistanceMeters: 42195,
        eventDate: DateTime(today.year, today.month, today.day),
        currentWeeklyMeters: 40000,
        longestRecentMeters: 22000,
        daysPerWeek: 5,
        availableWeekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
      ),
      // Seventy calendar days, not 70 times 24 hours: across the October clock
      // change, the last hour of the evening lands a day later.
      builtAt: () => DateTime(today.year, today.month, today.day - 70),
    );
    await openPlan(tester);

    expect(find.text('Race day'), findsOneWidget, reason: 'the week is shown');
    expect(adjust, findsNothing);
  });

  testWidgets('the reasons are situations, not a text box', (tester) async {
    await pumpHome(tester);
    await openPlan(tester);

    await tester.tap(adjust);
    await tester.pumpAndSettle();

    for (final reason in AdjustReasonsSheet.reasons) {
      expect(find.text(reason.label), findsOneWidget);
    }
    // The promise that makes it safe to tap one.
    expect(find.textContaining('Nothing moves until you say yes'), findsOne);
  });

  // The load-bearing one. A tapped reason is a sentence the runner did not have
  // to type, so it belongs in the conversation — where the coach can ask a
  // follow-up, and where the transcript keeps a record of what was agreed. The
  // first version of this opened a modal instead, which is the arrangement the
  // codebase had already moved away from (ADR-0017).
  testWidgets('picking a reason puts it to the coach, in the conversation', (
    tester,
  ) async {
    final chat = await pumpHome(tester);
    await openPlan(tester);
    final pause = AdjustReasonsSheet.reasons.firstWhere(
      (r) => r.label == 'Pause the rest of this week',
    );

    await tester.tap(adjust);
    await tester.pumpAndSettle();
    await tester.tap(find.text(pause.label));
    await tester.pumpAndSettle();

    expect(chat.asked, <String>[
      pause.request,
    ], reason: 'the pre-written sentence reached the coach as a message');
    // In the conversation, not a sheet over the top of it.
    expect(find.text(pause.request), findsWidgets);
  });

  testWidgets('"Never mind" says nothing to the coach at all', (tester) async {
    final chat = await pumpHome(tester);
    await openPlan(tester);

    await tester.tap(adjust);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Never mind'));
    await tester.pumpAndSettle();

    expect(chat.asked, isEmpty);
  });
}
