import '../domain/plan_history.dart';
import '../domain/plan_validator.dart';
import '../domain/race_day.dart';
import '../domain/session_status.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';

/// Local persistence for a training plan — **the source of truth** (CLAUDE.md
/// rule 1). Every method here must work with no network; Supabase is a backup
/// reached separately via [PlanBackup].
///
/// Implementations: [DriftPlanStore] on device, [InMemoryPlanStore] for the
/// preview harness and tests.
abstract interface class PlanStore {
  /// The runner's current plan, or null if they have none.
  ///
  /// Throws [PlanStoreException] if a stored plan exists but cannot be decoded —
  /// never returns null in that case, because "no plan yet" and "your plan is
  /// unreadable" must not look the same to the runner.
  Future<StoredPlan?> loadActivePlan();

  /// Stores [plan], superseding any plan already active. Atomic: a failure
  /// leaves the previous plan intact rather than half-replacing it.
  Future<void> savePlan(StoredPlan plan);

  /// Closes [plan] out: it reached its own end rather than being replaced
  /// (ADR-0027).
  ///
  /// [raceTime] is what the runner confirmed they ran, and must be null for
  /// [PlanClosure.didNotRace] — a time on a plan they did not race would be a
  /// result for a race that did not happen.
  ///
  /// The returned future completes only once the close is **on disk**, because
  /// the screen shown next is a statement that the plan is over.
  Future<void> closePlan(
    StoredPlan plan, {
    required PlanClosure closure,
    Duration? raceTime,
  });

  /// Every plan the runner has had, **oldest first**, including the current one.
  ///
  /// Oldest first because the labels are numbered from the first plan and have
  /// to stay put — see [labelPlans]. Light by design: no skeleton is loaded, so
  /// this stays cheap enough to read on the way into a screen.
  ///
  /// Each record's `endedAt` is the creation date of whatever replaced it, which
  /// is why this returns the whole list rather than offering a single-plan read:
  /// a plan's end is a fact about the plan *after* it.
  Future<List<PlanRecord>> loadHistory();

  /// The stored sessions of week [weekNumber], or null if that week has not been
  /// generated yet — sessions come a week ahead (plan-generation.md).
  Future<TrainingWeek?> loadWeek(StoredPlan plan, int weekNumber);

  /// Stores [week]'s sessions, replacing whatever was there. Statuses the runner
  /// already set survive the rewrite.
  ///
  /// [built] says the phone has just worked the week out and nobody has asked
  /// for a change: the backup wants it only if it has no such week.
  Future<void> saveWeek(
    StoredPlan plan,
    TrainingWeek week, {
    bool built = false,
  });

  /// The status of the session on [date], or null for a rest day / a day with no
  /// stored session.
  Future<SessionStatus?> statusOn(StoredPlan plan, DateTime date);

  /// Marks the session on [date]. Returns false when there was no session to
  /// mark, so a caller cannot mistake a no-op for a durable write.
  ///
  /// The returned future completes only once the mark is on disk.
  Future<bool> setStatusOn(
    StoredPlan plan,
    DateTime date,
    SessionStatus status,
  );

  /// Every run [plan] has stored, and what the runner said became of it.
  Future<List<SessionMark>> marks(StoredPlan plan);

  /// What has been changed about [plan] on this phone and is not known to have
  /// reached the server, oldest first. Each is recorded in the same write as
  /// the change itself.
  Future<List<Unsent>> unsent(StoredPlan plan);

  /// The server has [change]. A later change to the same thing stays unsent.
  Future<void> sent(Unsent change);
}

/// Something changed on this phone, and not known to be on the server.
class Unsent {
  const Unsent({
    required this.change,
    required this.what,
    required this.at,
    this.week = 0,
    this.weekday = 0,
  });

  /// Its number, which no other change has.
  final int change;

  final UnsentKind what;
  final int week;
  final int weekday;
  final DateTime at;
}

enum UnsentKind { plan, week, mark }

/// What became of one stored run, and when the runner said so. A run marked
/// back to planned has no time, and neither has a mark that came back with a
/// restore.
typedef SessionMark = ({
  int week,
  int weekday,
  SessionStatus status,
  DateTime? at,
});

/// The runner's plan as the phone holds it, for [PlanBackup.catchUp].
class PlanOnPhone {
  const PlanOnPhone({
    required this.plan,
    required this.weeks,
    required this.marks,
    required this.earlier,
    required this.unsent,
  });

  final StoredPlan plan;

  /// The weeks that have been written so far.
  final List<TrainingWeek> weeks;

  final List<SessionMark> marks;

  /// The ids of the plans before it.
  final Set<String> earlier;

