import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/core/database/app_database.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/home/domain/lift_tab.dart';
import 'package:mgk_lift/src/features/home/presentation/lift_shell.dart';
import 'package:mgk_lift/src/features/stats/data/drift_session_history.dart';
import 'package:mgk_lift/src/features/stats/presentation/history_screen.dart';
import 'package:mgk_lift/src/features/sync/data/sync_queue.dart';
import 'package:mgk_lift/src/features/sync/domain/sync_status.dart';
import 'package:mgk_lift/src/features/sync/presentation/backup_scheduler.dart';
import 'package:mgk_lift/src/features/tracking/data/drift_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/presentation/session_summary_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../tracking/phone_sizes.dart';
import '../tracking/session_driver.dart';

/// Phase 6 — history you can fix: every session, each one openable, editable
/// with the session screen's own rules, and deletable with Undo.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.memory());
  tearDown(() async => db.close());

  /// A finished session: one movement, [ticked] of [rows] sets done.
  Future<String> finished(
    String id, {
    String name = 'Push',
    int rows = 2,
    int ticked = 2,
    DateTime? at,
  }) async {
    final started = at ?? DateTime(2026, 9, 23, 18);
    await db
        .into(db.workouts)
        .insert(
          WorkoutsCompanion.insert(
            id: id,
            name: name,
            startedAt: started,
            endedAt: Value(started.add(const Duration(minutes: 55))),
            durationS: const Value(3300),
            updatedAt: Value(started.add(const Duration(minutes: 55))),
            syncedAt: Value(started.add(const Duration(hours: 1))),
          ),
        );
    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: '$id-e',
            workoutId: id,
            name: 'Barbell Bench Press',
          ),
        );
    for (var n = 1; n <= rows; n++) {
      await db
          .into(db.exerciseSets)
          .insert(
            ExerciseSetsCompanion.insert(
              id: '$id-s$n',
              exerciseId: '$id-e',
              setNumber: Value(n),
              reps: const Value(5),
              weightKg: const Value(100),
              isCompleted: Value(n <= ticked),
            ),
          );
    }
    return id;
  }

  group('the editing recorder', () {
    test('changes the finished session it is aimed at', () async {
      await finished('past');
      final editor = DriftSessionRecorder.editing(db, 'past');

      final session = (await editor.current())!;
      expect(session.id, 'past');
      expect(session.isInProgress, isFalse);

      await editor.updateSet('past-s1', reps: 8);
      final after = (await editor.current())!;
      expect(after.exercises.single.sets.first.reps, 8);
    });

    test('saving drops unticked sets, keeps the date, and marks it for '
        'backup', () async {
      await finished('past', rows: 3, ticked: 2);
      final before = await (db.select(
        db.workouts,
      )..where((w) => w.id.equals('past'))).getSingle();
      final editor = DriftSessionRecorder.editing(db, 'past');

      final saved = await editor.finish(at: DateTime(2026, 9, 29, 9));

      expect(saved.exercises.single.sets, hasLength(2));
      final row = await (db.select(
        db.workouts,
      )..where((w) => w.id.equals('past'))).getSingle();
      // Fixing Tuesday on Monday does not move it to Monday.
      expect(row.endedAt, before.endedAt);
      expect(row.durationS, before.durationS);
      expect(
        (await SyncQueue(db).dirtyWorkouts()).map((w) => w.id),
        contains('past'),
      );
    });

    test('never touches the session in progress', () async {
      await finished('past');
      final live = DriftSessionRecorder(
        db,
        idFactory: () => 'live-${DateTime.now().microsecondsSinceEpoch}',
      );
      final open = await live.start(name: 'Today');
      final editor = DriftSessionRecorder.editing(db, 'past');

      await editor.addExercise('Cable Fly');

      expect((await live.current())!.id, open.id);
      expect((await live.current())!.exercises, isEmpty);
      expect((await editor.current())!.exercises, hasLength(2));
    });

    test('does not start or discard sessions', () async {
      await finished('past');
      final editor = DriftSessionRecorder.editing(db, 'past');
      expect(editor.start, throwsStateError);
      await editor.discard();
      expect(
        await editor.current(),
        isNotNull,
        reason: 'a no-op, not a delete',
      );
    });
  });

  group('deleting a past session', () {
    test('is soft: it leaves the log, and goes up as a tombstone', () async {
      await finished('a');
      await finished('b', at: DateTime(2026, 9, 24, 18));
      final history = DriftSessionHistory(db);

      await history.remove('a');

      expect((await history.all()).map((s) => s.id), <String>['b']);
      final row = await (db.select(
        db.workouts,
      )..where((w) => w.id.equals('a'))).getSingle();
      expect(row.deletedAt, isNotNull);
      expect(
        (await SyncQueue(db).dirtyWorkouts()).map((w) => w.id),
        contains('a'),
      );
    });

    test('and Undo puts it back', () async {
      await finished('a');
      final history = DriftSessionHistory(db);
      await history.remove('a');
      await history.restore('a');
      expect((await history.all()).single.id, 'a');
    });

    test('never reaches a session in progress', () async {
      final live = DriftSessionRecorder(db, idFactory: () => 'open');
      await live.start();
      await DriftSessionHistory(db).remove('open');
      expect(await live.current(), isNotNull);
    });
  });

  group('the history screen', () {
    Session s(String id, DateTime at) => Session(
      id: id,
      name: 'Session $id',
      startedAt: at,
      endedAt: at.add(const Duration(hours: 1)),
    );

    testWidgets('every session, grouped by week, newest first', (tester) async {
      final opened = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: HistoryScreen(
            now: DateTime(2026, 9, 29, 12), // a Tuesday
            log: <Session>[
              s('a', DateTime(2026, 9, 28, 18)),
              s('b', DateTime(2026, 9, 23, 18)),
              s('c', DateTime(2026, 9, 9, 18)),
            ],
            onOpen: (session) => opened.add(session.id),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('THIS WEEK'), findsOneWidget);
      expect(find.text('LAST WEEK'), findsOneWidget);
      expect(find.text('WEEK OF 7 SEP'), findsOneWidget);

      await tester.tap(find.text('Session b'));
      expect(opened, <String>['b']);
    });

    testWidgets('the first week starts below the head, not under it', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: HistoryScreen(
            now: DateTime(2026, 9, 29, 12),
            log: <Session>[s('a', DateTime(2026, 9, 28, 18))],
            onOpen: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('THIS WEEK')).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.byType(PageHead)).dy),
      );
    });

    /// Three sets of five at 100 kg.
    Session lifted(String id, DateTime at, {String name = 'Push'}) => Session(
      id: id,
      name: name,
      startedAt: at,
      endedAt: at.add(const Duration(minutes: 64)),
      exercises: <SessionExercise>[
        SessionExercise(
          id: 'e-$id',
          name: 'Barbell Bench Press',
          orderIndex: 0,
          sets: <SessionSet>[
            for (var n = 1; n <= 3; n++)
              SessionSet(
                id: '$id-$n',
                setNumber: n,
                reps: 5,
                weightKg: 100,
                isCompleted: true,
              ),
          ],
        ),
      ],
    );

    HistoryScreen history(
      List<Session> log, {
      MassUnit unit = MassUnit.kilograms,
      ValueNotifier<BackupStatus>? backup,
    }) => HistoryScreen(
      now: DateTime(2026, 9, 29, 12),
      log: log,
      massUnit: unit,
      backup: backup,
      onOpen: (_) {},
    );

    testWidgets('a row says the date, time, sets and load, as You does', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpPhone(
        tester,
        history(<Session>[lifted('a', DateTime(2026, 9, 28, 18))]),
      );
      expect(
        find.bySemanticsLabel('Push, Mon 28 Sep, 1h 04m, 3 sets, 1500 kg'),
        findsOneWidget,
      );
      expect(find.byType(PhotoBackdrop), findsNothing);
      semantics.dispose();
    });

    testWidgets('in pounds', (tester) async {
      await pumpPhone(
        tester,
        history(<Session>[
          lifted('a', DateTime(2026, 9, 28, 18)),
        ], unit: MassUnit.pounds),
      );
      expect(find.textContaining('lb'), findsOneWidget);
      expect(find.textContaining('kg'), findsNothing);
    });

    testWidgets('nothing logged says so', (tester) async {
      await pumpPhone(tester, history(const <Session>[]));
      expect(find.text('Nothing logged yet.'), findsOneWidget);
      expect(find.byTooltip('Back'), findsOneWidget);
    });

    testWidgets('marks the one not backed up, and only when signed in', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final status = ValueNotifier<BackupStatus>(
        const BackupStatus(
          pending: SyncPending(
            workouts: 1,
            lastSyncedAt: null,
            waitingIds: <String>{'a'},
          ),
        ),
      );
      await pumpPhone(
        tester,
        history(<Session>[
          lifted('a', DateTime(2026, 9, 28, 18)),
          lifted('b', DateTime(2026, 9, 23, 18)),
        ], backup: status),
      );
      expect(find.byTooltip('Not backed up yet'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('not backed up yet')),
        findsOneWidget,
      );

      status.value = BackupStatus(
        state: BackupState.signedOut,
        pending: status.value.pending,
      );
      await tester.pump();
      expect(find.byTooltip('Not backed up yet'), findsNothing);
      semantics.dispose();
    });

    for (final phone in kTightPhones) {
      testWidgets('fits at ${phone.name}, full and empty', (tester) async {
        await pumpPhone(
          tester,
          history(<Session>[
            for (var i = 0; i < 9; i++)
              lifted(
                '$i',
                DateTime(2026, 9, 28 - 3 * i, 18),
                name: 'Upper body, heavy, the long version',
              ),
          ]),
          size: phone.size,
          text: phone.text,
        );
        await scrollThrough(tester);
        await pumpPhone(
          tester,
          history(const <Session>[]),
          size: phone.size,
          text: phone.text,
        );
      });
    }
  });

  group('a past session\'s page', () {
    testWidgets('reads like the summary, with Edit and Delete instead of '
        "Finish's actions", (tester) async {
      var edits = 0;
      var deletes = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: SessionSummaryScreen(
            session: Session(
              id: 'x',
              name: 'Push',
              startedAt: DateTime(2026, 9, 23, 18),
              endedAt: DateTime(2026, 9, 23, 19),
            ),
            onEdit: () => edits++,
            onDelete: () => deletes++,
            onOpenCoach: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PUSH, WED 23 SEP'), findsOneWidget);
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.byTooltip('Ask the coach'), findsNothing);
      expect(find.text('Back to Track'), findsNothing);
      expect(find.text('Talk it over with your coach'), findsNothing);
      await tester.tap(slab('Edit session'));
      await tester.tap(find.text('Delete session'));
      expect(edits, 1);
      expect(deletes, 1);
    });
  });

  group('through the shell', () {
    Future<void> openFromProfile(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(1080, 4000)
        ..devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      var n = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: LiftShell(
            recorder: DriftSessionRecorder(db, idFactory: () => 'n-${++n}'),
            editorFor: (id) => DriftSessionRecorder.editing(
              db,
              id,
              idFactory: () => 'e-${++n}',
            ),
            history: DriftSessionHistory(db),
            initialTab: LiftTab.you,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Push'));
      await tester.pumpAndSettle();
    }

    testWidgets('delete asks, then offers Undo', (tester) async {
      await finished('past');
      await openFromProfile(tester);

      await tester.tap(find.text('Delete session'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(await DriftSessionHistory(db).all(), isEmpty);
      expect(find.text('Push deleted.'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Undo'));
      await tester.pumpAndSettle();
      expect(await DriftSessionHistory(db).all(), hasLength(1));
    });

    testWidgets('edit uses the session screen, and saves on Done', (
      tester,
    ) async {
      await finished('past', rows: 2, ticked: 1);
      await openFromProfile(tester);

      await tester.tap(slab('Edit session'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Editing, '), findsOneWidget);
      await sessionMenu(tester);
      expect(find.text('Discard session'), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      // Log the second set: no rest while editing, and none to start.
      expect(find.textContaining(RegExp('^REST')), findsNothing);
      await logSet(tester);
      expect(find.textContaining(RegExp('^REST')), findsNothing);

      await tester.tap(headerButton('Done'));
      await tester.pumpAndSettle();

      // Back on the session's page, as it now is.
      expect(slab('Edit session'), findsOneWidget);
      final log = await DriftSessionHistory(db).all();
      expect(log.single.completedSets, 2);
    });
  });

  test('SessionRecorder has the editing contract', () {
    // Compile-time: the editing recorder is a SessionRecorder like any other,
    // which is what lets the session screen take it unchanged.
    final SessionRecorder r = DriftSessionRecorder.editing(db, 'x');
    expect(r, isA<SessionRecorder>());
  });
}
