import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/coach_planner.dart';
import '../domain/plan_intake.dart';
import '../domain/standing_plan.dart';
import '../domain/standing_plan_store.dart';

/// The standing plan, in `lift.plans` and `lift.plan_slots`.
///
/// Two tables, both scoped by RLS to the caller — `own_plans` and
/// `own_plan_slots` — so nothing here filters by user for safety. A plan is
/// written by `lift.replace_plan`, which runs as the caller and takes
/// `user_id` from the session rather than from anything sent.
class SupabaseStandingPlanStore implements StandingPlanStore {
  SupabaseStandingPlanStore(this._client);

  final SupabaseClient _client;

  SupabaseQuerySchema get _lift => _client.schema('lift');

  @override
  Future<StandingPlan?> active() async {
    // Signed out has no plan. Asking anyway is a 401 that reads as "no
    // signal", and the cached store answers that with the last plan on the
    // phone, which may be somebody else's.
    if (_client.auth.currentUser == null) return null;
    try {
      final rows = await _activeRow();
      if (rows.isEmpty) return null;

      final plan = rows.first;
      final slots = await _lift
          .from('plan_slots')
          // Not `sessions_at_same_top`, `last_top_kg` or `last_top_reps`: a
          // slot's history is read off the log on the phone (`SlotHistory`,
          // #4), and those columns are left unread and unwritten.
          .select('id, day, sort_order, role, movement, is_main, sets, reps')
          .eq('plan_id', plan['id'] as String)
          // The unique index is (plan_id, day, sort_order), so this is the
          // order the plan was written in rather than whatever the planner
          // happened to return.
          .order('day')
          .order('sort_order');

      return _hydrate(plan, slots);
    } on PlanException {
      rethrow;
    } on Object {
      throw const PlanException(PlanFailure.unavailable);
    }
  }

  static const String _columns =
      'id, split, day_order, rationale, available_weekdays, started_at';

  /// The active plan's row, with the workout behind each day.
  ///
  /// `day_workouts` arrives with the migration that makes a day a saved
  /// workout. A build that meets a database without it must still load the
  /// plan, so an unknown column (42703) is asked for again without it: every
  /// day then reads its own slots, as it did before.
  Future<List<Map<String, dynamic>>> _activeRow() async {
    try {
      return await _lift
          .from('plans')
          .select('$_columns, day_workouts')
          .eq('status', 'active')
          .limit(1);
    } on PostgrestException catch (e) {
      if (e.code != '42703') rethrow;
      return _lift
          .from('plans')
          .select(_columns)
          .eq('status', 'active')
          .limit(1);
    }
  }

  /// The server's one answer. Nothing is saved here; the app reads through
  /// `CachedStandingPlanStore`, which is what has a copy to show first.
  @override
  Stream<PlanRead> watch() async* {
    try {
      final plan = await active();
      yield PlanRead(
        plan,
        freshness: PlanFreshness.checked,
        checkedAt: DateTime.now(),
      );
    } on PlanException {
      yield const PlanRead(null, freshness: PlanFreshness.unreachable);
    }
  }

