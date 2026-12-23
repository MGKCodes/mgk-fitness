import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/paged_select.dart';
import '../../../core/supabase/uploads.dart';
import '../domain/session_status.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import 'plan_backup_rows.dart';
import 'plan_mappers.dart';
import 'plan_store.dart';

/// Mirrors the plan to the shared Supabase platform (the `run` schema) so it
/// survives losing the phone.
///
/// This is a **backup, not the source of truth** (CLAUDE.md rule 1). It is
/// never on a read path: [PlanRepository] calls it after the local write has
/// already committed, and treats any failure as a no-op. The one thing it reads
/// is what the server holds, to send what is missing ([catchUp]).
///
/// RLS scopes every table to `auth.uid()`, so no query here filters by user —
/// but the rows still carry `user_id` because the policies check it on write.
///
/// The rows themselves live in `plan_backup_rows.dart` as pure functions, so
/// the column set is something a test can hold up against the schema. It was
/// inline here while two column bugs kept every push failing silently for a
/// year; see that file.
class SupabasePlanBackup implements PlanBackup {
  SupabasePlanBackup({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  SupabaseQuerySchema get _run => _client.schema('run');

  Upload _begin() =>
      Uploads.of(_client).begin() ??
      (throw StateError('cannot back up a plan while signed out'));

  @override
  Future<void> pushPlan(StoredPlan plan) async {
    final upload = _begin();
    final userId = upload.account;

    await upload.send(() => _retireOthers(plan, userId));

    await upload.send(() => _run.from('plans').upsert(planRow(plan, userId)));
    await upload.send(
      () => _run.from('plan_weeks').upsert(weekRows(plan, userId)),
    );
    // Kept in step with the plan, and last: it is the least important of the
    // three, and it was the one whose unknown column used to take the other two
    // down with it.
    await upload.send(
      () => _run
          .from('runner_profiles')
          .upsert(profileRow(plan, userId, DateTime.now())),
    );
  }

  /// Only one plan per runner may be active (enforced by a partial unique
  /// index), so the previous one is retired before a new one goes in.
  Future<void> _retireOthers(StoredPlan plan, String userId) => _run
      .from('plans')
      .update(<String, dynamic>{'status': 'superseded'})
      .eq('user_id', userId)
      .eq('status', 'active')
      .neq('id', plan.id);

  /// **What differs goes up, by what it says and not by when it was written.**
  /// The server stamps `updated_at` itself and the phone keeps no time of its
  /// own for a plan or a week, so nothing in the rows can say which copy is the
  /// newer. The phone's is the one that counts, so the phone's is sent. Two
  /// things do carry a time, and are read by it: which plan is current
  /// ([_isNewer]), and what became of a session ([_mark]).
  ///
  /// **Only the current plan.** It is the only one a restore reads.
  ///
  /// In the order of [pushPlan], with the sessions after the plan they refer
  /// to, so one cut off part way is finished by the next.
  @override
  Future<void> catchUp(
    Future<PlanOnPhone?> Function() onPhone, {
    required bool Function() wanted,
  }) async {
    final upload = _begin();
    final phone = await onPhone();
    if (phone == null) return;
    final plan = phone.plan;
    final userId = upload.account;

    Future<T> send<T>(Future<T> Function() request) {
      if (!wanted()) throw const UploadNotWanted();
      return upload.send(request);
    }

    Future<List<Map<String, dynamic>>> held(
      String table,
      String column,
      String value,
      String order,
    ) => send(
      () => fetchAllPages(
        (f, t) => _run
            .from(table)
            .select()
            .eq(column, value)
            .order(order)
            .range(f, t),
      ),
    );

    final plans = await held('plans', 'user_id', userId, 'id');
    final others = <String>[
      for (final row in plans)
        if (row['status'] == 'active' && row['id'] != plan.id)
          row['id'] as String,
    ];
    if (others.any((id) => _isNewer(id, phone))) return;

    final known = plans.any((row) => row['id'] == plan.id);
    final [weeks, sessions, profiles] = await Future.wait(
      <Future<List<Map<String, dynamic>>>>[
        // A plan that is not there has nothing under it.
        if (known) ...<Future<List<Map<String, dynamic>>>>[
          held('plan_weeks', 'plan_id', plan.id, 'id'),
          held('plan_sessions', 'plan_id', plan.id, 'id'),
        ] else ...<Future<List<Map<String, dynamic>>>>[
          Future.value(const <Map<String, dynamic>>[]),
          Future.value(const <Map<String, dynamic>>[]),
        ],
        held('runner_profiles', 'user_id', userId, 'user_id'),
      ],
    );

    if (others.isNotEmpty) await send(() => _retireOthers(plan, userId));
    Future<void> sendMissing(
      String table,
      List<Map<String, dynamic>> ours,
      List<Map<String, dynamic>> theirs,
    ) async {
      final rows = _differing(ours, theirs);
      if (rows.isEmpty) return;
      await send(() => _run.from(table).upsert(rows));
    }

    await sendMissing('plans', <Map<String, dynamic>>[
      planRow(plan, userId),
    ], plans);
    await sendMissing('plan_weeks', weekRows(plan, userId), weeks);
    await sendMissing(
      'plan_sessions',
      _markedRows(phone, userId, sessions),
      sessions,
    );
    await sendMissing('runner_profiles', <Map<String, dynamic>>[
      profileRow(plan, userId, DateTime.now()),
    ], profiles);
  }

  /// Whether the active plan [other] was made after the phone's, on another
  /// phone. The runner has moved on to it, so it is left alone.
  ///
  /// One the phone had first is older. Otherwise the id says when each was
  /// made, and if either does not, the phone's is the one that counts.
  static bool _isNewer(String other, PlanOnPhone phone) {
    if (phone.earlier.contains(other)) return false;
    final theirs = _madeAt(other);
    final ours = _madeAt(phone.plan.id);
    return theirs != null && ours != null && theirs > ours;
  }

  static int? _madeAt(String planId) =>
      int.tryParse(planId.replaceFirst('plan-', ''));

  /// [sessionRows] for every week on the phone, with what became of each.
  static List<Map<String, dynamic>> _markedRows(
    PlanOnPhone phone,
    String userId,
    List<Map<String, dynamic>> server,
  ) {
    final there = <Object?, Map<String, dynamic>>{
      for (final row in server) row['id']: row,
    };
    final marks = <String, SessionMark>{
      for (final mark in phone.marks)
        sessionId(phone.plan.id, mark.week, mark.weekday): mark,
    };
    return <Map<String, dynamic>>[
      for (final week in phone.weeks)
        for (final row in sessionRows(phone.plan, week, userId))
          <String, dynamic>{
            ...row,
            ..._mark(marks[row['id']], there[row['id']]),
          },
    ];
  }

  /// What became of a session: the phone's word for it, unless the server's
  /// says the same or was given after it.
  ///
  /// The server's time is when the mark went up, which can be a wait after it
  /// was made (`planPushTimeout`), so only one a minute later counts as later.
  static Map<String, dynamic> _mark(
    SessionMark? ours,
    Map<String, dynamic>? there,
  ) {
    final status = sessionStatusToWire(ours?.status ?? SessionStatus.planned);
    final at = ours?.at;
    final theirs = DateTime.tryParse('${there?['status_at']}');
    final later =
        at != null &&
        theirs != null &&
        theirs.isAfter(at.add(const Duration(minutes: 1)));
    return there != null && (ours == null || later || there['status'] == status)
        ? <String, dynamic>{
            'status': there['status'],
            'status_at': there['status_at'],
          }
        : <String, dynamic>{
            'status': status,
            'status_at': at?.toUtc().toIso8601String(),
          };
  }

  /// The rows of [ours] that [theirs] has no copy of, or a different one. A
  /// profile has no id: there is one of them.
  static List<Map<String, dynamic>> _differing(
    List<Map<String, dynamic>> ours,
    List<Map<String, dynamic>> theirs,
  ) {
    final there = <Object?, Map<String, dynamic>>{
      for (final row in theirs) row['id']: row,
    };
    return <Map<String, dynamic>>[
      for (final row in ours)
        if (!sameRow(row, there[row['id']])) row,
    ];
  }

  @override
  Future<void> pushWeek(StoredPlan plan, TrainingWeek week) async {
    final upload = _begin();
    final rows = sessionRows(plan, week, upload.account);
    if (rows.isEmpty) return;
    // Upsert rather than delete-and-insert: a status already recorded against a
    // session must not be lost, and these columns are left untouched.
    await upload.send(() => _run.from('plan_sessions').upsert(rows));
  }

  @override
  Future<void> pushStatus({
    required StoredPlan plan,
    required int weekIndex,
    required int weekday,
    required DateTime date,
    required SessionStatus status,
  }) async {
    final upload = _begin();
    await upload.send(
      () => _run
          .from('plan_sessions')
          .update(<String, dynamic>{
            'status': sessionStatusToWire(status),
            'status_at': status == SessionStatus.planned
                ? null
                : DateTime.now().toUtc().toIso8601String(),
          })
          .eq('user_id', upload.account)
          .eq('id', sessionId(plan.id, weekIndex, weekday)),
    );
  }
}
