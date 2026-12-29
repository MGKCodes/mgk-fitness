import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/preview/fakes.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/auth/data/fake_auth.dart';
import 'package:mgk_lift/src/features/auth/domain/account.dart';
import 'package:mgk_lift/src/features/coaching/data/supabase_coach.dart';
import 'package:mgk_lift/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_lift/src/features/coaching/domain/coach.dart';
import 'package:mgk_lift/src/features/coaching/presentation/ai_consent_sheet.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_conversation.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_door.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_screen.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_sheet.dart';
import 'package:mgk_lift/src/features/coaching/presentation/plan_surface.dart';
import 'package:mgk_lift/src/features/entitlement/domain/entitlement.dart';
import 'package:mgk_lift/src/features/home/domain/lift_tab.dart';
import 'package:mgk_lift/src/features/home/presentation/lift_shell.dart';
import 'package:mgk_lift/src/features/legal/domain/disclaimer_store.dart';
import 'package:mgk_lift/src/features/legal/presentation/medical_disclaimer_screen.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan_store.dart';
import 'package:mgk_lift/src/features/planning/domain/week_of_workouts.dart';
import 'package:mgk_lift/src/features/purchases/domain/purchases.dart';
import 'package:mgk_lift/src/features/purchases/presentation/sales_screen.dart';
import 'package:mgk_lift/src/features/settings/domain/coach_preference.dart';
import 'package:mgk_lift/src/features/tracking/data/in_memory_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';
import 'package:mgk_lift/src/features/tracking/presentation/active_session_screen.dart';
import 'package:mgk_lift/src/features/tracking/presentation/session_summary_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../support/shell_tabs.dart';

/// Four tabs, the coach one of them (decision 0013).

const Account _lifter = Account(id: 'u', email: 'u@example.com');
const String _bench = 'Barbell Bench Press';
const String _question =
    'My barbell bench press has not moved in 3 sessions. '
    'What should I change?';

// A Monday.
final DateTime _monday = DateTime(2026, 12, 21, 18);

/// Four Mondays at 60 kg, none past 8, 7, 6: what Today's note asks about.
List<Session> _stuck() => <Session>[
  for (final (int ago, List<int> reps) in const <(int, List<int>)>[
    (28, <int>[8, 7, 6]),
    (21, <int>[8, 7, 6]),
    (14, <int>[8, 6, 6]),
    (7, <int>[8, 7, 6]),
  ])
    Session(
      id: 'd$ago',
      name: 'Push',
      startedAt: _monday.subtract(Duration(days: ago)),
      endedAt: _monday.subtract(Duration(days: ago, hours: -1)),
      exercises: <SessionExercise>[
        SessionExercise(
          id: 'e$ago',
          name: _bench,
          orderIndex: 0,
          sets: <SessionSet>[
            for (final (int i, int r) in reps.indexed)
              SessionSet(
                id: 's$ago-$i',
                setNumber: i + 1,
                reps: r,
                weightKg: 60,
                isCompleted: true,
              ),
          ],
        ),
      ],
    ),
];

/// A session with a set done, so it can be finished.
Session _open() => Session(
  id: 'open',
  name: 'Push',
  startedAt: DateTime.now().subtract(const Duration(minutes: 20)),
  exercises: <SessionExercise>[
    SessionExercise(
      id: 'e',
      name: _bench,
      orderIndex: 0,
      sets: <SessionSet>[
        SessionSet(
          id: 's1',
          setNumber: 1,
          reps: 8,
          weightKg: 60,
          isCompleted: true,
        ),
      ],
    ),
  ],
);

/// Answers when told to.
class _SlowCoach implements CoachService {
  final List<String> asked = <String>[];
  final List<Completer<String>> _answers = <Completer<String>>[];

  @override
  Future<String> ask(String message, {required String conversationId}) {
    asked.add(message);
    final answer = Completer<String>();
    _answers.add(answer);
    return answer.future;
  }

  void answer(String reply) => _answers.last.complete(reply);
}

/// Counts what is read of the stored conversation.
class _CountedTranscript extends FakeCoachTranscript {
  _CountedTranscript() : super(empty: true);

  int opens = 0;

  @override
  Future<String?> openConversationId({Duration window = coachSessionWindow}) {
    opens++;
    return super.openConversationId(window: window);
  }
}

