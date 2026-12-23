import 'package:drift/drift.dart' show Value;

import '../../../core/database/app_database.dart';
import '../../../core/database/tables.dart';
import '../domain/pace_model.dart';
import '../domain/plan_builder.dart' show markBaseWeeks;
import '../domain/plan_history.dart';
import '../domain/plan_shape.dart';
import '../domain/plan_validator.dart';
import '../domain/race_day.dart';
import '../domain/runner_profile.dart';
import '../domain/session_status.dart';
import '../domain/session_steps.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import '../domain/week_progress.dart' show WeekAsRun;
import 'plan_mappers.dart';
import 'plan_store.dart';
import 'session_step_json.dart';

/// The production [PlanStore]: the plan lives in the on-device database, which
/// is the source of truth (CLAUDE.md rule 1). Every read here is local — the
/// plan tab works in airplane mode, on a plane, in a tunnel.
///
/// Decoding is **strict**. A row that cannot be mapped back to a domain object
/// (an unknown phase, a week with no skeleton) raises [PlanStoreException]
/// rather than being skipped, so a schema mismatch surfaces instead of quietly
/// truncating someone's training block.
class DriftPlanStore implements PlanStore {
  DriftPlanStore(this._db, {DateTime Function() now = DateTime.now})
    : _now = now;

  final AppDatabase _db;

  /// Only says which time round a repeating week is (see [_daysRun]).
  final DateTime Function() _now;

  @override
  Future<StoredPlan?> loadActivePlan() async {
    final row = await _db.activePlan();
    if (row == null) return null;

    final weekRows = await _db.weeksForPlan(row.id);
    if (weekRows.isEmpty) {
      throw PlanStoreException(
        'plan ${row.id} has no skeleton weeks stored — refusing to present a '
        'plan with no arc',
      );
    }

    final profile = _profileFrom(row);
    return StoredPlan(
      id: row.id,
      profile: profile,
      skeleton: PlanSkeleton(
        weeks: markBaseWeeks(<SkeletonWeek>[
          for (final w in weekRows) _skeletonWeekFrom(w, row.id),
        ], profile),
      ),
      startDate: storedDay(row.startDate),
    );
  }

  /// Every plan, oldest first, with each one's end derived from the next one's
  /// start.
  ///
  /// The derivation is the reason this reads the whole list at once: a plan
  /// stopped being active at the moment the plan after it was created, so no
  /// single row knows when it ended. Storing a `supersededAt` would have been a
  /// second copy of a fact the ordering already carries, and the two would
  /// eventually disagree.
  ///
  /// Unlike [loadActivePlan] this does not load skeletons and does not throw on
  /// a plan with no weeks. A history entry only needs the week *count*, which is
  /// on the row — and a plan too broken to open is still a plan the runner had,
  /// so refusing to list it would hide their own past from them.
  @override
  Future<List<PlanRecord>> loadHistory() async {
    final rows = await _db.allPlans();
    return <PlanRecord>[
      for (var i = 0; i < rows.length; i++)
        PlanRecord(
          id: rows[i].id,
          startDate: storedDay(rows[i].startDate),
          weeks: rows[i].weeks,
          isActive: rows[i].status == planStatusActive,
          goalDistanceMeters: rows[i].goalDistanceM,
          eventDate: _raceDay(rows[i]),
          // The next plan's creation is this plan's end. Null for the last row,
          // which is either the current plan or the newest a history has.
          endedAt: i + 1 < rows.length ? rows[i + 1].createdAt : null,
          // Read rather than derived, and only where it was written. A plan
          // stored before ADR-0027 has no ending recorded, so `closure` is
          // null and [PlanRecord.outcome] falls back to reading the dates
          // against each other exactly as it always did.
          closure: planClosureFromWire(rows[i].status),
          finishedAt: rows[i].finishedAt,
          raceTime: rows[i].raceTimeS == null
              ? null
              : Duration(seconds: rows[i].raceTimeS!),
        ),
    ];
  }

  @override
  Future<void> closePlan(
    StoredPlan plan, {
    required PlanClosure closure,
    Duration? raceTime,
  }) async {
    final changed = await _db.closePlan(
      planId: plan.id,
      status: planClosureToWire(closure),
      finishedAt: DateTime.now(),
      // A time can only belong to a race that happened. Enforced here as well
      // as at the call site because this is the last place the two can be held
      // apart before they are indistinguishable on disk.
      raceTime: closure == PlanClosure.raced ? raceTime : null,
    );
    if (changed == 0) {
      throw PlanStoreException(
        'plan ${plan.id} is not on this device — refusing to report it closed',
      );
    }
  }