  /// Read before the rest, so nothing here is older than what it says.
  final List<Unsent> unsent;
}

/// The backup / cross-device half: a best-effort mirror of what is already
/// safely on disk. Never on the read path, and never allowed to fail a write —
/// the runner's plan does not depend on the network.
///
/// Each of these completes only when the server has what it was given, and
/// throws otherwise, consent withheld included: what it completes is then
/// struck off [PlanStore.unsent].
abstract interface class PlanBackup {
  Future<void> pushPlan(StoredPlan plan);

  /// [onlyIfMissing] leaves a week the server already has as it is. [marks] go
  /// up with the sessions the server does not have, and over none that it does.
  Future<void> pushWeek(
    StoredPlan plan,
    TrainingWeek week, {
    List<SessionMark> marks = const <SessionMark>[],
    bool onlyIfMissing = false,
  });
  Future<void> pushStatus({
    required StoredPlan plan,
    required int weekIndex,
    required int weekday,
    required SessionStatus status,
    required DateTime? at,
  });

  /// Sends what is unsent of the plan [onPhone] answers with, and whatever of it
  /// the server has no row for at all. A row on both sides that differs is left
  /// alone: this phone did not change it. Null means there is nothing to send.
  ///
  /// [sent] is told of each change as the server answers for it.
  ///
  /// [onPhone] is read once the upload has begun, so what it finds belongs to
  /// the account the upload is for. Nothing more is sent once [wanted] says no.
  Future<void> catchUp(
    Future<PlanOnPhone?> Function() onPhone, {
    required bool Function() wanted,
    required Future<void> Function(Unsent change) sent,
  });
}

/// A stored plan could not be read or written. Raised rather than swallowed:
/// silently returning "no plan" would lose the runner's block behind an empty
/// state that invites them to build another one.
class PlanStoreException implements Exception {
  const PlanStoreException(this.message);

  final String message;

  @override
  String toString() => 'PlanStoreException: $message';
}

/// A plan the validator refused to store (CLAUDE.md rule 2).
///
/// A [PlanStoreException] still, so everything that already catches one keeps
/// catching it, but **typed**, because what it means to a runner depends on
/// which rule said no. Its [message] is the validator's own text, written for
/// the model's retry and for tests; the plan reveal used to print it under the
/// coach's apology, "[race_day_outside_final_week] race day falls in week 3 of
/// 6" and all. A screen reads [violations] and says something of its own.
class PlanRejectedException extends PlanStoreException {
  PlanRejectedException(this.violations)
    : super(
        'refusing to store a skeleton the validator rejects: '
        '${violations.join('; ')}',
      );

  final List<Violation> violations;

  /// Whether the validator refused it for [code].
  bool has(String code) => violations.any((v) => v.code == code);
}

/// An in-memory [PlanStore]. The default when nothing is injected, so the plan
/// tab has exactly one code path whether or not a database is wired up, and the
/// preview harness exercises the real read/write flow with no Supabase and no
/// device plugins.
///
/// Not durable across launches — that is [DriftPlanStore]'s job.
class InMemoryPlanStore implements PlanStore {
  InMemoryPlanStore({DateTime Function() now = DateTime.now}) : _now = now;

  StoredPlan? _plan;
  final Map<int, TrainingWeek> _weeks = <int, TrainingWeek>{};
  final Map<String, SessionStatus> _statuses = <String, SessionStatus>{};

  /// Plans behind the current one, oldest first, with the moment each stopped
  /// being active and — where it ended on its own terms — how.
  ///
  /// Kept because history is a feature rather than a database detail: a store
  /// that forgot them would make the preview and every widget test look like a
  /// runner who has never had a plan.
  final List<_PastPlan> _past = <_PastPlan>[];
  final DateTime Function() _now;

  @override
  Future<StoredPlan?> loadActivePlan() async => _plan;

  @override
  Future<void> savePlan(StoredPlan plan) async {
    // A new plan supersedes the old one: its weeks and marks do not carry over.
    final previous = _plan;
    if (previous != null && previous.id != plan.id) {
      _past.add(_PastPlan(plan: previous, endedAt: _now()));
    }
    _plan = plan;
    _weeks.clear();
    _statuses.clear();
    _unsent.clear();
    _record(UnsentKind.plan);
  }

  final List<Unsent> _unsent = <Unsent>[];
  int _changes = 0;

  void _record(UnsentKind what, {int week = 0, int weekday = 0}) => _unsent
    ..removeWhere(
      (u) => u.what == what && u.week == week && u.weekday == weekday,
    )
    ..add(
      Unsent(
        change: ++_changes,
        what: what,
        week: week,
        weekday: weekday,
        at: _now(),
      ),
    );

