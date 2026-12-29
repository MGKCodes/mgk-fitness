import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/core/database/app_database.dart';
import 'package:mgk_lift/src/core/database/health_figure.dart';
import 'package:mgk_lift/src/features/coaching/data/supabase_coach.dart';
import 'package:mgk_lift/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_lift/src/features/coaching/domain/coach_note.dart';
import 'package:mgk_lift/src/features/health/domain/session_figures.dart';
import 'package:mgk_lift/src/features/planning/data/supabase_coach_planner.dart';
import 'package:mgk_lift/src/features/stats/data/drift_session_history.dart';
import 'package:mgk_lift/src/features/sync/data/workout_backup.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;

import '../support/fake_health.dart';
import '../sync/workout_backup_test.dart' show FakeRemote;

/// The `coach` function, as far as the clients can see it: every body it was
/// sent.
class _Functions implements FunctionsClient {
  final List<Map<String, dynamic>> bodies = <Map<String, dynamic>>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName != #invoke) {
      return super.noSuchMethod(invocation);
    }
    bodies.add(invocation.namedArguments[#body] as Map<String, dynamic>);
    return Future<FunctionResponse>.value(
      FunctionResponse(
        status: 200,
        data: <String, dynamic>{'reply': 'Noted.', 'options': <Object?>[]},
      ),
    );
  }
}

