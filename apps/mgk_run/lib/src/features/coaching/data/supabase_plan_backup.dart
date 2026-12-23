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

  /// **What this phone has changed, and what the server has no row for.**
  ///
  /// Nothing else, whatever it says. A week or a mark that differs and was not
  /// changed here was changed on another phone, or this one has only just
  /// worked it out again, and sending it would undo what the runner did there.
  ///
  /// Two rules for what was changed on both. A plan is left alone while a newer
  /// one is current ([_isNewer]). A mark is left alone when the server's was
  /// made later: `status_at` is when the runner said so, on whichever phone. A
  /// week carries no such time, so the last to arrive is kept.
  ///
  /// **Only the current plan.** It is the only one a restore reads.
  ///
  /// In the order they refer to each other, so one cut off part way is finished
  /// by the next.
  @override
  Future<void> catchUp(
    Future<PlanOnPhone?> Function() onPhone, {
    required bool Function() wanted,
    required Future<void> Function(Unsent change) sent,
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
      String columns,
      String column,
      String value, {
      String order = 'id',
    }) => send(
      () => fetchAllPages(
        (f, t) => _run
            .from(table)
            .select(columns)
            .eq(column, value)
            .order(order)
            .range(f, t),
      ),
    );

    Future<void> upsert(
      String table,
      List<Map<String, dynamic>> rows, {
      bool ignoreDuplicates = false,
    }) async {
      if (rows.isEmpty) return;
      await send(
        () => _run.from(table).upsert(rows, ignoreDuplicates: ignoreDuplicates),
      );
    }

    final plans = await held('plans', 'id, status', 'user_id', userId);
    final others = <String>[
      for (final row in plans)
        if (row['status'] == 'active' && row['id'] != plan.id)
          row['id'] as String,
    ];
    if (others.any((id) => _isNewer(id, phone))) return;

    final known = plans.any((row) => row['id'] == plan.id);
    const none = <Map<String, dynamic>>[];
    final [
      weeksThere,
      sessionsThere,
      profiles,
    ] = await Future.wait(<Future<List<Map<String, dynamic>>>>[
      // A plan that is not there has nothing under it.
      known ? held('plan_weeks', 'id', 'plan_id', plan.id) : Future.value(none),
      known
          ? held(
              'plan_sessions',
              'id, week_number, status_at',
              'plan_id',
              plan.id,
            )
          : Future.value(none),
      held('runner_profiles', 'user_id', 'user_id', userId, order: 'user_id'),
    ]);

    final changed = phone.unsent.where((u) => u.what == UnsentKind.plan);
    final all = changed.isNotEmpty;
    // Retired for a plan that never arrived, by a phone that stopped in between.
    // A restore reads the current plan and no other, so there has to be one.
    final noneCurrent = !plans.any((row) => row['status'] == 'active');
    if (all || !known || noneCurrent) {
      if (others.isNotEmpty) await send(() => _retireOthers(plan, userId));
      await upsert('plans', <Map<String, dynamic>>[planRow(plan, userId)]);
    }
    final heldWeeks = <Object?>{for (final row in weeksThere) row['id']};
    await upsert('plan_weeks', <Map<String, dynamic>>[
      for (final row in weekRows(plan, userId))
        if (all || !heldWeeks.contains(row['id'])) row,
    ]);
    if (all || profiles.isEmpty) {
      await upsert('runner_profiles', <Map<String, dynamic>>[
        profileRow(plan, userId, DateTime.now()),
      ]);
    }
    for (final change in changed) {
      await sent(change);
    }

    final marks = _byId(plan, phone.marks);
    Map<String, dynamic> marked(Map<String, dynamic> row) =>
        _marked(row, marks);

    final there = <Object?, Map<String, dynamic>>{
      for (final row in sessionsThere) row['id']: row,
    };
    final numbersThere = <Object?>{
      for (final row in sessionsThere) row['week_number'],
    };
    final rows = <int, List<Map<String, dynamic>>>{
      for (final week in phone.weeks)
        week.skeletonIndex: sessionRows(plan, week, userId),
    };

    // The weeks the server has nothing of, with what became of each run. Never
    // over a row: another phone may have put one there since the read.
    await upsert('plan_sessions', <Map<String, dynamic>>[
      for (final MapEntry(key: number, value: week) in rows.entries)
        if (!numbersThere.contains(number)) ...week.map(marked),
    ], ignoreDuplicates: true);

    for (final change in phone.unsent) {
      if (change.what == UnsentKind.plan) continue;
      final week = rows[change.week] ?? none;
      if (numbersThere.contains(change.week)) {
        if (change.what == UnsentKind.week) {
          // Without a word about marks where there may be one, as [pushWeek].
          await upsert('plan_sessions', <Map<String, dynamic>>[
            for (final row in week)
              if (there.containsKey(row['id'])) row,
          ]);
          await upsert('plan_sessions', <Map<String, dynamic>>[
            for (final row in week)
              if (!there.containsKey(row['id'])) marked(row),
          ]);
        } else {
          final id = sessionId(plan.id, change.week, change.weekday);
          final theirs = there[id];
          final at = DateTime.tryParse('${theirs?['status_at']}');
          if (theirs == null) {
            // A day the server's week does not have. The runner said something
            // of it, so it goes up whole.
            await upsert('plan_sessions', <Map<String, dynamic>>[
              for (final row in week)
                if (row['id'] == id) marked(row),
            ]);
          } else if (marks[id] case final SessionMark mark
              when at == null || !at.isAfter(change.at)) {
            await send(() => _mark(id, userId, mark.status, mark.at));
          }
        }
      }
      await sent(change);
    }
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

  static const SessionStatus _none = SessionStatus.planned;

  static int? _madeAt(String planId) =>
      int.tryParse(planId.replaceFirst('plan-', ''));

  Future<List<Map<String, dynamic>>> _mark(
    String id,
    String userId,
    SessionStatus status,
    DateTime? at,
  ) => _run
      .from('plan_sessions')
      .update(<String, dynamic>{
        'status': sessionStatusToWire(status),
        'status_at': at?.toUtc().toIso8601String(),
      })
      .eq('user_id', userId)
      .eq('id', id)
      .select('id');

  static Map<String, SessionMark> _byId(
    StoredPlan plan,
    List<SessionMark> marks,
  ) => <String, SessionMark>{
    for (final mark in marks) sessionId(plan.id, mark.week, mark.weekday): mark,
  };

  /// A session's row with what became of it, for one the server does not have.
  static Map<String, dynamic> _marked(
    Map<String, dynamic> row,
    Map<String, SessionMark> marks,
  ) {
    final mark = marks[row['id']];
    return <String, dynamic>{
      ...row,
      'status': sessionStatusToWire(mark?.status ?? SessionStatus.planned),
      'status_at': mark?.at?.toUtc().toIso8601String(),
    };
  }

  @override
  Future<void> pushWeek(
    StoredPlan plan,
    TrainingWeek week, {
    List<SessionMark> marks = const <SessionMark>[],
    bool onlyIfMissing = false,
  }) async {
    final upload = _begin();
    final rows = sessionRows(plan, week, upload.account);
    if (rows.isEmpty) return;
    if (onlyIfMissing) {
      final there = await upload.send(
        () => _run
            .from('plan_sessions')
            .select('id')
            .eq('plan_id', plan.id)
            .eq('week_number', week.skeletonIndex)
            .limit(1),
      );
      if (there.isNotEmpty) return;
    }
    // The marks first, on the rows that are not there. Once the week is on the
    // server nothing looks for its marks again.
    final byId = _byId(plan, marks);
    if (onlyIfMissing ||
        rows.any((r) => (byId[r['id']]?.status ?? _none) != _none)) {
      await upload.send(
        () => _run.from('plan_sessions').upsert(<Map<String, dynamic>>[
          for (final row in rows) _marked(row, byId),
        ], ignoreDuplicates: true),
      );
    }
    if (onlyIfMissing) return;
    // Upsert rather than delete-and-insert: a status already recorded against a
    // session must not be lost, and these columns are left untouched.
    await upload.send(() => _run.from('plan_sessions').upsert(rows));
  }

  @override
  Future<void> pushStatus({
    required StoredPlan plan,
    required int weekIndex,
    required int weekday,
    required SessionStatus status,
    required DateTime? at,
  }) async {
    final upload = _begin();
    final marked = await upload.send(
      () => _mark(
        sessionId(plan.id, weekIndex, weekday),
        upload.account,
        status,
        at,
      ),
    );
    // An update of a row that is not there is not an error to the server.
    if (marked.isEmpty) throw StateError('the session is not there to mark');
  }
}
