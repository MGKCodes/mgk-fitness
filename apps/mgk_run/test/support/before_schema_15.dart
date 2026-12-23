import 'package:mgk_run/src/core/database/app_database.dart';

/// Takes out of [db] what schema 15 added, and 16 after it, for a test that
/// winds a database back to an older version and upgrades it.
Future<void> dropSchema15(AppDatabase db) async {
  await dropSchema16(db);
  for (final (table, column) in <(String, String)>[
    ('runs', 'heart_avg_bpm'),
    ('runs', 'heart_max_bpm'),
    ('runs', 'active_energy_kcal'),
    ('run_splits', 'heart_avg_bpm'),
  ]) {
    await db.customStatement('ALTER TABLE $table DROP COLUMN $column');
  }
}

/// Takes out of [db] what schema 16 added.
Future<void> dropSchema16(AppDatabase db) =>
    db.customStatement('DROP TABLE coach_screen_words');