  @override
  Future<void> savePlan(StoredPlan plan) async {
    final p = plan.profile;
    await _db.savePlan(
      plan: PlansCompanion.insert(
        id: plan.id,
        goalDistanceM: Value(p.goalDistanceMeters),
        // Midnight, which is what [storedDay] reads a day back from.
        eventDate: Value(p.eventDate == null ? null : _dateOnly(p.eventDate!)),
        startDate: _dateOnly(plan.startDate),
        weeks: plan.skeleton.weeks.length,
        currentWeeklyM: p.currentWeeklyMeters,
        longestRecentM: p.longestRecentMeters,
        daysPerWeek: p.daysPerWeek,
        strengthDaysPerWeek: Value(p.strengthDaysPerWeek),
        commitments: Value(encodeCommitments(p.commitments)),
        availableWeekdays: _weekdaysToCsv(p.availableWeekdays),
        timeTrialDistanceM: Value(p.timeTrialDistanceMeters),
        timeTrialSeconds: Value(p.timeTrialDuration?.inSeconds),
        injuryNotes: Value(p.injuryNotes),
      ),
      weeks: <PlanWeeksCompanion>[
        for (final w in plan.skeleton.weeks)
          PlanWeeksCompanion.insert(
            planId: plan.id,
            weekNumber: w.index,
            phase: phaseToWire(w.phase),
            targetVolumeM: w.volumeMeters,
            longRunM: w.longRunMeters,
            isDeload: Value(w.isDeload),
          ),
      ],
    );
  }

  @override
  Future<TrainingWeek?> loadWeek(StoredPlan plan, int weekNumber) async {
    final rows = await _db.sessionsForWeek(plan.id, weekNumber);
    if (rows.isEmpty) return null;
    // Only a week written before 2.0.0 has runs with no steps, so only that
    // one costs a look at the log.
    final daysRun =
        rows.any((r) => r.structureJson == null && r.kind != _strength)
        ? await _daysRun(plan, weekNumber)
        : const <int>{};
    final sessions = <PlanSessionRow, PlannedSession>{
      for (final row in rows) row: _sessionFrom(row, plan, daysRun),
    };
    await _keepNewSteps(sessions);
    return TrainingWeek(
      skeletonIndex: weekNumber,
      // Day by day, a day's run before its strength, which is the order the
      // builder writes a shared day in.
      sessions: <PlannedSession>[
        for (final MapEntry(key: row, value: session)
            in sessions.entries) ...<PlannedSession>[
          session,
          if (row.withStrength && row.kind != _strength)
            PlannedSession(weekday: row.weekday, kind: SessionKind.strength),
        ],
      ],
      // Provisional is a property of the whole week; every row of a week carries
      // the same flag, so the first is authoritative.
      provisional: rows.first.provisional,
    );
  }

  @override
  Future<void> saveWeek(
    StoredPlan plan,
    TrainingWeek week, {
    bool built = false,
  }) => _db.transaction(() async {
    // A phone erased while the week was being written has no plan to put it in.
    if (!await _db.hasPlan(plan.id)) {
      throw PlanStoreException('plan ${plan.id} is not on this device');
    }
    final runDays = <int>{for (final s in week.runs) s.weekday};
    final strengthDays = <int>{for (final s in week.support) s.weekday};
    await _db.replaceWeekSessions(
      planId: plan.id,
      weekNumber: week.skeletonIndex,
      changed: !built,
      sessions: <PlanSessionsCompanion>[
        // Only days with something on them become rows — a rest day is the
        // absence of one. **Strength days included.** This wrote `week.runs`
        // and nothing else, so a strength day survived exactly as long as the
        // week stayed in memory and read back as rest from disk.
        for (final s in week.runs)
          PlanSessionsCompanion.insert(
            planId: plan.id,
            weekNumber: week.skeletonIndex,
            weekday: s.weekday,
            scheduledDate: plan.dateFor(
              weekIndex: week.skeletonIndex,
              weekday: s.weekday,
            ),
            kind: sessionKindToWire(s.kind),
            targetDistanceM: Value(s.distanceMeters),
            label: Value(s.label),
            structureJson: Value(encodeSteps(s.steps)),
            withStrength: Value(strengthDays.contains(s.weekday)),
            provisional: Value(week.provisional),
          ),
        for (final day in strengthDays.difference(runDays).toList()..sort())
          PlanSessionsCompanion.insert(
            planId: plan.id,
            weekNumber: week.skeletonIndex,
            weekday: day,
            scheduledDate: plan.dateFor(
              weekIndex: week.skeletonIndex,
              weekday: day,
            ),
            kind: _strength,
            targetDistanceM: const Value(0),
            provisional: Value(week.provisional),
          ),
      ],
    );
  });