  @override
  Future<StandingPlan> replace(StandingPlan plan, {PlanIntake? intake}) async {
    if (_client.auth.currentUser == null) {
      throw const PlanException(PlanFailure.signedOut);
    }

    // **One call, one transaction** (`lift.replace_plan`, 20261007201224).
    //
    // This was three requests: supersede the live plan, insert the new one,
    // insert its slots. When the slots failed -- which they did, every time,
    // for seven weeks, on columns the database did not have -- the lifter was
    // left with a live plan holding nothing and their old one superseded. The
    // function supersedes, inserts and writes every slot, or does none of it.
    // `user_id` is the caller's, set by the function; RLS still applies.
    final rows = <Map<String, Object?>>[
      for (final day in plan.slots.entries)
        for (final (i, s) in day.value.indexed)
          <String, Object?>{
            'id': s.id,
            'day': day.key,
            'sort_order': i,
            'role': s.role,
            'movement': s.movement,
            'is_main': s.isMain,
            'sets': s.sets,
            // A day that is a saved workout may name no rep target, and the
            // table refuses a zero. Left out, the function writes its default
            // of ten: a number only a build from before this reads, since
            // this one reads the day from the workout.
            if (s.reps > 0) 'reps': s.reps,
            // No history: the function writes its defaults, 0 and null, and
            // nothing reads them back (#4).
          },
    ];

    try {
      await _lift.rpc(
        'replace_plan',
        params: <String, Object?>{
          'plan': <String, Object?>{
            'id': plan.id,
            'split': plan.name,
            'day_order': plan.dayOrder,
            // The saved workout behind each day, in the same order. A
            // `replace_plan` from before the column ignores the key.
            'day_workouts': <String?>[
              for (var i = 0; i < plan.dayOrder.length; i++) plan.workoutAt(i),
            ],
            'rationale': plan.rationale,
            'days_per_week': plan.weekdays.length,
            'available_weekdays': plan.weekdays,
            'started_at': (plan.startedAt ?? DateTime.now())
                .toIso8601String()
                .split('T')
                .first,
            // What they told the coach, kept with the plan it produced.
            if (intake != null) ...<String, Object?>{
              'goal': intake.goal,
              'equipment': intake.equipment,
              'injury_notes': intake.injuryNotes,
              'intake': intake.toJson(),
            },
          },
          'slots': rows,
        },
      );
      return plan;
    } on Object catch (e) {
      throw PlanException(_writeFailure(e));
    }
  }

  /// A refusal from the database, an expired session, or no answer at all.
  ///
  /// **Kept apart on purpose.** All three used to read "Could not reach your
  /// coach", which is how a schema fault spent seven weeks looking like bad
  /// signal: nobody checks a column when the app says check your connection.
  static PlanFailure _writeFailure(Object e) => switch (e) {
    PlanException(:final failure) => failure,
    // A session that has run out, or a caller the function does not know.
    PostgrestException(:final code)
        when code == '42501' || code == 'PGRST301' || code == 'PGRST302' =>
      PlanFailure.signedOut,
    PostgrestException() => PlanFailure.notSaved,
    _ => PlanFailure.unavailable,
  };

  StandingPlan _hydrate(
    Map<String, Object?> plan,
    List<Map<String, Object?>> slots,
  ) {
    final byDay = <String, List<MovementSlot>>{};
    for (final r in slots) {
      final day = r['day'] as String? ?? '';
      if (day.isEmpty) continue;
      (byDay[day] ??= <MovementSlot>[]).add(
        MovementSlot(
          id: r['id'] as String,
          role: r['role'] as String? ?? '',
          movement: r['movement'] as String? ?? '',
          isMain: r['is_main'] as bool? ?? false,
          // Falling back rather than throwing: a row written before the
          // columns existed is a plan that still renders, and the next save
          // corrects it.
          sets: (r['sets'] as num?)?.toInt() ?? 3,
          reps: (r['reps'] as num?)?.toInt() ?? 10,
        ),
      );
    }

    return StandingPlan(
      id: plan['id'] as String,
      name: plan['split'] as String? ?? 'Your plan',
      dayOrder: <String>[
        for (final d in (plan['day_order'] as List?) ?? const [])
          if (d is String) d,
      ],
      rationale: plan['rationale'] as String?,
      weekdays: <int>[
        for (final d in (plan['available_weekdays'] as List?) ?? const [])
          if (d is num) d.toInt(),
      ],
      workoutIds: <String?>[
        for (final id in (plan['day_workouts'] as List?) ?? const <Object?>[])
          id is String && id.isNotEmpty ? id : null,
      ],
      startedAt: DateTime.tryParse(plan['started_at'] as String? ?? ''),
      slots: byDay,
    );
  }
}
