import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/preview/fakes.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/auth/data/fake_auth.dart';
import 'package:mgk_lift/src/features/auth/domain/account.dart';
import 'package:mgk_lift/src/features/coaching/data/supabase_coach.dart';
import 'package:mgk_lift/src/features/coaching/domain/coach_note.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_note_block.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_screen.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_sheet.dart';
import 'package:mgk_lift/src/features/home/presentation/lift_shell.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan_store.dart';
import 'package:mgk_lift/src/features/planning/domain/week_of_workouts.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';
import 'package:mgk_lift/src/features/tracking/presentation/feel_choice.dart';
import 'package:mgk_lift/src/features/tracking/presentation/session_summary_screen.dart';

/// The coach speaks first: a note on Today before a planned session and on
/// the summary after one, for a subscriber, leading to a question.

const bench = 'Barbell Bench Press';
const row = 'Barbell Bent Over Row';

// A Monday.
final DateTime monday = DateTime(2026, 12, 21, 18);

final SavedWorkout push = SavedWorkout(
  id: 'w-push',
  name: 'Push',
  movements: const <TemplateMovement>[
    TemplateMovement(bench, sets: 3, repTarget: 8),
  ],
  savedAt: DateTime(2026, 11),
);
final SavedWorkout pull = SavedWorkout(
  id: 'w-pull',
  name: 'Pull',
  movements: const <TemplateMovement>[
    TemplateMovement(row, sets: 3, repTarget: 8),
  ],
  savedAt: DateTime(2026, 11),
);

Session did(int daysAgo, String movement, double kg, List<int> reps) {
  final on = monday.subtract(Duration(days: daysAgo));
  return Session(
    id: 'd$daysAgo',
    name: 'Push',
    startedAt: on,
    endedAt: on.add(const Duration(hours: 1)),
    exercises: <SessionExercise>[
      SessionExercise(
        id: 'e$daysAgo',
        name: movement,
        orderIndex: 0,
        sets: <SessionSet>[
          for (final (i, r) in reps.indexed)
            SessionSet(
              id: 's$daysAgo-$i',
              setNumber: i + 1,
              reps: r,
              weightKg: kg,
              isCompleted: true,
            ),
        ],
      ),
    ],
  );
}

/// Four Mondays at 60 kg, none past 8, 7, 6.
List<Session> stuck() => <Session>[
  did(28, bench, 60, <int>[8, 7, 6]),
  did(21, bench, 60, <int>[8, 7, 6]),
  did(14, bench, 60, <int>[8, 6, 6]),
  did(7, bench, 60, <int>[8, 7, 6]),
];

