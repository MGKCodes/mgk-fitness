import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/database/app_database.dart';
import '../../../core/supabase/paged_select.dart';
import '../../../core/supabase/uploads.dart';
import 'run_backup.dart';

/// Mirrors runs to the shared Supabase platform (the `run` schema) so they
/// survive losing the phone.
///
/// This closes a hole rather than adding a feature. Plans, coach memory,
/// profiles and settings all had a mirror; runs never did, while History read
/// from Supabase — so a recorded run was written to Drift, pushed nowhere, and
/// never appeared in the log. The only runs anyone saw were seeded ones.
///
/// **That second half is no longer true, and the difference matters here.** The
/// log is read from Drift now (ADR-0023), so this is a mirror and only a mirror:
/// nothing a runner can see on their own phone depends on a push landing. It
/// was carrying two jobs — surviving a lost phone, and making runs visible at
/// all — and it is left with the one it was built for.
///
/// A **backup, not the source of truth** (CLAUDE.md rule 1), and the same
/// contract as [SupabasePlanBackup]: push-only, never on a read path, called
/// after the local write has already committed, and every failure is a no-op
/// for the caller. A run that fails to push is still a run on the phone — and
/// the failure is recorded by `ReportedRunBackup` on the way past, because a
/// no-op for the caller should not mean invisible to everybody.
///
/// RLS scopes every table to `auth.uid()`, and rows carry `user_id` because the
/// policies check it on write. It is read once for each [Upload]: read again
/// for each run, a backfill under way when the account changed gave the rest of
/// one runner's log, routes and all, to the next.
class SupabaseRunBackup implements RunBackup {
  SupabaseRunBackup({required AppDatabase db, SupabaseClient? client})
    : _db = db,
      _client = client ?? Supabase.instance.client;

  final AppDatabase _db;
  final SupabaseClient _client;

  SupabaseQuerySchema get _run => _client.schema('run');

  /// Whose upload each run's row went up in, for the trace that follows it.
  final Map<String, Upload> _sentIn = <String, Upload>{};

  /// How many trace points to send at once.
  ///
  /// A run is a point every few seconds, so an hour is on the order of a
  /// thousand rows and a long trail run several thousand. One request with all
  /// of them is a payload big enough to time out on a phone signal, and a
  /// timeout would lose the whole trace rather than part of it.
  static const int _pointBatch = 500;

  /// Pushes one run and everything belonging to it.
  ///
  /// Returns true when the run itself reached Supabase. The trace is pushed
  /// after and separately: a run whose summary is safe but whose points failed
  /// is a far better outcome than neither, and the summary is what the log,
  /// the standing and the coach's brief are all built from.
  ///
  /// **The map is enumerated rather than generated**, so a local column cannot
  /// silently become a remote write. That cuts both ways, and it has cut the
  /// wrong way once: `elevation_max_m` and `steps` were listed here before
  /// `run.runs` had them, and every upsert failed with PGRST204 until the
  /// migration landed (`20260929114055_run_elevation_max_and_steps.sql`). A
  /// column added here has to be live in Postgres before the build that sends
  /// it ships — the race columns below included.
  @override
  Future<bool> pushRun(String runId) async {
    final upload = Uploads.of(_client).begin();
    if (upload == null) return false;
    _sentIn[runId] = upload;
    return _pushRun(upload, runId);
  }

