/// The rows `SupabasePlanBackup` writes, built as pure data.
///
/// Extracted from the writer after a year in which **not one plan reached
/// Supabase**. Two things were wrong at once and neither could be seen: the
/// profile row carried a `strength_days_per_week` column that did not exist, so
/// PostgREST rejected the statement and took the plans and plan_weeks upserts
/// down with it; and `plans.goal_distance_m` and `event_date` were `NOT NULL`,
/// which is only true of a block (ADR-0011 retired that assumption for rhythm
/// and horizon runners).
///
/// A push failure is swallowed on purpose — the plan is the device's and the
/// network must never fail a write (CLAUDE.md rule 1) — so nothing was ever
/// going to complain. That is precisely why the payload does not belong inside
/// an un-runnable method: built here, the column set is a value a test can hold
/// up against the schema, and adding a key becomes a visible diff rather than a
/// silent outage.
///
/// If you change a key in this file, there is a migration to write.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;

import '../../../core/database/app_database.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import 'plan_mappers.dart';
import 'session_step_json.dart';

/// The `runio.plans` row for a plan.
///
/// `goal_distance_m` and `event_date` are **written as null rather than
/// omitted**: a runner who was training for a marathon and is now keeping a
/// rhythm needs the old values cleared on the upsert, and an omitted key on a
/// PostgREST upsert leaves the previous one in place.
///
/// **The end of a plan does not cross this seam, and that is a known gap.**
/// Schema 10 added `finished_at` and `race_time_s` locally so a block can
/// reach its own end (ADR-0027); the `run` Postgres schema has neither column,
/// and adding them is a `db/` lane change rather than this app's. `status` is
/// the third: it is written here as a literal `'active'`, and `pushPlan`
/// demotes every other row to `'superseded'` — so a plan that finished with a
/// race locally reads as merely replaced on the server. This is the position
/// `runs.steps` and `elevation_max_m` are already in
/// ([ADR-0024](../../../../../docs/decisions/0024-elevation-is-barometric-or-absent.md)).
///
/// The cost of living with it is bounded, because a race result is a fact the
/// runner confirmed rather than one derived from anything: a restored phone
/// gets the plan and its arc back, and loses only *how* the block ended and
/// what was run on the day. There is nothing on the phone that could rebuild
/// those, which makes this the most expensive of the three gaps rather than
/// the cheapest — and it is still not worth reaching across a lane boundary
/// for. When the `run` schema next moves, these are the columns to add.
Map<String, dynamic> planRow(StoredPlan plan, String userId) {
  final p = plan.profile;
  return <String, dynamic>{
    'id': plan.id,
    'user_id': userId,
    'goal_distance_m': p.goalDistanceMeters,
    'event_date': p.eventDate == null ? null : isoDate(p.eventDate!),
    'start_date': isoDate(plan.startDate),
    'weeks': plan.skeleton.weeks.length,
    'status': 'active',
    'current_weekly_m': p.currentWeeklyMeters,
    'longest_recent_m': p.longestRecentMeters,
    'days_per_week': p.daysPerWeek,
    'strength_days_per_week': p.strengthDaysPerWeek,
    'available_weekdays': p.availableWeekdays.toList()..sort(),
    'time_trial_distance_m': p.timeTrialDistanceMeters,
    'time_trial_seconds': p.timeTrialDuration?.inSeconds,
    'injury_notes': p.injuryNotes,
    // The substance of a PlanShape.rhythm. Sent as jsonb rather than the flat
    // `weekday|meters|timed|label` text Drift uses: SQLite has no array type
    // and the local mirror stays flat on purpose, but a backup that has to be
    // re-parsed by string splitting is a backup nothing can query.
    'commitments': <Map<String, dynamic>>[
      for (final c in p.commitments)
        <String, dynamic>{
          'weekday': c.weekday,
          'distance_meters': c.distanceMeters,
          'timed': c.timed,
          'label': c.label,
        },
    ],
  };
}

/// The `runio.plan_weeks` rows for a plan's whole arc.
List<Map<String, dynamic>> weekRows(StoredPlan plan, String userId) =>
    <Map<String, dynamic>>[
      for (final w in plan.skeleton.weeks)
        <String, dynamic>{
          'id': weekId(plan.id, w.index),
          'plan_id': plan.id,
          'user_id': userId,
          'week_number': w.index,
          'phase': phaseToWire(w.phase),
          'target_volume_m': w.volumeMeters,
          'long_run_m': w.longRunMeters,
          'is_deload': w.isDeload,
        },
    ];

