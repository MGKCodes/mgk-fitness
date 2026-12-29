import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/core/database/app_database.dart';
import 'package:mgk_lift/src/features/coaching/domain/coach_note.dart';
import 'package:mgk_lift/src/features/planning/domain/session_prescription.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan.dart';
import 'package:mgk_lift/src/features/stats/data/drift_session_history.dart';
import 'package:mgk_lift/src/features/sync/data/sync_queue.dart';
import 'package:mgk_lift/src/features/tracking/data/drift_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/data/in_memory_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/progression.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/template_movement.dart';
import 'package:mgk_units/mgk_units.dart';

/// "How did it feel?", kept and used (decision 0014). The rule itself is in
/// `progression_test.dart`.

const bench = 'Barbell Bench Press';
final DateTime monday = DateTime(2026, 12, 21, 18);

Session _done(
  int daysAgo, {
  SessionFeel? feel,
  List<int> reps = const <int>[8, 8, 8],
  double kg = 60,
}) {
  final on = monday.subtract(Duration(days: daysAgo));
  return Session(
    id: 'd$daysAgo',
    name: 'Push',
    startedAt: on,
    endedAt: on.add(const Duration(hours: 1)),
    exercises: <SessionExercise>[
      SessionExercise(
        id: 'e$daysAgo',
        name: bench,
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
    feel: feel,
  );
}

void main() {
  group('every place that says what is next says the same', () {
    const movements = <TemplateMovement>[
      TemplateMovement(bench, sets: 3, repTarget: 8),
    ];
    const asked = <AskedMovement>[AskedMovement(bench, sets: 3, reps: 8)];
    const slots = <MovementSlot>[
      MovementSlot(
        id: 'bench',
        role: 'horizontal press',
        movement: bench,
        sets: 3,
        reps: 8,
      ),
    ];

    void agree(SessionFeel? feel, double kg, String? after, String? before) {
      final session = _done(7, feel: feel);
      final log = <Session>[
        session,
        _done(14, reps: const <int>[8, 8, 7]),
      ];

      final today = openingLifts(movements, log, now: monday).single.next;
      expect(today.weight!.kilograms, kg);
      final seeded = seedWorkout(movements, log, now: monday).single.sets;
      expect(seeded, today.sets);

      final planned = SessionPrescription.forDay(
        slots,
        log: log,
        now: monday,
      ).single;
      expect(planned.target!.kilograms, kg);
      expect(planned.note, today.reason(MassUnit.kilograms));

      expect(
        CoachNotes.after(
          session: session,
          log: log,
          movements: asked,
        )?.headline,
        after,
      );
      expect(
        CoachNotes.before(movements: asked, log: log, now: monday)?.headline,
        before,
      );
    }

    test('after no answer', () {
      agree(null, 62.5, '$bench goes up next time', '$bench goes up today');
    });

    test('after all out', () {
      agree(
        SessionFeel.allOut,
        60,
        '$bench stays at 60 kg next time',
        '$bench stays at 60 kg today',
      );
    });

    test('after easy', () {
      agree(
        SessionFeel.easy,
        65,
        '$bench goes up next time',
        '$bench goes up today',
      );
      final note = CoachNotes.after(
        session: _done(0, feel: SessionFeel.easy),
        log: const <Session>[],
        movements: asked,
      )!;
      expect(
        note.detail,
        '65 kg, from 60 kg. You got all 3 sets of 8 today, '
        'and said it was easy.',
      );
    });

    test('a lift held by the answer is not called stopped', () {
      // Three sessions at one top set is a stall, unless what holds it is that
      // the lifter asked for it.
      final log = <Session>[
        for (final d in <int>[7, 14, 21, 28])
          _done(d, feel: SessionFeel.allOut),
      ];
      final note = CoachNotes.before(movements: asked, log: log, now: monday)!;
      expect(note.kind, CoachNoteKind.held);
      expect(
        note.detail,
        'You got all 3 sets of 8 last time, and said it was all out.',
      );
    });
  });

  group('kept', () {
    test('until the app is next opened, and without waking backup', () async {
      final dir = Directory.systemTemp.createTempSync('lift_feel');
      addTearDown(() => dir.deleteSync(recursive: true));
      AppDatabase open() =>
          AppDatabase(NativeDatabase(File('${dir.path}/lift.sqlite')));

      var db = open();
      var n = 0;
      final recorder = DriftSessionRecorder(db, idFactory: () => 'id-${++n}');
      await recorder.start(name: 'Push', at: DateTime(2026, 12, 21, 18));
      await recorder.addExercise(bench);
      await recorder.addSet('id-2', reps: 8, weightKg: 60);
      await recorder.updateSet('id-3', isCompleted: true);

      // Not while it is open.
      await recorder.setFeel('id-1', SessionFeel.easy);
      expect((await recorder.current())!.feel, isNull);

      final finished = await recorder.finish(at: DateTime(2026, 12, 21, 19));
      expect(finished.feel, isNull);

      // As backup leaves it.
      final stamp = DateTime(2026, 12, 21, 19, 1);
      await db
          .update(db.workouts)
          .write(WorkoutsCompanion(syncedAt: Value(stamp)));
      final before = await db.select(db.workouts).getSingle();
      expect(SyncQueue.isDirty(before), isFalse);

      await recorder.setFeel(finished.id, SessionFeel.allOut);
      final row = await db.select(db.workouts).getSingle();
      expect(row.updatedAt, before.updatedAt);
      expect(SyncQueue.isDirty(row), isFalse);
      await db.close();

      db = open();
      addTearDown(() => db.close());
      expect(
        (await DriftSessionHistory(db).all()).single.feel,
        SessionFeel.allOut,
      );

      // Correcting a rep later keeps what was said.
      final editor = DriftSessionRecorder.editing(db, finished.id);
      await editor.updateSet('id-3', reps: 9);
      expect((await editor.finish()).feel, SessionFeel.allOut);

      // And it can be taken back.
      await DriftSessionRecorder(db).setFeel(finished.id, null);
      expect((await DriftSessionHistory(db).all()).single.feel, isNull);
    });

    test('in memory, for a session finished there', () async {
      final recorder = InMemorySessionRecorder();
      await recorder.start();
      await recorder.addExercise(bench);
      final done = await recorder.finish();
      await recorder.setFeel(done.id, SessionFeel.hard);
      expect(recorder.finished!.feel, SessionFeel.hard);
      await recorder.setFeel('another', null);
      expect(recorder.finished!.feel, SessionFeel.hard);
    });

    test('a word this build does not know is no answer', () {
      expect(SessionFeel.fromStored('brutal'), isNull);
      expect(SessionFeel.fromStored(null), isNull);
      for (final feel in SessionFeel.values) {
        expect(SessionFeel.fromStored(feel.stored), feel);
      }
    });
  });
}