void main() {
  Future<FakeCoach> pumpShell(
    WidgetTester tester, {
    required List<Session> log,
    bool entitled = true,
    bool signedIn = true,
    DateTime? today,
  }) async {
    tester.view.physicalSize = const Size(430 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final coach = FakeCoach(reply: 'Hold the weight and look at your rest.');
    await tester.pumpWidget(
      MaterialApp(
        home: LiftShell(
          recorder: FakeSessionRecorder(),
          history: FakeHistory(log),
          library: InMemoryWorkoutLibrary(<SavedWorkout>[push, pull]),
          plans: InMemoryStandingPlanStore(
            weekOfWorkouts(
              id: 'plan-w',
              byWeekday: <int, SavedWorkout>{
                DateTime.monday: push,
                DateTime.wednesday: pull,
              },
            ),
          ),
          coach: coach,
          auth: signedIn
              ? FakeAuth(
                  account: const Account(id: 'u', email: 'u@example.com'),
                )
              : null,
          isEntitled: entitled,
          today: today ?? monday,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return coach;
  }

  group('on Today, before a planned session', () {
    testWidgets('a subscriber is told what the app has worked out', (
      tester,
    ) async {
      await pumpShell(
        tester,
        log: <Session>[
          did(14, bench, 57.5, <int>[8, 8, 8]),
          did(7, bench, 60, <int>[8, 8, 8]),
        ],
      );

      expect(find.text('PUSH'), findsOneWidget);
      final said = tester.widget<CoachFrame>(find.byType(CoachFrame));
      expect(
        said.line,
        '$bench goes up today. '
        '62.5 kg, from 60 kg. You got all 3 sets of 8 last time.',
      );
      // And the sheet above it says the same weight.
      final line = tester.widget<SetSheet>(find.byType(SetSheet)).lines.single;
      expect(line.end, '62.5');
      expect(line.mark, '+2.5');
      // Good news is a statement. Nothing to send.
      expect(said.onTap, isNull);
    });

    testWidgets('nobody who has not bought the coach is', (tester) async {
      await pumpShell(
        tester,
        entitled: false,
        log: <Session>[
          did(14, bench, 57.5, <int>[8, 8, 8]),
          did(7, bench, 60, <int>[8, 8, 8]),
        ],
      );
      expect(find.byType(CoachFrame), findsNothing);
    });

    testWidgets('nor anybody signed out', (tester) async {
      await pumpShell(
        tester,
        signedIn: false,
        log: <Session>[
          did(14, bench, 57.5, <int>[8, 8, 8]),
          did(7, bench, 60, <int>[8, 8, 8]),
        ],
      );
      expect(find.byType(CoachFrame), findsNothing);
    });

    testWidgets('an ordinary session is not remarked on', (tester) async {
      await pumpShell(
        tester,
        log: <Session>[
          did(7, bench, 60, <int>[8, 6, 5]),
        ],
      );
      expect(find.byType(CoachFrame), findsNothing);
    });

    testWidgets('a rest day has no note', (tester) async {
      await pumpShell(
        tester,
        today: monday.add(const Duration(days: 1)),
        log: <Session>[
          did(14, bench, 57.5, <int>[8, 8, 8]),
          did(7, bench, 60, <int>[8, 8, 8]),
        ],
      );
      expect(find.byType(CoachFrame), findsNothing);
    });

    testWidgets('the question under a note is sent as the lifter asked it, '
        'in a conversation of its own', (tester) async {
      final coach = await pumpShell(tester, log: stuck());

      expect(
        find.textContaining('$bench has not moved in 3 sessions.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('The set to beat is still 60 kg × 8.'),
        findsOneWidget,
      );
      const question =
          'My barbell bench press has not moved in 3 sessions. '
          'What should I change?';
      // In full, because it is exactly what is sent.
      expect(find.textContaining(question), findsOneWidget);
      // Nothing is asked of the coach until it is tapped.
      expect(coach.asked, isEmpty);

      await tester.tap(find.byType(CoachFrame));
      await tester.pumpAndSettle();

      // On the Coach tab, not on a sheet over Today.
      expect(find.byType(CoachScreen), findsOneWidget);
      expect(find.byType(CoachSheet), findsNothing);
      expect(coach.asked, <String>[question]);
      expect(coach.askedIn.single, isNotEmpty);
      expect(
        find.text('Hold the weight and look at your rest.'),
        findsOneWidget,
      );
    });
  });

  group('on the summary, after a session', () {
    const note = CoachNote(
      kind: CoachNoteKind.stalled,
      headline: '$bench has not moved in 3 sessions',
      detail: 'The set to beat is still 60 kg × 8.',
      ask:
          'My barbell bench press has not moved in 3 sessions. '
          'What should I change?',
    );
    final finished = did(0, bench, 60, <int>[8, 7, 6]);

    Widget pushed(SessionSummaryScreen screen) => MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => screen)),
              child: const Text('Track'),
            ),
          ),
        ),
      ),
    );

    testWidgets('the note is under what was done, over the question', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SessionSummaryScreen(
            session: finished,
            coachNote: note,
            onAskCoach: (_) {},
            onFeel: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final said = tester.getTopLeft(find.text(note.headline)).dy;
      final did = tester.getBottomLeft(find.byType(SetSheet)).dy;
      final asked = tester.getTopLeft(find.byType(FeelChoice)).dy;
      expect(said, greaterThan(did));
      expect(said, lessThan(asked));
    });

    testWidgets('asking leaves the summary first, then asks', (tester) async {
      final asked = <String>[];
      await tester.pumpWidget(
        pushed(
          SessionSummaryScreen(
            session: finished,
            coachNote: note,
            onAskCoach: asked.add,
          ),
        ),
      );
      await tester.tap(find.text('Track'));
      await tester.pumpAndSettle();

      await tester.tap(find.text(note.ask!));
      await tester.pumpAndSettle();

      expect(asked, <String>[note.ask!]);
      expect(find.byType(SessionSummaryScreen), findsNothing);
    });

    testWidgets('a session looked up from the log has no note', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SessionSummaryScreen(
            session: finished,
            coachNote: note,
            onAskCoach: (_) {},
            onEdit: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CoachNoteBlock), findsNothing);
    });

    testWidgets('with nobody to ask, the note is a statement', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SessionSummaryScreen(session: finished, coachNote: note),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(note.headline), findsOneWidget);
      expect(find.text('Ask your coach'), findsNothing);
    });
  });
}