/// The `runio.runner_profiles` row — the documented home of the current
/// profile, kept in step with the plan.
///
/// Additive columns only: the goal and the event date belong to the plan, not
/// to the profile, because a runner has one profile and many plans.
Map<String, dynamic> profileRow(StoredPlan plan, String userId, DateTime now) {
  final p = plan.profile;
  return <String, dynamic>{
    'user_id': userId,
    'current_weekly_m': p.currentWeeklyMeters,
    'longest_run_m': p.longestRecentMeters,
    'days_per_week': p.daysPerWeek,
    'strength_days_per_week': p.strengthDaysPerWeek,
    'available_days': p.availableWeekdays.toList()..sort(),
    'time_trial_distance_m': p.timeTrialDistanceMeters,
    'time_trial_seconds': p.timeTrialDuration?.inSeconds,
    'injury_notes': p.injuryNotes,
    'updated_at': now.toUtc().toIso8601String(),
  };
}

/// The `runio.plan_sessions` rows for one week. Training days only — a rest day
/// is the absence of a row, not a row saying "rest".
List<Map<String, dynamic>> sessionRows(
  StoredPlan plan,
  TrainingWeek week,
  String userId,
) => <Map<String, dynamic>>[
  for (final s in week.runs)
    <String, dynamic>{
      'id': sessionId(plan.id, week.skeletonIndex, s.weekday),
      'plan_id': plan.id,
      'user_id': userId,
      'week_number': week.skeletonIndex,
      'weekday': s.weekday,
      'scheduled_date': isoDate(
        plan.dateFor(weekIndex: week.skeletonIndex, weekday: s.weekday),
      ),
      'kind': sessionKindToWire(s.kind),
      'target_distance_m': s.distanceMeters,
      // What the runner calls it. Dropped on the way up as well as locally, so
      // a restored parkrun came back as "Easy" on a new phone even once the
      // local column existed.
      'label': s.label,
      // Written as null rather than omitted when there are none, for
      // [planRow]'s reason: an omitted key would leave the steps of whatever
      // session was on this day before.
      'structure_json': stepsToJson(s.steps),
      'provisional': week.provisional,
    },
];

/// The local row for a `run.plan_sessions` row that has come back down: the
/// other half of [sessionRows].
///
/// `structure_json` is copied across unread. `DriftPlanStore` checks the steps
/// when the week is loaded, and derives them again if they are no use.
PlanSessionsCompanion sessionFromBackup(Map<String, dynamic> s) =>
    PlanSessionsCompanion.insert(
      planId: s['plan_id'] as String,
      weekNumber: (s['week_number'] as num).toInt(),
      weekday: (s['weekday'] as num).toInt(),
      scheduledDate: DateTime.parse(s['scheduled_date'] as String),
      kind: s['kind'] as String,
      targetDistanceM: s['target_distance_m'] == null
          ? const Value.absent()
          : Value((s['target_distance_m'] as num).toDouble()),
      targetPaceSPerKm: Value((s['target_pace_s_per_km'] as num?)?.toDouble()),
      // Null on every row written before 2.0.0, and read back as no steps.
      structureJson: Value(
        s['structure_json'] == null ? null : jsonEncode(s['structure_json']),
      ),
      rationale: Value(s['rationale'] as String?),
      // What the runner calls it. Absent on rows written before the column
      // existed, which read back as the bare kind exactly as they always did.
      label: Value(s['label'] as String?),
      status: Value(s['status'] as String? ?? 'planned'),
      provisional: Value(s['provisional'] as bool? ?? false),
      runId: Value(s['run_id'] as String?),
    );

/// Whether the server's copy of a row says what [ours] does.
///
/// Only the columns the phone writes are looked at, and `updated_at` is not one
/// that says anything. A Postgres `real` keeps about seven figures, so two
/// numbers that round to the same one are the same.
bool sameRow(Map<String, dynamic> ours, Map<String, dynamic>? theirs) =>
    theirs != null &&
    ours.entries.every(
      (e) => e.key == 'updated_at' || _same(e.value, theirs[e.key]),
    );

bool _same(Object? a, Object? b) => switch ((a, b)) {
  (final num a, final num b) => a == b || _asReal(a) == _asReal(b),
  (final List<dynamic> a, final List<dynamic> b) =>
    a.length == b.length &&
        <int>[
          for (var i = 0; i < a.length; i++) i,
        ].every((i) => _same(a[i], b[i])),
  // `jsonb` keeps its keys in an order of its own.
  (final Map<dynamic, dynamic> a, final Map<dynamic, dynamic> b) =>
    a.length == b.length &&
        a.keys.every((k) => b.containsKey(k) && _same(a[k], b[k])),
  _ => a == b,
};

double _asReal(num n) => Float32List.fromList(<double>[n.toDouble()]).first;

/// Deterministic ids, so a re-push updates the same row instead of duplicating
/// it. The local store's key is `(plan, week, weekday)`; Postgres wants a
/// single-column primary key, so it is composed from the same three parts.
String weekId(String planId, int weekNumber) => '$planId-w$weekNumber';

String sessionId(String planId, int weekNumber, int weekday) =>
    '$planId-w$weekNumber-d$weekday';

String isoDate(DateTime d) => d.toIso8601String().split('T').first;