  Future<bool> _pushRun(Upload upload, String runId) async {
    final row = await _db.runById(runId);
    if (row == null) return false;

    await upload.send(
      () => _run.from('runs').upsert(<String, dynamic>{
        'id': row.id,
        'user_id': upload.account,
        'started_at': row.startedAt.toUtc().toIso8601String(),
        'duration_s': row.durationS,
        'distance_m': row.distanceM,
        'avg_pace_s_per_km': row.avgPaceSPerKm,
        'elevation_gain_m': row.elevationGainM,
        // Added to `run.runs` on 2026-09-01. Before that both were dropped here
        // and a run restored onto a new phone came back without them.
        'elevation_max_m': row.elevationMaxM,
        'steps': row.steps,
        'avg_hr': row.avgHr,
        'max_hr': row.maxHr,
        'cadence': row.cadence,
        'calories_est': row.caloriesEst,
        'source': row.source,
        'type': row.type,
        'external_id': row.externalId,
        'rpe': row.rpe,
        'notes': row.notes,
        'session_id': row.sessionId,
        // The race, when the run was one (ADR-0049). A confirmed official time is
        // the one figure on a run nothing can rebuild, so it goes up with the
        // run rather than staying on the phone the way a plan's result did.
        'race_distance_m': row.raceDistanceM,
        'race_time_s': row.raceTimeS,
        'race_name': row.raceName,
      }),
    );
    return true;
  }

  /// Pushes a run's trace, in batches. Safe to repeat: the primary key is
  /// `(run_id, seq)`, so a re-push of a point already there is a no-op rather
  /// than a duplicate.
  ///
  /// **The points and the splits go up; `run_best_efforts` does not.** The
  /// device grew that table in schema version 9 and there is no matching table
  /// in the `run` schema, so a run's records are local-only: the schema is not
  /// this app's to change.
  ///
  /// `elevation_max_m` and `steps` used to be in that sentence. They were
  /// columns, not a table, and both now exist in `run.runs` — so the only thing
  /// still local-only is a runner's records, which are derived from a trace
  /// that does go up and can be recomputed.
  ///
  /// It is the cheapest of the three gaps to live with, and worth saying why
  /// rather than leaving somebody to work it out. The records are a pure
  /// function of the trace, and the trace *is* mirrored — so a restore onto a
  /// new phone brings back everything needed to recompute them, and the day a
  /// backfill runs over restored runs (`AppDatabase.backfillBestEfforts` is
  /// already that walk) the records come back identical rather than
  /// approximated. Until something calls it after a restore, a runner who
  /// changes phone sees their records rebuild from new runs only.
  ///
  /// **Part of the upload its run's row went up in**, when there was one: the
  /// row can take long enough for the account to change before its route goes.
  @override
  Future<void> pushTrace(String runId) async {
    final upload = _sentIn.remove(runId) ?? Uploads.of(_client).begin();
    if (upload == null) return;
    await _pushTrace(upload, runId);
  }

  /// The points after [after], where the server already holds that far, then
  /// the splits. **In that order, and the points in theirs**: how far a trace
  /// got is read back from where it stops ([backfill]).
  Future<void> _pushTrace(Upload upload, String runId, {int? after}) async {
    final points = <RunPointRow>[
      for (final p in await _db.pointsForRun(runId))
        if (after == null || p.seq > after) p,
    ];
    for (var i = 0; i < points.length; i += _pointBatch) {
      final slice = points.skip(i).take(_pointBatch);
      await upload.send(
        () => _run.from('run_points').upsert(<Map<String, dynamic>>[
          for (final p in slice)
            <String, dynamic>{
              'run_id': runId,
              'user_id': upload.account,
              'seq': p.seq,
              'lat': p.lat,
              'lng': p.lng,
              'altitude_m': p.altitudeM,
              'accuracy_m': p.accuracyM,
              'recorded_at': p.timestamp.toUtc().toIso8601String(),
            },
        ]),
      );
    }

    final splits = await _db.splitsForRun(runId);
    if (splits.isEmpty) return;
    await upload.send(
      () => _run.from('run_splits').upsert(<Map<String, dynamic>>[
        for (final s in splits)
          <String, dynamic>{
            'run_id': runId,
            'user_id': upload.account,
            'seq': s.seq,
            'distance_m': s.distanceM,
            'duration_s': s.durationS,
            'avg_hr': s.avgHr,
          },
      ]),
    );
  }