/// The switch, read late: off, once [answer] is called.
class _LatePreference implements CoachPreferenceStore {
  final Completer<bool> _loaded = Completer<bool>();

  void answer({required bool enabled}) => _loaded.complete(enabled);

  @override
  Future<bool> load() => _loaded.future;

  @override
  Future<void> save({required bool enabled}) async {}
}

void main() {
  Future<void> pump(
    WidgetTester tester,
    LiftShell shell, {
    Size size = const Size(430, 1800),
  }) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: shell));
    await tester.pumpAndSettle();
  }

  /// A subscriber's shell, every gate behind them, with a note on Today.
  LiftShell subscribed({
    CoachService? coach,
    CoachTranscript? transcript,
    FakeAuth? auth,
    Session? open,
    LiftTab tab = LiftTab.today,
    bool hasCoachNote = false,
    DateTime Function() clock = DateTime.now,
    int benchSets = 3,
  }) => LiftShell(
    recorder: InMemorySessionRecorder(open),
    history: FakeHistory(_stuck()),
    plans: InMemoryStandingPlanStore(
      weekOfWorkouts(
        id: 'plan-w',
        byWeekday: <int, SavedWorkout>{
          DateTime.monday: SavedWorkout(
            id: 'w-push',
            name: 'Push',
            movements: <TemplateMovement>[
              TemplateMovement(_bench, sets: benchSets, repTarget: 8),
            ],
            savedAt: DateTime(2026, 11),
          ),
        },
      ),
    ),
    coach: coach ?? FakeCoach(),
    transcript: transcript,
    auth: auth ?? FakeAuth(account: _lifter),
    isEntitled: true,
    aiConsent: InMemoryAiConsentStore.granted(),
    disclaimers: InMemoryDisclaimerStore(acknowledged: true),
    today: _monday,
    initialTab: tab,
    hasCoachNote: hasCoachNote,
    clock: clock,
  );

  List<String> names(WidgetTester tester) => <String>[
    for (final d
        in tester.widget<IconTabBar>(find.byType(IconTabBar)).destinations)
      d.label,
  ];

  String selected(WidgetTester tester) {
    final bar = tester.widget<IconTabBar>(find.byType(IconTabBar));
    return bar.destinations[bar.selectedIndex].label;
  }

  group('the bar', () {
    testWidgets('four tabs with the coach on', (tester) async {
      await pump(tester, LiftShell(coach: FakeCoach()));
      expect(names(tester), <String>['Today', 'Plan', 'Coach', 'You']);
      expect(selected(tester), 'Today');
    });

    testWidgets('three with it off, or with no coach', (tester) async {
      await pump(
        tester,
        LiftShell(
          coach: FakeCoach(),
          coachPreference: InMemoryCoachPreference(enabled: false),
        ),
      );
      expect(names(tester), <String>['Today', 'Plan', 'You']);

      // You is You wherever it sits.
      await openTab(tester, 'You');
      expect(selected(tester), 'You');
      expect(find.byTooltip('Settings'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await pump(tester, const LiftShell());
      expect(names(tester), <String>['Today', 'Plan', 'You']);
    });

    testWidgets('a note not yet seen is a dot on Coach, and is said', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, subscribed(hasCoachNote: true));
      expect(tester.widget<IconTabBar>(find.byType(IconTabBar)).unread, <int>{
        2,
      });
      expect(tester.getSemantics(find.bySemanticsLabel('Coach')).value, 'New');
      semantics.dispose();
    });

    testWidgets('gives its place to the keyboard', (tester) async {
      await pump(
        tester,
        subscribed(tab: LiftTab.coach),
        size: const Size(390, 844),
      );
      expect(find.byType(IconTabBar), findsOneWidget);
      // The field ends above the tabs, not under them.
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThan(tester.getRect(find.byType(IconTabBar)).top),
      );

      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
      await tester.pumpAndSettle();
      expect(find.byType(IconTabBar), findsNothing);
      expect(tester.takeException(), isNull);
      final field = tester.getRect(find.byType(TextField));
      expect(field.bottom, lessThanOrEqualTo(844 - 300));
      expect(field.bottom, greaterThan(844 - 300 - 40));
    });
  });

  testWidgets('the last reply comes up with the keyboard, on the tab and in '
      'the sheet', (tester) async {
    const last = 'The last thing the coach said.';
    final transcript = FakeCoachTranscript(
      openId: 'lift:open',
      turns: <CoachTurn>[
        for (var i = 0; i < 12; i++)
          CoachTurn(
            id: 't$i',
            body: i == 11 ? last : 'Turn $i. ${'More of it. ' * 8}',
            fromCoach: i.isOdd,
            at: DateTime.now(),
          ),
      ],
    );
    addTearDown(tester.view.reset);

    Future<void> check(String where) async {
      final field = find.byType(ConversationField);
      final reply = find.text(last);
      await tester.tap(
        find.descendant(of: field, matching: find.byType(TextField)),
      );
      // The keyboard arrives in steps, as a phone sends it.
      for (final height in <double>[80, 200, 300]) {
        tester.view.viewInsets = FakeViewPadding(bottom: height * 3);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();
      expect(tester.getRect(field).bottom, lessThanOrEqualTo(844 - 300));
      expect(
        tester.getRect(reply).bottom,
        lessThanOrEqualTo(tester.getRect(field).top),
        reason: where,
      );

      // And stays clear of the field as the question runs to more lines.
      final oneLine = tester.getSize(field).height;
      await tester.enterText(
        find.descendant(of: field, matching: find.byType(TextField)),
        'Long enough to wrap. ' * 6,
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(field).height, greaterThan(oneLine));
      expect(
        tester.getRect(reply).bottom,
        lessThanOrEqualTo(tester.getRect(field).top),
        reason: '$where, a long question',
      );

      // Scrolled back up to read, and left there while the keyboard goes.
      await tester.drag(
        find.ancestor(of: reply, matching: find.byType(ConversationView)),
        const Offset(0, 300),
      );
      await tester.pumpAndSettle();
      final read = tester.getRect(reply).top;
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(tester.getRect(reply).top, greaterThanOrEqualTo(read - 1));
    }

    await pump(
      tester,
      subscribed(transcript: transcript, open: _open()),
      size: const Size(390, 844),
    );
    await openTab(tester, 'Coach');
    await check('the tab');

    await tester.pumpWidget(const SizedBox.shrink());
    await pump(
      tester,
      subscribed(transcript: transcript, open: _open()),
      size: const Size(390, 844),
    );
    await tester.tap(find.text('RESUME SESSION'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ask the coach'));
    await tester.pumpAndSettle();
    await check('the sheet');
  });

  group('switched off', () {
    testWidgets('from Settings, You stays You', (tester) async {
      await pump(
        tester,
        LiftShell(
          coach: FakeCoach(),
          coachPreference: InMemoryCoachPreference(),
        ),
        size: const Size(411, 1600),
      );
      await openTab(tester, 'You');
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(names(tester), <String>['Today', 'Plan', 'You']);
      expect(selected(tester), 'You');
      expect(find.byTooltip('Settings'), findsOneWidget);
    });

    testWidgets('while on the Coach tab, Today is shown', (tester) async {
      final preference = _LatePreference();
      await pump(
        tester,
        LiftShell(coach: FakeCoach(), coachPreference: preference),
      );
      await openTab(tester, 'Coach');
      expect(find.byType(CoachDoor), findsOneWidget);

      preference.answer(enabled: false);
      await tester.pumpAndSettle();
      expect(names(tester), <String>['Today', 'Plan', 'You']);
      expect(selected(tester), 'Today');
      expect(find.byType(CoachDoor), findsNothing);
      expect(find.text('Ready when you are.'), findsOneWidget);
    });
  });

  group('the door', () {
    testWidgets('is what somebody without the coach sees, with the price said '
        'as a price', (tester) async {
      await pump(
        tester,
        LiftShell(
          coach: FakeCoach(),
          auth: FakeAuth(account: _lifter),
        ),
      );
      await openTab(tester, 'Coach');
      expect(find.byType(CoachDoor), findsOneWidget);
      expect(find.byType(CoachScreen), findsNothing);
      expect(find.text(CoachDoor.price), findsOneWidget);
      expect(find.text(CoachDoor.permission), findsNothing);
    });

    testWidgets('asks a subscriber only for what is left', (tester) async {
      await pump(
        tester,
        LiftShell(
          coach: FakeCoach(),
          auth: FakeAuth(account: _lifter),
          isEntitled: true,
          aiConsent: InMemoryAiConsentStore(),
        ),
      );
      await openTab(tester, 'Coach');
      expect(find.text(CoachDoor.permission), findsOneWidget);
      expect(find.text(CoachDoor.price), findsNothing);
    });

    testWidgets('leads through permission, the disclaimer and the price, in '
        'that order, to the conversation', (tester) async {
      final consent = InMemoryAiConsentStore();
      final disclaimer = InMemoryDisclaimerStore();
      final store = FakePurchases();
      await pump(
        tester,
        LiftShell(
          coach: FakeCoach(),
          auth: FakeAuth(account: _lifter),
          aiConsent: consent,
          disclaimers: disclaimer,
          purchases: store,
          entitlements: EntitlementGate(source: _EntitledOnce(store)),
        ),
        size: const Size(393, 852),
      );
      await openTab(tester, 'Coach');
      await tester.tap(coachDoorButton());
      await tester.pumpAndSettle();

      expect(find.byType(AiConsentSheet), findsOneWidget);
      expect(find.byType(MedicalDisclaimerScreen), findsNothing);
      expect(find.byType(SalesScreen), findsNothing);
      await tester.tap(find.text(AiConsentSheet.agreeLabel));
      await tester.pumpAndSettle();
      expect(consent.grants, 1);

      expect(find.byType(MedicalDisclaimerScreen), findsOneWidget);
      expect(find.byType(SalesScreen), findsNothing);
      await tester.tap(find.text('I understand'));
      await tester.pumpAndSettle();
      expect(disclaimer.acknowledgeCount, 1);

      expect(find.byType(SalesScreen), findsOneWidget);
      await tester.tap(find.textContaining('Subscribe'));
      await tester.pumpAndSettle();
      expect(store.bought, hasLength(1));

      // Nothing left in the way: the tab under it is the conversation.
      expect(find.byType(SalesScreen), findsNothing);
      expect(find.byType(CoachDoor), findsNothing);
      expect(find.byType(CoachScreen), findsOneWidget);
    });

    testWidgets('is back when the lifter signs out', (tester) async {
      final auth = FakeAuth(account: _lifter);
      await pump(tester, subscribed(auth: auth, tab: LiftTab.coach));
      expect(find.byType(CoachScreen), findsOneWidget);
      await auth.signOut();
      await tester.pumpAndSettle();
      expect(find.byType(CoachScreen), findsNothing);
      expect(find.byType(CoachDoor), findsOneWidget);
    });
  });

  group('the conversation', () {
    testWidgets('is the tab, with no sheet and nothing to close', (
      tester,
    ) async {
      final coach = FakeCoach();
      await pump(tester, subscribed(coach: coach));
      await openTab(tester, 'Coach');
      expect(find.byType(CoachScreen), findsOneWidget);
      expect(find.byType(CoachSheet), findsNothing);
      expect(find.byType(SheetHandle), findsNothing);
      expect(find.byTooltip('Close'), findsNothing);
      // What the sheet offered beside it is still offered.
      expect(find.byTooltip('How your coach uses AI'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Was this week enough?');
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      expect(coach.asked, <String>['Was this week enough?']);

      // And is still there after a look at another tab.
      await openTab(tester, 'Plan');
      await openTab(tester, 'Coach');
      expect(find.text(coach.reply), findsOneWidget);
    });

    testWidgets('is not read from the server until the tab is opened', (
      tester,
    ) async {
      final transcript = _CountedTranscript();
      await pump(tester, subscribed(transcript: transcript));
      expect(transcript.opens, 0);
      await openTab(tester, 'Coach');
      expect(transcript.opens, 1);
    });

    testWidgets("Today's question lands in it, once each time it is tapped", (
      tester,
    ) async {
      final coach = FakeCoach();
      await pump(
        tester,
        subscribed(coach: coach, transcript: _CountedTranscript()),
      );
      await tester.tap(find.textContaining(_question));
      await tester.pumpAndSettle();

      expect(selected(tester), 'Coach');
      expect(find.byType(CoachSheet), findsNothing);
      expect(coach.asked, <String>[_question]);
      expect(find.text(coach.reply), findsOneWidget);

      // The conversation is already open this time.
      await openTab(tester, 'Today');
      await tester.tap(find.textContaining(_question));
      await tester.pumpAndSettle();
      expect(selected(tester), 'Coach');
      expect(coach.asked, <String>[_question, _question]);
      expect(
        coach.askedIn.toSet(),
        hasLength(2),
        reason: 'each is a conversation of its own',
      );

      // Going back to it asks nothing again.
      await openTab(tester, 'Today');
      await openTab(tester, 'Coach');
      expect(coach.asked, hasLength(2));
    });

    testWidgets('left for half an hour, it is read again, and what was being '
        'written is kept', (tester) async {
      var now = DateTime(2026, 12, 21, 18);
      final transcript = _CountedTranscript();
      await pump(tester, subscribed(transcript: transcript, clock: () => now));
      await openTab(tester, 'Coach');
      await tester.enterText(find.byType(TextField), 'Half a question');
      expect(transcript.opens, 1);

      // Half an hour exactly is still the same conversation.
      await openTab(tester, 'Today');
      now = now.add(coachSessionWindow);
      await openTab(tester, 'Coach');
      expect(transcript.opens, 1);

      await openTab(tester, 'Today');
      now = now.add(coachSessionWindow + const Duration(seconds: 1));
      await openTab(tester, 'Coach');
      expect(transcript.opens, 2);
      expect(find.text('Half a question'), findsOneWidget);
    });

    testWidgets("a note on Plan opens it, with nothing asked", (tester) async {
      final coach = FakeCoach();
      // Twelve sets on one day is what a note is about.
      await pump(tester, subscribed(coach: coach, benchSets: 12));
      await openTab(tester, 'Plan');
      final note = find.descendant(
        of: find.byType(PlanSurface),
        matching: find.byType(CoachFrame),
      );
      await tester.ensureVisible(note.first);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: note.first,
          matching: find.byIcon(Icons.chevron_right),
        ),
        findsOneWidget,
      );
      await tester.tap(note.first);
      await tester.pumpAndSettle();
      expect(selected(tester), 'Coach');
      expect(find.byType(CoachScreen), findsOneWidget);
      expect(coach.asked, isEmpty);
    });

    testWidgets(
      'a question asked while the coach is answering waits its turn',
      (tester) async {
        final coach = _SlowCoach();
        await pump(tester, subscribed(coach: coach));
        await openTab(tester, 'Coach');
        await tester.enterText(find.byType(TextField), 'First');
        await tester.tap(find.byTooltip('Send'));
        await tester.pump(const Duration(seconds: 1));

        await tester.tap(shellTab('Today'));
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.textContaining(_question));
        await tester.pump(const Duration(seconds: 1));
        expect(coach.asked, <String>['First']);

        coach.answer('One.');
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(coach.asked, <String>['First', _question]);
        coach.answer('Two.');
        await tester.pumpAndSettle();
        expect(find.text('Two.'), findsOneWidget);
      },
    );
  });

  group('over a session', () {
    testWidgets('the coach is still a sheet, with the session under it', (
      tester,
    ) async {
      final coach = FakeCoach();
      await pump(
        tester,
        subscribed(coach: coach, open: _open()),
        size: const Size(393, 852),
      );
      await tester.tap(find.text('RESUME SESSION'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ask the coach'));
      await tester.pumpAndSettle();

      expect(find.byType(CoachSheet), findsOneWidget);
      expect(find.byType(ActiveSessionScreen), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(CoachSheet), findsNothing);
      expect(find.byType(ActiveSessionScreen), findsOneWidget);
    });

    testWidgets('what was being written on the tab is still there after the '
        'sheet, and gone with the account', (tester) async {
      final transcript = _CountedTranscript();
      final auth = FakeAuth(account: _lifter);
      await pump(
        tester,
        subscribed(transcript: transcript, open: _open(), auth: auth),
        size: const Size(393, 852),
      );
      await openTab(tester, 'Coach');
      await tester.enterText(find.byType(TextField), 'Half a question');
      final before = transcript.opens;

      await openTab(tester, 'Today');
      await tester.tap(find.text('RESUME SESSION'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ask the coach'));
      await tester.pumpAndSettle();
      // The sheet is another place to write.
      expect(
        find.descendant(
          of: find.byType(CoachSheet),
          matching: find.text('Half a question'),
        ),
        findsNothing,
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(ActiveSessionScreen))).pop();
      await tester.pumpAndSettle();
      await openTab(tester, 'Coach');
      expect(transcript.opens, greaterThan(before + 1), reason: 'read again');
      expect(find.text('Half a question'), findsOneWidget);

      await auth.signOut();
      await tester.pumpAndSettle();
      auth.arrive('other@example.com');
      await tester.pumpAndSettle();
      expect(find.text('Half a question'), findsNothing);
    });

    testWidgets('from the summary, which closes itself, it is the tab', (
      tester,
    ) async {
      await pump(tester, subscribed(open: _open()), size: const Size(393, 852));
      await tester.tap(find.text('RESUME SESSION'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      if (find.byType(SessionSummaryScreen).evaluate().isEmpty) {
        await tester.tap(find.widgetWithText(SlabButton, 'FINISH'));
        await tester.pumpAndSettle();
      }
      expect(find.byType(SessionSummaryScreen), findsOneWidget);

      await tester.tap(find.byTooltip('Ask the coach'));
      await tester.pumpAndSettle();
      expect(find.byType(SessionSummaryScreen), findsNothing);
      expect(find.byType(CoachSheet), findsNothing);
      expect(selected(tester), 'Coach');
      expect(find.byType(CoachScreen), findsOneWidget);
    });
  });

  group('fits', () {
    for (final (String what, Size size, double scale)
        in const <(String, Size, double)>[
          ('320 by 568', Size(320, 568), 1),
          ('twice the text size', Size(390, 844), 2),
          ('320 by 568 at twice the text size', Size(320, 568), 2),
        ]) {
      testWidgets('$what, with the door and the conversation', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final shell in <LiftShell>[
          LiftShell(coach: FakeCoach()),
          subscribed(transcript: FakeCoachTranscript()),
        ]) {
          await tester.pumpWidget(const SizedBox.shrink());
          await pump(tester, shell, size: size);
          for (final tab in <String>['Today', 'Plan', 'Coach', 'You']) {
            await openTab(tester, tab);
            expect(tester.takeException(), isNull, reason: '$tab, $what');
          }
        }

        // The conversation, on the tab and on the sheet, with the keyboard up.
        // An iPhone's is about 250 points on the small phone.
        void type({required bool up}) => tester.view.viewInsets = up
            ? const FakeViewPadding(bottom: 253 * 3)
            : FakeViewPadding.zero;
        void fieldFits() {
          expect(tester.takeException(), isNull, reason: what);
          final field = tester.getRect(
            find.descendant(
              of: find.byType(ConversationField),
              matching: find.byType(TextField),
            ),
          );
          expect(field.top, greaterThan(0), reason: what);
          expect(field.bottom, lessThanOrEqualTo(size.height - 253));
        }

        for (final transcript in <CoachTranscript>[
          FakeCoachTranscript(),
          FakeCoachTranscript(empty: true),
        ]) {
          await tester.pumpWidget(const SizedBox.shrink());
          await pump(
            tester,
            subscribed(transcript: transcript, open: _open()),
            size: size,
          );
          await openTab(tester, 'Coach');
          await tester.enterText(find.byType(TextField), 'Long enough. ' * 12);
          type(up: true);
          await tester.pumpAndSettle();
          fieldFits();
          type(up: false);
          await tester.pumpAndSettle();

          await openTab(tester, 'Today');
          await tester.ensureVisible(find.text('RESUME SESSION'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('RESUME SESSION'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Ask the coach'));
          await tester.pumpAndSettle();
          expect(find.byType(CoachSheet), findsOneWidget);
          expect(tester.takeException(), isNull, reason: 'the sheet, $what');
          type(up: true);
          await tester.pumpAndSettle();
          fieldFits();
          type(up: false);
          await tester.pumpAndSettle();
        }

        // The door's button can be reached.
        await tester.pumpWidget(const SizedBox.shrink());
        await pump(tester, LiftShell(coach: FakeCoach()), size: size);
        await openTab(tester, 'Coach');
        await tester.ensureVisible(coachDoorButton());
        await tester.pumpAndSettle();
        expect(
          tester.getRect(coachDoorButton()).bottom,
          lessThanOrEqualTo(tester.getRect(find.byType(IconTabBar)).top),
        );
      });
    }
  });
}

/// Free until something has been bought, as the server is.
class _EntitledOnce implements EntitlementSource {
  _EntitledOnce(this.store);

  final FakePurchases store;

  @override
  Future<Entitlement?> fetch() async => store.bought.isEmpty
      ? Entitlement.none
      : const Entitlement(tier: EntitlementTier.paid, status: 'active');
}