class _Auth implements GoTrueClient {
  @override
  User? get currentUser => User(
    id: 'lifter',
    appMetadata: const <String, dynamic>{},
    userMetadata: const <String, dynamic>{},
    aud: 'authenticated',
    createdAt: '2026-10-29T08:00:00Z',
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

/// Words a field for one of these would have in its name.
final RegExp _healthWord = RegExp(
  'heart|bpm|calor|kcal|energy|pulse|health|figure',
  caseSensitive: false,
);

/// Every key in [json], however deep.
Iterable<String> _keys(Object? json) sync* {
  if (json is Map) {
    for (final MapEntry(:key, :value) in json.entries) {
      yield '$key';
      yield* _keys(value);
    }
  } else if (json is Iterable) {
    for (final value in json) {
      yield* _keys(value);
    }
  }
}

/// Neither a field for it nor the figure itself, which no training has.
void _expectNone(Object? sent) {
  expect(_keys(sent).where(_healthWord.hasMatch), isEmpty);
  expect(jsonEncode(sent), isNot(contains('9876')));
}

const SessionFigures _figures = SessionFigures(
  averageBpm: 98765,
  maximumBpm: 98766,
  activeKilocalories: 98767,
);

/// Four weeks at one weight and never past the same reps, which is what gets
/// the coach a question to be asked.
List<Session> _stuck({required bool measured}) => <Session>[
  for (final (n, ago) in <int>[28, 21, 14, 7, 0].indexed)
    withFigures(
      Session(
        id: 'd$n',
        name: 'Push',
        startedAt: DateTime(2027, 1, 14, 18).subtract(Duration(days: ago)),
        endedAt: DateTime(2027, 1, 14, 19).subtract(Duration(days: ago)),
        exercises: <SessionExercise>[
          SessionExercise(
            id: 'e$n',
            name: 'Barbell Bench Press',
            orderIndex: 0,
            sets: <SessionSet>[
              for (final (i, reps) in <int>[8, ago == 14 ? 6 : 7, 6].indexed)
                SessionSet(
                  id: 's$n-$i',
                  setNumber: i + 1,
                  reps: reps,
                  weightKg: 60,
                  isCompleted: true,
                ),
            ],
          ),
        ],
      ),
      measured ? _figures : SessionFigures.none,
    ),
];

/// **What Health measured goes nowhere** (decision 0015): not into the backup,
/// not to the coach, and not into anything printed. Each of these fails if a
/// heart or calorie field turns up where it may not be.
void main() {
  group('the backup', () {
    late AppDatabase db;
    late FakeRemote remote;

    setUp(() {
      db = AppDatabase.memory();
      remote = FakeRemote();
    });
    tearDown(() => db.close());

    Future<void> aMeasuredSession() async {
      await db
          .into(db.workouts)
          .insert(
            WorkoutsCompanion.insert(
              id: 'w1',
              name: 'Push',
              startedAt: DateTime(2027, 1, 14, 18),
              endedAt: Value(DateTime(2027, 1, 14, 19)),
              durationS: const Value(3600),
              heartAverageBpm: const Value(HealthFigure(98765)),
              heartMaximumBpm: const Value(HealthFigure(98766)),
              activeKilocalories: const Value(HealthFigure(98767)),
            ),
          );
      await db
          .into(db.exercises)
          .insert(
            ExercisesCompanion.insert(
              id: 'e1',
              workoutId: 'w1',
              name: 'Barbell Bench Press',
            ),
          );
      await db
          .into(db.exerciseSets)
          .insert(
            ExerciseSetsCompanion.insert(
              id: 's1',
              exerciseId: 'e1',
              reps: const Value(8),
              weightKg: const Value(60),
              isCompleted: const Value(true),
            ),
          );
    }

    test('sends the session and none of the figures', () async {
      await aMeasuredSession();
      await WorkoutBackup(db, remote).run();
      expect(remote.saved, hasLength(1));
      expect(remote.saved.single['id'], 'w1');
      expect(jsonEncode(remote.saved), contains('Barbell Bench Press'));
      remote.saved.forEach(_expectNone);
    });

    test('a session from another phone has none, and a newer copy of this '
        "phone's own clears none", () async {
      await aMeasuredSession();
      final backup = WorkoutBackup(db, remote);
      await backup.run();
      final mine = Map<String, dynamic>.of(remote.changes.single);
      remote
        ..written(<String, dynamic>{...mine, 'name': 'Push day'})
        ..written(<String, dynamic>{
          ...mine,
          'id': 'w2',
          'exercises': <Object?>[],
        });
      await backup.run();

      final sessions = <String, Session>{
        for (final s in await DriftSessionHistory(db).all()) s.id: s,
      };
      expect(sessions['w1']!.name, 'Push day');
      expect(sessions['w1']!.figures.averageBpm, 98765);
      final row = await (db.select(
        db.workouts,
      )..where((w) => w.id.equals('w2'))).getSingle();
      expect(row.heartAverageBpm, isNull);
      expect(row.activeKilocalories, isNull);
    });

    test('a printed row does not say what was measured', () async {
      await aMeasuredSession();
      final row = await db.select(db.workouts).getSingle();
      expect('$row', contains('Push'));
      expect('$row', isNot(contains('9876')));
      expect('${row.toCompanion(false)}', isNot(contains('9876')));
      final session = (await DriftSessionHistory(db).all()).single;
      expect('$session ${session.figures}', isNot(contains('9876')));
    });
  });

  group('the coach', () {
    test('is asked the same question about a session, measured or not', () {
      CoachNote? note({required bool measured}) {
        final log = _stuck(measured: measured);
        return CoachNotes.before(
          log: log.take(4).toList(),
          now: log.last.startedAt,
          movements: const <AskedMovement>[
            AskedMovement('Barbell Bench Press', sets: 3, reps: 8),
          ],
        );
      }

      final with_ = note(measured: true)!;
      final without = note(measured: false)!;
      expect(with_.ask, isNotNull);
      expect(with_.ask, without.ask);
      expect(with_.headline, without.headline);
      expect(with_.detail, without.detail);
      expect(
        '${with_.headline}${with_.detail}${with_.ask}'.contains('9876'),
        isFalse,
      );
    });

    test('is sent no figure, in a question or in a swap', () async {
      final functions = _Functions();
      final client = _Client(functions);
      final consent = InMemoryAiConsentStore();
      await consent.grant();
      final session = _stuck(measured: true).last;
      await SupabaseCoach(
        client,
        consent: consent,
      ).ask('What should I change?', conversationId: 'c1');
      try {
        await SupabaseCoachPlanner(
          client,
          consent: consent,
        ).swap(message: 'No bench free', session: session);
      } on Object {
        // The answer here is not a real one. What was sent is the point.
      }
      expect(functions.bodies, hasLength(2));
      functions.bodies.forEach(_expectNone);
      expect(functions.bodies.last['session'], <String, Object?>{
        'exercises': <Object?>[
          <String, Object?>{
            'name': 'Barbell Bench Press',
            'sets': <Object?>[
              for (var i = 0; i < 3; i++)
                <String, Object?>{'is_completed': true},
            ],
          },
        ],
      });
    });

    test('and what its server reads of the log has no column for one', () {
      final brief = File(
        '../../supabase/functions/coach/lift_log.ts',
      ).readAsStringSync();
      expect(brief, contains('workouts'));
      expect(
        RegExp('heart|bpm|calor|kcal', caseSensitive: false).hasMatch(brief),
        isFalse,
      );
    });
  });

  test('only what stores a figure or draws one touches it', () {
    // A list, so that a new file reading one is noticed here and looked at.
    const allowed = <String>{
      'lib/src/core/database/app_database.dart',
      'lib/src/core/database/tables.dart',
      'lib/src/features/health/domain/session_figures.dart',
      'lib/src/features/health/domain/session_heart.dart',
      'lib/src/features/health/presentation/figure_tiles.dart',
      'lib/src/features/tracking/data/drift_session_recorder.dart',
      'lib/src/features/tracking/data/session_hydration.dart',
      'lib/src/features/tracking/domain/session.dart',
      'lib/src/features/tracking/presentation/session_summary_screen.dart',
    };
    final touches = RegExp(
      r'SessionFigures|\.figures\b|heartAverageBpm|heartMaximumBpm|'
      'activeKilocalories',
    );
    final found = <String>{
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.path.endsWith('.g.dart') &&
            touches.hasMatch(file.readAsStringSync()))
          file.path.replaceAll(r'\', '/'),
    };
    expect(found, allowed);
  });
}