  /// The wire name of a strength-only row.
  static final String _strength = sessionKindToWire(SessionKind.strength);

  /// The session row [date] falls on, addressed by the slot the date resolves to
  /// rather than by the stored `scheduledDate`.
  ///
  /// The two agree for a plan that goes somewhere: its weeks happen once, so a
  /// date and a slot name the same session. They part company for a rhythm,
  /// whose single slot recurs every cycle while `scheduledDate` keeps the one
  /// occurrence that was materialised first — so a parkrun runner's "mark done"
  /// looked up July, found a row dated May, and silently did nothing
  /// ([StoredPlan.dateFor]).
  ///
  /// A strength-only row is not a session to mark: statuses belong to runs,
  /// the way [InMemoryPlanStore] answers them off `runOn`.
  Future<PlanSessionRow?> _rowOn(StoredPlan plan, DateTime date) async {
    final row = await _db.sessionAt(
      plan.id,
      plan.weekIndexOn(date),
      date.weekday,
    );
    return row == null || row.kind == _strength ? null : row;
  }

  @override
  Future<SessionStatus?> statusOn(StoredPlan plan, DateTime date) async {
    final row = await _rowOn(plan, date);
    if (row == null) return null;
    final status = sessionStatusFromWire(row.status);
    if (status == null) {
      throw PlanStoreException(
        'session on ${_isoDate(date)} has unknown status "${row.status}"',
      );
    }
    return status;
  }

  @override
  Future<bool> setStatusOn(
    StoredPlan plan,
    DateTime date,
    SessionStatus status,
  ) async {
    final row = await _rowOn(plan, date);
    if (row == null) return false;
    final changed = await _db.setSessionStatus(
      planId: plan.id,
      weekNumber: row.weekNumber,
      weekday: row.weekday,
      status: sessionStatusToWire(status),
      statusAt: DateTime.now(),
    );
    return changed > 0;
  }

  @override
  Future<List<SessionMark>> marks(StoredPlan plan) async => <SessionMark>[
    for (final row in await _db.sessionsForPlan(plan.id))
      if (row.kind != _strength)
        (
          week: row.weekNumber,
          weekday: row.weekday,
          status:
              sessionStatusFromWire(row.status) ??
              (throw PlanStoreException(
                'plan ${plan.id} week ${row.weekNumber} day ${row.weekday} '
                'has unknown status "${row.status}"',
              )),
          at: row.statusAt,
        ),
  ];

  @override
  Future<List<Unsent>> unsent(StoredPlan plan) async => <Unsent>[
    for (final row in await _db.unsentForPlan(plan.id))
      Unsent(
        change: row.change,
        what: switch (row.what) {
          unsentPlan => UnsentKind.plan,
          unsentWeek => UnsentKind.week,
          unsentMark => UnsentKind.mark,
          final String other => throw PlanStoreException(
            'plan ${plan.id} has an unknown unsent change "$other"',
          ),
        },
        week: row.weekNumber,
        weekday: row.weekday,
        at: row.changedAt,
      ),
  ];

  @override
  Future<void> sent(Unsent change) => _db.settleUnsent(change.change);

  // --- row → domain ----------------------------------------------------------

  RunnerProfile _profileFrom(PlanRow row) => RunnerProfile(
    goalDistanceMeters: row.goalDistanceM,
    eventDate: _raceDay(row),
    currentWeeklyMeters: row.currentWeeklyM,
    longestRecentMeters: row.longestRecentM,
    daysPerWeek: row.daysPerWeek,
    strengthDaysPerWeek: row.strengthDaysPerWeek,
    commitments: decodeCommitments(row.commitments),
    availableWeekdays: _weekdaysFromCsv(row.availableWeekdays, row.id),
    timeTrialDistanceMeters: row.timeTrialDistanceM,
    timeTrialDuration: row.timeTrialSeconds == null
        ? null
        : Duration(seconds: row.timeTrialSeconds!),
    injuryNotes: row.injuryNotes,
  );

  SkeletonWeek _skeletonWeekFrom(PlanWeekRow row, String planId) {
    final phase = phaseFromWire(row.phase);
    if (phase == null) {
      throw PlanStoreException(
        'plan $planId week ${row.weekNumber} has unknown phase "${row.phase}"',
      );
    }
    return SkeletonWeek(
      index: row.weekNumber,
      phase: phase,
      volumeMeters: row.targetVolumeM,
      longRunMeters: row.longRunM,
      isDeload: row.isDeload,
    );
  }

