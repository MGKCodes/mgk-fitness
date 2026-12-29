import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'health_figure.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// The on-device database — the offline-first source of truth for a session in
/// progress.
///
/// Supabase is a backup and cross-device store, never the authority for a set
/// being logged right now. A lifter is standing at a rack in a basement; the
/// network is optional and the database is not.
///
/// The coach is the other half of the app and takes the opposite posture: it
/// needs a connection and says so. Nothing here depends on it.
@DriftDatabase(
  tables: [Workouts, Exercises, ExerciseSets, ProgressPhotos, SyncMeta],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Opens the real on-device database file.
  AppDatabase.open() : this(_openConnection());

  /// In-memory, for tests. Every test gets its own database and none of them
  /// touch the disk.
  AppDatabase.memory() : this(NativeDatabase.memory());

  @override
  int get schemaVersion => 11;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _createIndexes();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        // Warm-up sets, so they can be kept out of volume and personal bests.
        // Defaulted to 'working', which is what every existing row was — the
        // concept did not exist, so nothing was a warm-up.
        await m.addColumn(exerciseSets, exerciseSets.setType);
      }
      if (from < 3) {
        // Progress photos. A new table rather than a column, so nothing
        // existing is touched.
        await m.createTable(progressPhotos);
      }
      if (from < 4) {
        // Sync. `syncedAt` stays null on every existing row, which is exactly
        // right: nothing has ever been uploaded, so everything is pending.
        await m.addColumn(workouts, workouts.syncedAt);
        await m.createTable(syncMeta);
      }
      if (from < 5) {
        // Where a saved workout came from, when it came from one of the
        // fifteen. Null on every existing row and that is correct — nothing in
        // the app has ever written a template, so no row can have an origin.
        //
        // Deliberately landed *before* the write path rather than after it. A
        // column added later would need a backfill guessing which meaning each
        // existing `templateId` carried; added now there is nothing to guess.
        await m.addColumn(workouts, workouts.premadeId);
      }
      if (from < 6) {
        // Photos go to the bucket now. Null on every existing row, which is
        // exactly right: nothing has ever been uploaded, so every photo a
        // lifter already has counts as pending and goes up on the first run.
        await m.addColumn(progressPhotos, progressPhotos.syncedAt);
      }
      if (from < 8) {
        // A session remembers the workout it started from, as it was then, so
        // the workout can learn from it at Finish. Null on every existing row,
        // which is right: no session before this one was started that way.
        await m.addColumn(workouts, workouts.templateSnapshot);
      }
      if (from < 9) {
        // What the last upload of a row made of it — the server's refusal, how
        // many tries, and when — so one bad row is set aside with its reason
        // instead of stopping every row behind it. Empty on every existing row,
        // which is right: nothing has been refused yet.
        await m.addColumn(workouts, workouts.syncError);
        await m.addColumn(workouts, workouts.syncAttempts);
        await m.addColumn(workouts, workouts.lastSyncAttemptAt);
      }
      if (from < 10) {
        // How a session felt, asked when it ends. Null on every existing row,
        // which is right: nobody was asked, and no answer changes nothing.
        await m.addColumn(workouts, workouts.feel);
      }
      if (from < 11) {
        // What Health measured beside a session. Null on every existing row,
        // which is right: nothing was measuring.
        await m.addColumn(workouts, workouts.heartAverageBpm);
        await m.addColumn(workouts, workouts.heartMaximumBpm);
        await m.addColumn(workouts, workouts.activeKilocalories);
      }
      // 7 changes no shape; it adds the indexes below. A photo slot that went
      // unguarded on a fresh install is deduplicated first — see
      // [_createIndexes].
      await _createIndexes();
    },
    beforeOpen: (details) async {
      // Off by default in SQLite, and the cascade from Workouts through
      // Exercises to ExerciseSets is the thing that stops a deleted session
      // leaving orphaned sets behind.
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// Every index this database relies on, created if missing — from both
  /// `onCreate` and `onUpgrade`, so a fresh install and an upgraded one end up
  /// with the same set.
  ///
  /// **That was not true before schema 7.** The photo slot index was created
  /// only at the foot of `onUpgrade`, so every install that started at
  /// version 3 or later never had it. Nothing failed loudly: the rule it
  /// enforces was simply unguarded on exactly the devices that never upgraded.
  Future<void> _createIndexes() async {
    // A session's movements, and a movement's sets, are read on every change a
    // lifter makes and for every session in the log. Without these each read
    // scanned the whole table.
    await customStatement(
      'create index if not exists exercises_workout_order '
      'on exercises (workout_id, order_index)',
    );
    await customStatement(
      'create index if not exists exercise_sets_exercise_number '
      'on exercise_sets (exercise_id, set_number)',
    );

    // The slot rule, as an index rather than a table constraint: drift's
    // `customConstraints` replaces the generated ones wholesale, and a partial
    // unique index is the only way to say "one live photo per week per pose"
    // while still keeping soft-deleted rows around.
    //
    // A device that ran without it may hold two live photos in one slot, and
    // creating a unique index over them would fail and take the database down
    // with it. So the older of any pair is retired first — the same outcome a
    // retake produces, newest wins — as a soft delete, so it syncs as one.
    await customStatement(
      'update progress_photos '
      "set deleted_at = cast(strftime('%s', 'now') as integer), "
      "updated_at = cast(strftime('%s', 'now') as integer) "
      'where deleted_at is null and id not in ('
      'select id from ('
      'select id, row_number() over ('
      'partition by week_start, pose_type order by taken_at desc, rowid desc'
      ') as rn from progress_photos where deleted_at is null'
      ') where rn = 1)',
    );
    await customStatement(
      'create unique index if not exists progress_photos_slot '
      'on progress_photos (week_start, pose_type) where deleted_at is null',
    );
  }
}

const String _fileName = 'mgk_lift.sqlite';

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    return NativeDatabase.createInBackground(File(p.join(dir.path, _fileName)));
  });
}

/// Whether this phone held Lift's database before this launch.
///
/// **The one fact that says "new install" without reading anything.** [open]
/// is lazy: the file is made by the first query, so asked before anything
/// queries it, a missing file means Lift has never run here. Every phone that
/// ever ran Lift has one, 2.0.0 included. The first open (ADR-0006) needs the
/// answer before the database is warm: reading it for training can take
/// seconds on a slow first launch, and a check that runs out of time cannot
/// tell a new phone from an upgraded one.
///
/// Anything it cannot read answers true, which sends the first open down its
/// careful path rather than claiming a phone is new.
Future<bool> liftDatabaseExists() async {
  try {
    final dir = await getApplicationDocumentsDirectory();
    return await File(p.join(dir.path, _fileName)).exists();
  } on Object {
    return true;
  }
}
