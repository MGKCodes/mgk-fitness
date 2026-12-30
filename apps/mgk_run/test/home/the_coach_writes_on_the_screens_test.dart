import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/preview/fake_coach_service.dart';
import 'package:mgk_run/preview/fake_plan_client.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/auth/data/auth_repository.dart'
    show AuthChange;
import 'package:mgk_run/src/features/coaching/data/drift_screen_words_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/data/plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/screen_words_client.dart';
import 'package:mgk_run/src/features/coaching/data/screen_words_store.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_off.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/screen_words.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_check_in.dart';
import 'package:mgk_run/src/features/coaching/presentation/week_adjust_sheet.dart';
import 'package:mgk_run/src/features/history/data/drift_run_repository.dart';
import 'package:mgk_run/src/features/history/data/run_editor.dart';
import 'package:mgk_run/src/features/history/domain/run_draft.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/home/presentation/plan_tab.dart';
import 'package:mgk_run/src/features/home/presentation/today_coach_line.dart';
import 'package:mgk_run/src/features/legal/domain/disclaimer_store.dart';
import 'package:mgk_run/src/features/recording/data/location_source.dart';
import 'package:mgk_run/src/features/recording/data/recording_run_recorder.dart';
import 'package:mgk_run/src/features/recording/domain/run_point.dart';
import 'package:mgk_run/src/features/recording/presentation/run_summary_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

const String _todays = 'Let the first few minutes be slow.';
const String _plans = 'This week is steady, and it is meant to be.';
const String _weeks = 'You kept the week going, and that is the hard part.';
const String _headline = 'A calm one, start to finish.';
const String _detail = 'You did not chase it. That is how easy should feel.';

class _Coach implements ScreenWordsClient {
  final List<ScreenRequest> asked = <ScreenRequest>[];
  Completer<void>? hold;
  bool offersChange = true;

  /// In place of everything it would say.
  ScreenReply? instead;

  int of(ScreenSurface surface) =>
      asked.where((r) => r.surface == surface).length;

  @override
  Future<ScreenReply> ask(ScreenRequest request) async {
    asked.add(request);
    final instead = this.instead;
    await hold?.future;
    return instead ??
        ScreenAnswered(switch (request.surface) {
          ScreenSurface.runReview => const <String, Object?>{
            'headline': _headline,
            'detail': _detail,
          },
          ScreenSurface.todayLine => const <String, Object?>{'line': _todays},
          ScreenSurface.planLine => const <String, Object?>{'line': _plans},
          ScreenSurface.checkIn => <String, Object?>{
            'text': _weeks,
            'offer_change': offersChange,
          },
        });
  }
}

/// A phone whose storage never answers.
class _Hangs extends InMemoryScreenWordsStore {
  @override
  Future<KeptWords?> read(String account, String surface, String subject) =>
      Completer<KeptWords?>().future;
}

/// And one whose storage is broken in every way it can be.
class _Breaks implements ScreenWordsStore {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('broken');
}

class _Fixes implements LocationSource {
  final StreamController<RunPoint> _all =
      StreamController<RunPoint>.broadcast();

  @override
  Stream<RunPoint> get fixes => _all.stream;

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}
}