  /// The stored session, with its steps.
  ///
  /// **Steps that cannot be used are derived again, here and nowhere else.**
  /// Every stored week is read through this, a restored one included, since a
  /// restore only writes rows. So steps that do not parse, or that do not fit
  /// the session they are on, are replaced before anything can draw or judge
  /// them, and the runner is not told: the kind and the distance are what the
  /// plan asked for, and the steps follow from those.
  ///
  /// **A run with no steps was written before 2.0.0**, and what it gets depends
  /// on [daysRun]. A day still to be run gets its steps, so a runner who updates
  /// has them on the weeks already on the phone, and [_keepNewSteps] saves them.
  /// A day already run keeps none: it was not run to any.
  PlannedSession _sessionFrom(
    PlanSessionRow row,
    StoredPlan plan,
    Set<int> daysRun,
  ) {
    final kind = sessionKindFromWire(row.kind);
    if (kind == null) {
      throw PlanStoreException(
        'plan ${plan.id} week ${row.weekNumber} day ${row.weekday} has unknown '
        'kind "${row.kind}"',
      );
    }
    final steps = decodeSteps(row.structureJson);
    final session = PlannedSession(
      weekday: row.weekday,
      kind: kind,
      distanceMeters: row.targetDistanceM,
      // The runner's own word for it, when they gave one. Unwritten until the
      // column existed, so every rhythm session came back as its bare kind.
      label: row.label,
      steps: steps ?? const <SessionStep>[],
    );
    final missing = row.structureJson == null && !daysRun.contains(row.weekday);
    return missing || steps == null || stepFaults(session).isNotEmpty
        ? withDerivedSteps(session, pacesFor(plan.profile))
        : session;
  }

  /// Saves the steps just worked out for sessions that had none.
  ///
  /// Without this they would go once the day was run: it would load as a day
  /// already run, with none, and the review of the run would have no reps to
  /// show. Saved, the week is like any other, and the next load writes nothing.
  ///
  /// A failure is ignored. The week has its steps in memory, the next load tries
  /// again, and a read must not fail over a write nobody asked for. Nothing is
  /// pushed to the backup from here either: the plan has not changed, and the
  /// steps go up the next time the week is saved. A phone it is restored to works
  /// out the same ones.
  ///
  /// Right for a rhythm too. Its row stands for every time round, but steps
  /// follow from the kind, the distance and the plan's own paces, which are the
  /// same each time.
  Future<void> _keepNewSteps(Map<PlanSessionRow, PlannedSession> week) async {
    final steps = <PlanSessionRow, String>{
      for (final MapEntry(key: row, value: session) in week.entries)
        if (row.structureJson == null) row: ?encodeSteps(session.steps),
    };
    if (steps.isEmpty) return;
    try {
      await _db.fillSessionSteps(steps);
    } on Object {
      // See above.
    }
  }

  /// The weekdays of [weekNumber] that have a run in the log.
  ///
  /// The same answer as [WeekAsRun.settledWeekdays], from the same log: any
  /// finished run on the date settles the day, whatever the plan asked for. A
  /// session's stored status is not used, because a day can be run without one.
  /// A rhythm's week comes round again, so its dates are the current cycle's.
  Future<Set<int>> _daysRun(StoredPlan plan, int weekNumber) async {
    final monday = plan.dateFor(
      weekIndex: weekNumber,
      weekday: DateTime.monday,
      on: _now(),
    );
    final runs = await _db.finishedRunsBetween(monday, addDays(monday, 7));
    return <int>{for (final run in runs) run.startedAt.weekday};
  }

  Set<int> _weekdaysFromCsv(String csv, String planId) {
    final days = <int>{};
    for (final part in csv.split(',')) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;
      final day = int.tryParse(trimmed);
      if (day == null || day < DateTime.monday || day > DateTime.sunday) {
        throw PlanStoreException(
          'plan $planId has an unreadable available-weekdays list',
        );
      }
      days.add(day);
    }
    if (days.isEmpty) {
      throw PlanStoreException('plan $planId has no available weekdays');
    }
    return days;
  }

  static String _weekdaysToCsv(Set<int> days) =>
      (days.toList()..sort()).join(',');

  static DateTime? _raceDay(PlanRow row) => row.eventDate == null
      ? null
      : storedRaceDay(row.eventDate!, start: row.startDate);

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static String _isoDate(DateTime d) => d.toIso8601String().split('T').first;
}