  /// Sends every local run the backup does not already hold.
  ///
  /// Compares ids rather than tracking a `pushed_at` per row. A column would
  /// be one more piece of state to keep true, and it would still be wrong for
  /// the case that matters most — runs recorded before any of this existed,
  /// which no local flag could know about. Ids are cheap: one paged select of
  /// a single column, and the answer is exact rather than inferred.
  ///
  /// **A run the server has may still be missing its route.** The row goes
  /// first, and the connection or the account can go before the rest, so the
  /// same read asks where each run's points and splits stop. Points go up in
  /// order and splits after them, so stopping short of the phone's copy on
  /// either is a trace cut off, and what is missing is sent. A run with no
  /// route, or too short for a split, stops where the phone's does and is left
  /// alone, as is one the phone holds less of than the server.
  ///
  /// Sending a point again cannot make two: the key is `(run_id, seq)`.
  ///
  /// **Finished runs only.** [AppDatabase.allRuns] answers every row,
  /// including one `RecordingRunRecorder.start` began that nothing has
  /// finished yet — a null `endedAt` is its recovery marker, not a run ready
  /// to mirror. Without this filter, a run killed mid-recording (an iOS
  /// memory kill, a task swipe, a crash — before launch recovery existed to
  /// catch it) got backfilled as 0 m in 0:00, and a restore onto another
  /// phone brought that back as a finished-looking run that never happened.
  /// `endedAt` is also what recovery writes once it settles such a run, so
  /// this is the same filter as everywhere else that reads the log — never a
  /// gap, just a run this pass has not reached yet.
  ///
  /// All of it is one upload. It stops, with [UploadNotWanted], the moment
  /// its account is no longer the one signed in.
  @override
  Future<int> backfill() async {
    final upload = Uploads.of(_client).begin();
    if (upload == null) return 0;
    final local = (await _db.allRuns())
        .where((run) => run.endedAt != null)
        .toList();
    if (local.isEmpty) return 0;

    final remote = await upload.send(
      () => fetchAllPages(
        (f, t) => _run
            .from('runs')
            .select('id, run_points(seq), run_splits(seq)')
            .order('id')
            .order('seq', referencedTable: 'run_points', ascending: false)
            .limit(1, referencedTable: 'run_points')
            .order('seq', referencedTable: 'run_splits', ascending: false)
            .limit(1, referencedTable: 'run_splits')
            .range(f, t),
      ),
    );
    final held = <String, ({int? point, int? split})>{
      for (final r in remote)
        r['id'] as String: (
          point: _lastSeq(r['run_points']),
          split: _lastSeq(r['run_splits']),
        ),
    };
    final ends = await _db.traceEnds();

    var sent = 0;
    for (final run in local) {
      final there = held[run.id];
      if (there == null) {
        // The whole run: a row absent from the server has no trace there.
        if (!await _pushRun(upload, run.id)) continue;
        await _pushTrace(upload, run.id);
        sent++;
        continue;
      }
      final here = ends[run.id];
      if (here == null) continue;
      if ((here.point ?? -1) > (there.point ?? -1) ||
          (here.split ?? -1) > (there.split ?? -1)) {
        await _pushTrace(upload, run.id, after: there.point);
        sent++;
      }
    }
    return sent;
  }

  /// The `seq` of the one row an embedded read brought back, if it did.
  static int? _lastSeq(Object? rows) => rows is List && rows.isNotEmpty
      ? ((rows.first as Map<dynamic, dynamic>)['seq'] as num).toInt()
      : null;

  /// Removes a run and its trace, for a run the runner deleted locally.
  ///
  /// Without this, deleting a run on the phone would leave it in the backup and
  /// it would reappear in the log on the next read — the log is read from here.
  @override
  Future<void> deleteRun(String runId) async {
    final account = _client.auth.currentUser?.id;
    if (account == null) return;
    // Points and splits cascade on the foreign key, so the run is enough.
    await _run.from('runs').delete().eq('id', runId).eq('user_id', account);
  }
}