/// The real shell, with the coach's four answers faked and everything else as
/// it is in the app.
void main() {
  /// A Wednesday, four weeks into a plan.
  final now = DateTime(2026, 12, 23, 9);

  late _Coach coach;
  late InMemoryScreenWordsStore kept;
  late FakeAuthRepository auth;
  late InMemoryPlanStore plans;
  late AppDatabase db;
  late DateTime clock;
  late InMemoryAiConsentStore consent;

  setUp(() {
    coach = _Coach();
    kept = InMemoryScreenWordsStore();
    auth = FakeAuthRepository(signedIn: true, email: 'sam@example.com');
    plans = InMemoryPlanStore();
    db = AppDatabase(NativeDatabase.memory());
    clock = now;
  });
  tearDown(() => db.close());

  InMemoryAiConsentStore yes(int version) => InMemoryAiConsentStore.granted()
    ..seed(
      'someone',
      AiConsent(version: version, at: DateTime.utc(2026, 12, 1)),
    );

  /// Runs on Wednesday, Friday, Saturday and Sunday, so that nothing has been
  /// missed by a Wednesday morning.
  Future<void> aPlan() async {
    final repository = PlanRepository(
      store: plans,
      now: () => DateTime(2026, 11, 30),
    );
    final plan = await repository.create(
      RunnerProfile(
        goalDistanceMeters: 21097.5,
        eventDate: DateTime(2027, 2, 21),
        currentWeeklyMeters: 34000,
        longestRecentMeters: 14000,
        daysPerWeek: 4,
        availableWeekdays: const <int>{3, 5, 6, 7},
        timeTrialDistanceMeters: 5000,
        timeTrialDuration: const Duration(minutes: 22),
      ),
    );
    await repository.weekFor(plan, plan.weekOn(DateTime(2026, 12, 14)));
    await repository.weekFor(plan, plan.weekOn(now));
  }

  /// The coach could already write here, three weeks ago.
  Future<void> openForWeeks() => kept.write(
    KeptWords(
      account: auth.currentUserId!,
      surface: KeptWords.opened,
      subject: '',
      about: '',
      tries: 0,
      at: DateTime(2026, 12, 1),
    ),
  );

  Future<void> settle(WidgetTester tester, [int frames = 8]) async {
    for (var i = 0; i < frames; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> open(
    WidgetTester tester, {
    int tab = HomeTabs.today,
    int agreedTo = kScreenWordsConsentVersion,
    CoachAccess access = CoachAccess.subscribed,
    bool withCoach = true,
    bool withClient = true,
    ScreenWordsStore? store,
    LocationSource? source,
    Duration Function()? ahead,
    bool isOpen = true,
  }) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: HomeShell(
          key: UniqueKey(),
          now: () => clock,
          aiConsent: consent = yes(agreedTo),
          disclaimer: InMemoryDisclaimerStore(acknowledged: true),
          access: access,
          auth: auth,
          historySource: DriftRunRepository(db).fetchRuns,
          runEditor: RunEditor(db: db),
          planStore: plans,
          planClient: FakePlanClient(),
          coach: withCoach ? FakeCoachService() : null,
          screenWords: withClient ? coach : null,
          screenWordsStore: store ?? kept,
          screenWordsOpen: isOpen,
          recorderFactory: source == null
              ? null
              : () => RecordingRunRecorder(
                  source: source,
                  db: db,
                  now: () => DateTime.now().add(ahead!()),
                ),
          initialTab: tab,
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> press(WidgetTester tester, String tab) async {
    await tester.tap(find.text(tab).last);
    await settle(tester);
  }

  group('nothing is asked and nothing is different', () {
    Future<void> everyTab(WidgetTester tester) async {
      for (final tab in <String>['Plan', 'Coach', 'Today']) {
        await press(tester, tab);
        expect(find.textContaining(_todays), findsNothing);
        expect(find.textContaining(_plans), findsNothing);
        expect(find.text(CoachCheckIn.title), findsNothing);
      }
      expect(coach.asked, isEmpty);
      expect(tester.takeException(), isNull);
    }

    testWidgets('with a yes to version 1', (tester) async {
      await aPlan();
      await openForWeeks();
      await open(tester, agreedTo: 1);
      await everyTab(tester);
    });

    testWidgets('with the switch as it ships, and a yes that covers them', (
      tester,
    ) async {
      await aPlan();
      await openForWeeks();
      await open(tester, isOpen: kScreenWordsOpen);
      await everyTab(tester);
      // The app's own line, and not that the coach is off: it is on.
      expect(find.byType(TodayCoachLine), findsOneWidget);
      expect(find.text(CoachOff.line), findsNothing);
    });

    testWidgets('with no subscription', (tester) async {
      await aPlan();
      await openForWeeks();
      await open(tester, access: CoachAccess.free);
      await everyTab(tester);
    });

    testWidgets('signed out', (tester) async {
      await aPlan();
      auth = FakeAuthRepository();
      await open(tester);
      await everyTab(tester);
    });

    testWidgets('in a build that cannot ask', (tester) async {
      await aPlan();
      await open(tester, withClient: false);
      await everyTab(tester);
    });

    testWidgets('with no coach in the build', (tester) async {
      await aPlan();
      await openForWeeks();
      await open(tester, withCoach: false);
      expect(coach.asked, isEmpty);
    });
  });

  group('Today and Plan', () {
    testWidgets('each asks once, with its own tab open, and keeps it', (
      tester,
    ) async {
      await aPlan();
      await open(tester);
      expect(find.textContaining(_todays), findsOneWidget);
      expect(coach.asked.map((r) => r.surface), <ScreenSurface>[
        ScreenSurface.todayLine,
      ]);

      await press(tester, 'Plan');
      expect(find.textContaining(_plans), findsOneWidget);
      await press(tester, 'Today');
      await press(tester, 'Plan');
      expect(coach.of(ScreenSurface.todayLine), 1);
      expect(coach.of(ScreenSurface.planLine), 1);

      // The app closed and opened again on the same day.
      await open(tester);
      expect(find.textContaining(_todays), findsOneWidget);
      expect(coach.asked, hasLength(2));
    });

    testWidgets('yesterday’s line is not shown today', (tester) async {
      await aPlan();
      await open(tester);
      // Wednesday's session is run that evening. Left unrun, Friday would open
      // on the question about a missed session, which has no line of its own.
      await tester.runAsync(
        () => RunEditor(db: db).add(
          RunDraft(
            startedAt: DateTime(2026, 12, 23, 18),
            duration: const Duration(minutes: 44),
            distanceMeters: 8000,
          ),
        ),
      );
      coach.instead = const ScreenNoAnswer();
      clock = DateTime(2026, 12, 25, 9);
      await open(tester);
      expect(find.textContaining(_todays), findsNothing);
      expect(coach.of(ScreenSurface.todayLine), 2);
    });

    testWidgets('while it is awaited the app’s own words are there, and a '
        'wrong figure leaves them there', (tester) async {
      await aPlan();
      coach
        ..hold = Completer<void>()
        ..instead = const ScreenAnswered(<String, Object?>{
          'line': 'Keep to 99 km today.',
        });
      await open(tester);
      final own = find.byType(TodayCoachLine);
      expect(own, findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      coach.hold!.complete();
      await settle(tester);
      expect(own, findsOneWidget);
      expect(tester.widget<TodayCoachLine>(own).written, isNull);
      expect(find.textContaining('99'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a day already run has no line about running it', (
      tester,
    ) async {
      await aPlan();
      await tester.runAsync(
        () => RunEditor(db: db).add(
          RunDraft(
            startedAt: DateTime(2026, 12, 23, 7),
            duration: const Duration(minutes: 44),
            distanceMeters: 8000,
          ),
        ),
      );
      await open(tester);
      expect(coach.of(ScreenSurface.todayLine), 0);
    });

    testWidgets('a plan line about the week before a run was added goes', (
      tester,
    ) async {
      await aPlan();
      await open(tester);
      final hold = coach.hold = Completer<void>();
      await press(tester, 'Plan');
      expect(coach.of(ScreenSurface.planLine), 1);

      // A run is added while the coach is writing, and Home reads again.
      await tester.runAsync(
        () => RunEditor(db: db).add(
          RunDraft(
            startedAt: DateTime(2026, 12, 22, 7),
            duration: const Duration(minutes: 44),
            distanceMeters: 8000,
          ),
        ),
      );
      unawaited(tester.widget<PlanTab>(find.byType(PlanTab)).onPlanChanged());
      await settle(tester);
      // The first answer is about the old week, and the second is none.
      coach
        ..hold = null
        ..instead = const ScreenNoAnswer();
      hold.complete();
      await settle(tester);
      expect(coach.of(ScreenSurface.planLine), 2);
      expect(find.textContaining(_plans), findsNothing);
    });

    testWidgets('taking the yes back takes everything off, and deletes it', (
      tester,
    ) async {
      await aPlan();
      await openForWeeks();
      await open(tester);
      await press(tester, 'Plan');
      await press(tester, 'Coach');
      expect(find.text(CoachCheckIn.title), findsOneWidget);
      expect(kept.rows, isNotEmpty);

      await consent.withdraw();
      for (final tab in <String>['Plan', 'Today', 'Plan']) {
        await press(tester, tab);
        expect(find.textContaining(_todays), findsNothing);
        expect(find.textContaining(_plans), findsNothing);
        expect(find.text(CoachCheckIn.title), findsNothing);
      }
      expect(kept.rows, isEmpty);
      expect(coach.asked, hasLength(3));
    });

    testWidgets('a store that fails at everything breaks nothing', (
      tester,
    ) async {
      await aPlan();
      await open(tester, store: _Breaks());
      for (final tab in <String>['Plan', 'Coach', 'Today']) {
        await press(tester, tab);
        expect(tester.takeException(), isNull);
      }
      expect(coach.asked, isEmpty);
    });

    testWidgets('signing out takes them away and deletes them', (tester) async {
      await aPlan();
      await open(tester);
      expect(kept.rows, isNotEmpty);
      await auth.signOut();
      await settle(tester);
      expect(find.textContaining(_todays), findsNothing);
      expect(kept.rows, isEmpty);
    });
  });

  group('the check-in', () {
    testWidgets('is asked for with the Coach tab open, and is one a week', (
      tester,
    ) async {
      await aPlan();
      await openForWeeks();
      await open(tester);
      expect(coach.of(ScreenSurface.checkIn), 0);

      await press(tester, 'Coach');
      expect(find.text(CoachCheckIn.title), findsOneWidget);
      expect(find.textContaining(_weeks), findsOneWidget);
      await open(tester, tab: HomeTabs.coach);
      expect(find.textContaining(_weeks), findsOneWidget);
      expect(coach.of(ScreenSurface.checkIn), 1);
    });

    testWidgets('its button opens the sheet for this week with nothing in it', (
      tester,
    ) async {
      await aPlan();
      await openForWeeks();
      await open(tester, tab: HomeTabs.coach);
      await tester.tap(find.text('Adjust this week'));
      await settle(tester);
      final box = find.descendant(
        of: find.byType(WeekAdjustSheet),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(box).controller!.text, isEmpty);
    });

    testWidgets('and is not there when no change is offered', (tester) async {
      await aPlan();
      await openForWeeks();
      coach.offersChange = false;
      await open(tester, tab: HomeTabs.coach);
      expect(find.textContaining(_weeks), findsOneWidget);
      expect(find.text('Adjust this week'), findsNothing);
    });

    testWidgets(
      'a week that was over before the coach could write is let lie',
      (tester) async {
        await aPlan();
        await open(tester, tab: HomeTabs.coach);
        expect(coach.of(ScreenSurface.checkIn), 0);
        expect(find.text(CoachCheckIn.title), findsNothing);
      },
    );
  });

  group('a finished run', () {
    // Recorded, so on the phone's own clock.
    setUp(() => clock = DateTime.now());

    Future<void> record(WidgetTester tester, {ScreenWordsStore? store}) async {
      final source = _Fixes();
      var ahead = Duration.zero;
      await open(tester, source: source, ahead: () => ahead, store: store);
      await tester.tap(find.text('Record a run'));
      await settle(tester);
      await tester.tap(find.text('Start'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await settle(tester);
      final start = DateTime.now();
      for (var i = 0; i <= 12; i++) {
        source._all.add(
          RunPoint(
            latitude: 0,
            longitude: i * 0.001,
            accuracyMeters: 5,
            timestamp: start.add(Duration(seconds: i * 5)),
          ),
        );
      }
      await settle(tester);
      ahead = const Duration(minutes: 7);
      await tester.tap(find.widgetWithText(PillButton, 'Pause'));
      await settle(tester, 3);
      await tester.tap(find.widgetWithText(PillButton, 'Finish'));
      await settle(tester, 10);
      expect(find.byType(RunSummaryScreen), findsOneWidget);
    }

    testWidgets('is shown at once, and the review settles in when it comes', (
      tester,
    ) async {
      coach.hold = Completer<void>();
      await record(tester);
      expect(find.text('Run complete'), findsOneWidget);
      expect(find.text(_headline), findsNothing);
      expect(coach.of(ScreenSurface.runReview), 1);

      coach.hold!.complete();
      await settle(tester);
      expect(find.text(_headline), findsOneWidget);
      expect(find.text(_detail), findsOneWidget);
    });

    testWidgets('waits for nothing here before it opens', (tester) async {
      // [record] looks for the page.
      await record(tester, store: _Hangs());
      expect(find.text('Run complete'), findsOneWidget);
    });

    testWidgets('loses its review when the yes is taken back', (tester) async {
      await record(tester);
      expect(find.text(_headline), findsOneWidget);
      await consent.withdraw();
      auth.emit(AuthChange.userUpdated);
      await settle(tester);
      expect(find.text(_headline), findsNothing);
      expect(kept.rows, isEmpty);
    });

    testWidgets('is on the run when it is opened again, and goes with it when '
        'it is deleted', (tester) async {
      final store = DriftScreenWordsStore(db);
      await record(tester, store: store);
      await settle(tester);
      expect(find.text(_headline), findsOneWidget);
      Future<int> reviews() async => (await tester.runAsync(
        () => db.select(db.coachScreenWords).get(),
      ))!.where((r) => r.surface == ScreenSurface.runReview.wire).length;
      expect(await reviews(), 1);

      final id = (await tester.runAsync(
        () => DriftRunRepository(db).fetchRuns(),
      ))!.single.id!;
      await tester.runAsync(() => db.deleteRun(id));
      expect(await reviews(), 0);
    });

    testWidgets('an older one opened from the log is never asked about', (
      tester,
    ) async {
      await tester.runAsync(
        () => RunEditor(db: db).add(
          RunDraft(
            startedAt: clock.subtract(const Duration(days: 3)),
            duration: const Duration(minutes: 28),
            distanceMeters: 5230,
          ),
        ),
      );
      await open(tester);
      await press(tester, 'You');
      await tester.tap(find.text('5.23 km').last);
      await settle(tester);
      expect(find.byType(RunSummaryScreen), findsOneWidget);
      expect(coach.of(ScreenSurface.runReview), 0);
    });
  });
}
