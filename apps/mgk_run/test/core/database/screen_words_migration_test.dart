import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/drift_screen_words_store.dart';
import 'package:mgk_run/src/features/coaching/data/screen_words_store.dart';
import 'package:mgk_run/src/features/coaching/domain/screen_words.dart';
import 'package:mgk_run/src/features/history/data/drift_run_repository.dart';
import 'package:mgk_run/src/features/history/data/run_editor.dart';
import 'package:mgk_run/src/features/history/domain/run_draft.dart';
import 'package:mgk_run/src/features/recording/domain/run_race.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;

import '../../support/before_schema_15.dart';

const _words = ScreenWords(
  headline: 'You finished faster than you started.',
  text: 'Your last split was 5:15 /km. That is a good sign.',
);

KeptWords _kept(
  String subject, {
  String account = 'alex',
  String surface = 'run_review',
  ScreenWords? words = _words,
}) => KeptWords(
  account: account,
  surface: surface,
  subject: subject,
  about: 'as it was',
  tries: 1,
  at: DateTime(2026, 12, 23, 9),
  words: words,
);

void main() {
  test('a schema 15 database upgrades with its runs, and nothing written about '
      'them', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final dir = Directory.systemTemp.createTempSync('schema16');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/run.sqlite');

    // Today's schema minus what schema 16 added, at version 15.
    var db = AppDatabase(NativeDatabase(file));
    await db.allRuns();
    await dropSchema16(db);
    await db.customStatement('PRAGMA user_version = 15');
    await db.close();
    sqlite3.sqlite3.open(file.path)
      ..execute(
        'INSERT INTO runs (id, started_at, ended_at, duration_s, distance_m, '
        "source, type, heart_avg_bpm) VALUES ('old', 1791700000, 1791701800, "
        "1800, 5000, 'gps', 'outdoor', 150)",
      )
      ..close();

    db = AppDatabase(NativeDatabase(file));
    addTearDown(() => db.close());
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.first, 16);

    final run = (await DriftRunRepository(db).runDetail('old'))!;
    expect(run.distanceMeters, 5000);
    expect(run.heart!.averageBpm, 150);
    expect(await db.select(db.coachScreenWords).get(), isEmpty);

    // And it can hold them from here on.
    final store = DriftScreenWordsStore(db);
    await store.write(_kept('old'));
    expect((await store.read('alex', 'run_review', 'old'))!.words, _words);
  });

  group('the table', () {
    late AppDatabase db;
    late DriftScreenWordsStore store;
    late RunEditor editor;
    late String id;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      store = DriftScreenWordsStore(db);
      editor = RunEditor(db: db, now: () => DateTime(2026, 12, 23, 9));
      id = await editor.add(
        RunDraft(
          startedAt: DateTime(2026, 12, 21, 7),
          duration: const Duration(minutes: 25),
          distanceMeters: 5000,
        ),
      );
      await store.write(_kept(id));
      await store.write(_kept('another run'));
      await store.write(_kept(id, surface: 'today_line'));
    });
    tearDown(() => db.close());

    Future<ScreenWords?> review() async =>
        (await store.read('alex', 'run_review', id))?.words;

    Future<void> onlyThatOneWent() async {
      expect(await store.read('alex', 'run_review', 'another run'), isNotNull);
      expect((await store.read('alex', 'today_line', id))!.words, _words);
    }

    test('a run deleted takes its review with it', () async {
      await editor.delete(id);
      expect(await store.read('alex', 'run_review', id), isNull);
      await onlyThatOneWent();
    });

    test('a run corrected loses what was written, and not that it was asked '
        'about', () async {
      final draft = (await editor.draftOf(id))!;
      await editor.edit(
        id,
        RunDraft(
          startedAt: draft.startedAt,
          duration: const Duration(minutes: 24),
          distanceMeters: draft.distanceMeters,
        ),
      );
      expect(await review(), isNull);
      expect((await store.read('alex', 'run_review', id))!.tries, 1);
      await onlyThatOneWent();
    });

    test('a run marked as a race, or given its official time, does', () async {
      await editor.markRace(id, const RunRace(distanceMeters: 5000));
      expect(await review(), isNull);

      await store.write(_kept(id));
      await editor.markRace(
        id,
        const RunRace(
          distanceMeters: 5000,
          officialTime: Duration(minutes: 24, seconds: 50),
        ),
      );
      expect(await review(), isNull);
      await onlyThatOneWent();
    });

    test('saying how it felt does not', () async {
      final draft = (await editor.draftOf(id))!;
      await editor.edit(id, draft.withEffort(4));
      expect((await editor.draftOf(id))!.rpe, 4);
      expect(await review(), _words);
    });

    test('an answer goes only in the question it was for', () async {
      final asked = _kept(id, words: null);
      await store.write(asked);
      expect(await store.fill(asked, _words), isTrue);
      expect(await review(), _words);

      // The run went while the coach was writing.
      await editor.delete(id);
      expect(await store.fill(asked, _words), isFalse);
      expect(await store.read('alex', 'run_review', id), isNull);
    });

    test('writing over a row leaves none of it', () async {
      await store.write(_kept(id, words: null));
      final row = await db.screenWords('alex', 'run_review', id);
      expect(row!.headline, isNull);
      expect(row.body, isNull);
    });

    test('only the account asked to be kept stays', () async {
      await store.write(_kept('theirs', account: 'sam'));
      await store.keepOnly('sam');
      expect(
        (await db.select(db.coachScreenWords).get()).map((r) => r.accountId),
        <String>['sam'],
      );
      await store.keepOnly(null);
      expect(await db.select(db.coachScreenWords).get(), isEmpty);
    });

    test('one account does not read another’s', () async {
      expect(await store.read('sam', 'run_review', id), isNull);
    });
  });
}