  @override
  Future<List<Unsent>> unsent(StoredPlan plan) async =>
      _plan?.id == plan.id ? _unsent.toList() : const <Unsent>[];

  @override
  Future<void> sent(Unsent change) async =>
      _unsent.removeWhere((u) => u.change == change.change);

  @override
  Future<void> closePlan(
    StoredPlan plan, {
    required PlanClosure closure,
    Duration? raceTime,
  }) async {
    if (_plan?.id != plan.id) return;
    final at = _now();
    _past.add(
      _PastPlan(
        plan: plan,
        endedAt: at,
        closure: closure,
        // Never a time on a plan they did not race, whatever a caller passes:
        // the store is the last place that can hold the two apart, and a
        // result for a race that did not happen is worse than no result.
        raceTime: closure == PlanClosure.raced ? raceTime : null,
      ),
    );
    _plan = null;
    // The weeks and marks belonged to a plan that is over. Cleared for the same
    // reason [savePlan] clears them: whatever comes next starts from nothing.
    _weeks.clear();
    _statuses.clear();
  }

  @override
  Future<List<PlanRecord>> loadHistory() async => <PlanRecord>[
    for (final past in _past)
      _recordOf(
        past.plan,
        endedAt: past.endedAt,
        closure: past.closure,
        finishedAt: past.closure == null ? null : past.endedAt,
        raceTime: past.raceTime,
      ),
    if (_plan != null) _recordOf(_plan!, active: true),
  ];

  static PlanRecord _recordOf(
    StoredPlan plan, {
    DateTime? endedAt,
    bool active = false,
    PlanClosure? closure,
    DateTime? finishedAt,
    Duration? raceTime,
  }) => PlanRecord(
    id: plan.id,
    startDate: plan.startDate,
    weeks: plan.skeleton.weeks.length,
    isActive: active,
    goalDistanceMeters: plan.profile.goalDistanceMeters,
    eventDate: plan.profile.eventDate,
    endedAt: endedAt,
    closure: closure,
    finishedAt: finishedAt,
    raceTime: raceTime,
  );

  @override
  Future<TrainingWeek?> loadWeek(StoredPlan plan, int weekNumber) async =>
      _plan?.id == plan.id ? _weeks[weekNumber] : null;

  @override
  Future<void> saveWeek(
    StoredPlan plan,
    TrainingWeek week, {
    bool built = false,
  }) async {
    _weeks[week.skeletonIndex] = week;
    if (!built) _record(UnsentKind.week, week: week.skeletonIndex);
  }

  @override
  Future<SessionStatus?> statusOn(StoredPlan plan, DateTime date) async {
    if (_sessionOn(plan, date) == null) return null;
    return _statuses[_key(date)] ?? SessionStatus.planned;
  }

  @override
  Future<bool> setStatusOn(
    StoredPlan plan,
    DateTime date,
    SessionStatus status,
  ) async {
    if (_sessionOn(plan, date) == null) return false;
    _statuses[_key(date)] = status;
    _record(
      UnsentKind.mark,
      week: plan.weekIndexOn(date),
      weekday: date.weekday,
    );
    return true;
  }

  /// With no times: this store keeps none.
  @override
  Future<List<SessionMark>> marks(StoredPlan plan) async => <SessionMark>[
    if (_plan?.id == plan.id)
      for (final MapEntry(key: number, value: week) in _weeks.entries)
        for (final run in week.runs)
          (
            week: number,
            weekday: run.weekday,
            status:
                _statuses[_key(
                  plan.dateFor(weekIndex: number, weekday: run.weekday),
                )] ??
                SessionStatus.planned,
            at: null,
          ),
  ];

  PlannedSession? _sessionOn(StoredPlan plan, DateTime date) {
    final week = _weeks[plan.weekIndexOn(date)];
    return week?.runOn(date.weekday);
  }

  static String _key(DateTime date) => '${date.year}-${date.month}-${date.day}';
}

/// One plan behind the current one, inside [InMemoryPlanStore].
///
/// A class rather than the record it used to be: it grew a third and fourth
/// field the moment a plan could end on its own terms, and
/// `(plan, endedAt, closure, raceTime)` read at three call sites is a shape
/// nobody can hold in their head.
class _PastPlan {
  const _PastPlan({
    required this.plan,
    required this.endedAt,
    this.closure,
    this.raceTime,
  });

  final StoredPlan plan;

  /// When it stopped being the active plan — superseded, or closed out.
  final DateTime endedAt;

  /// How it ended, or null when it was simply replaced by the next one.
  final PlanClosure? closure;

  final Duration? raceTime;
}
