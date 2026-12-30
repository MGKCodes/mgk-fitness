import 'package:flutter/foundation.dart'
    show ValueListenable, ValueNotifier, visibleForTesting;
import 'package:mgk_units/mgk_units.dart';

import '../../recording/domain/run_summary.dart';
import '../domain/training_history.dart' show nextRunAfter;
import '../domain/plan_build_step.dart';
import '../domain/plan_builder.dart';
import '../domain/plan_headline.dart';
import '../domain/plan_history.dart';
import '../domain/plan_shape.dart';
import '../domain/plan_validator.dart';
import '../domain/race_day.dart';
import '../domain/runner_profile.dart';
import '../domain/session_status.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import 'plan_service.dart';
import 'plan_store.dart';

/// How long one upload to the backup gets before it is given up on.
///
/// The same as a finished run's (`RecordingRunRecorder`), and for the same
/// reason: a bound, not a target.
const Duration planPushTimeout = Duration(seconds: 30);

/// The plan's persistence logic, sitting on a [PlanStore].
///
/// **Offline-first (CLAUDE.md rule 1):** every read and every write goes to the
/// local store first and completes there. [PlanBackup] is then poked
/// best-effort, **behind** whoever asked: a failed, silent or absent backup can
/// never fail a write or hold up a read, so the runner's plan does not depend on
/// the network.
///
/// **The validator disposes (rule 2):** a skeleton is validated *before* it is
/// persisted. Nothing the validator would reject is allowed onto disk, so a plan
/// reloaded next launch is exactly as sound as the day it was generated.
class PlanRepository {
  PlanRepository({
    required PlanStore store,
    PlanBackup? backup,
    PlanService? generator,
    DateTime Function() now = DateTime.now,
    this.rules,
    String Function()? newId,
  }) : _store = store,
       _backup = backup,
       _generator = generator,
       _now = now,
       _newId = newId ?? _defaultId;

  final PlanStore _store;
  final PlanBackup? _backup;

  /// How far the plan being made has got: the step last finished, or null
  /// while the first is still under way.
  ///
  /// For the one screen that waits on [create], so it can show which of the
  /// three things is being done instead of a spinner that says nothing. It is
  /// told what has *finished*, never a share or a time: the phone does not
  /// know how long the model will take, and a figure here would be a guess
  /// wearing a number. Reset each time [create] starts.
  ValueListenable<PlanBuildStep?> get building => _building;
  final ValueNotifier<PlanBuildStep?> _building = ValueNotifier<PlanBuildStep?>(
    null,
  );

  /// Counts the runners this has worked for.
  ///
  /// **A plan is written for whoever asked for it** (ADR-0035). The model takes
  /// seconds and an upload up to half a minute, and an account can sign out,
  /// or the phone be erased, in either. Everything here that waits notes this
  /// first and looks again before it writes, sends or asks once more, as
  /// `ChatController` does.
  int _runner = 0;
  bool _disposed = false;

  bool _isStill(int runner) => !_disposed && runner == _runner;

  /// The account on this phone has changed, or gone. Whatever was under way for
  /// it is dropped when it comes back.
  void accountChanged() => _runner++;

  /// The shell this belongs to has gone, for one reason an erased phone. A
  /// screen still reading is answered, and nothing more is written.
  void dispose() => _disposed = true;

  /// Whether the runner here now is still the one here when it is called, for a
  /// caller with a wait of its own.
  bool Function() sameRunner() {
    final runner = _runner;
    return () => _isStill(runner);
  }

  void _mustStillBe(int runner) {
    if (_isStill(runner)) return;
    throw PlanStoreException('the account changed before this was saved');
  }

  /// The model-backed generator, or null for a plan built entirely in Dart.
  ///
  /// Null is a real configuration, not a degraded one: a dev persona, a build
  /// with no backend, and every widget test run without it. What it is *not* is
  /// the shipping default — for a year this field did not exist and nothing
  /// constructed [PlanService] outside its own tests, so every plan Runio made
  /// was the deterministic fallback. The arc the runner was shown as their
  /// coach's work was `buildSkeleton`.
  final PlanService? _generator;
  final DateTime Function() _now;
  final String Function() _newId;

  /// Overrides the per-shape rule set. Null — the default — means each plan is
  /// judged by the rules for its own shape (ADR-0011).
  final PlanRules? rules;

  /// Every plan the runner has had, oldest first and labelled.
  ///
  /// Local only, like every other read here. Returns empty rather than throwing
  /// on a store that cannot answer: history is context, and a screen that hid
  /// the current plan because an old one was unreadable would lose the useful
  /// thing to protect the ornamental one.
  Future<List<LabelledPlan>> history() async {
    try {
      return labelPlans(await _store.loadHistory());
    } on PlanStoreException {
      return const <LabelledPlan>[];
    }
  }

  /// The runner's stored plan, or null if they have none.
  ///
  /// Local only — no network involved, so this resolves in a tunnel. Propagates
  /// [PlanStoreException] if a plan exists but is unreadable; the caller must
  /// show that as a problem, not as an empty state.
  Future<StoredPlan?> load() => _store.loadActivePlan();

  /// Builds a plan for [profile] and persists it, superseding any existing plan.
  ///
  /// The skeleton is validated first: an invalid arc is a bug in generation, and
  /// storing it would bake that bug into the runner's block. Throws
  /// [PlanRejectedException] listing the violations rather than persisting it.
  ///
  /// The current week's sessions are generated and stored in the same call, so
  /// today's session — and any mark on it — is durable from the moment the plan
  /// exists rather than from the next time the tab happens to build.
  ///
  /// Throws a [PlanStoreException], and saves nothing, when the account changed
  /// while the model was writing.
  Future<StoredPlan> create(RunnerProfile profile) async {
    final runner = _runner;
    bool wanted() => _isStill(runner);
    _building.value = null;
    final now = _now();
    // The coming Monday, not this one (ADR-0034). A plan built on a Friday
    // used to open with Monday to Thursday already behind it. Computed once,
    // first, so the weeks are counted from, and checked against, the exact date
    // the plan will be stored against.
    final start = comingMondayFrom(now);

    // The one place a wait is honest: the runner has just tapped "Build my
    // plan" and is watching a spinner that says so. Every other path into this
    // file is a screen already on screen, which is why they stay local.
    final generator = _generator;
    final arc = await generator?.generateSkeleton(
      profile,
      startDate: start,
      wanted: wanted,
    );
    final skeleton = arc?.plan ?? buildSkeleton(profile, now: start);

    // Judged by its own shape's rules. A repository holding one rule set
    // rejects every plan that is not a block — which is how a parkrun runner's
    // plan failed to be created at all.
    final result = validateSkeleton(
      skeleton,
      profile,
      rules: rules ?? PlanRules.forShape(shapeOf(profile)),
      startDate: start,
    );
    if (!result.isValid) throw PlanRejectedException(result.violations);
    _building.value = PlanBuildStep.outline;

    final plan = StoredPlan(
      id: _newId(),
      profile: profile,
      skeleton: skeleton,
      startDate: start,
    );

    // **An arc laid out by rule has not been near the server**, which is what
    // refuses a runner with no subscription (ADR-0030). So its first week is
    // asked for before anything is saved. Asked for after, the refusal would
    // leave the plan behind on the phone.
    final opening = generator != null && arc?.source == PlanSource.rule
        ? (await generator.generateWeek(
            skeleton.weeks.first,
            profile,
            weekStart: start,
            wanted: wanted,
          )).plan
        : null;

    _mustStillBe(runner);
    await _store.savePlan(plan);
    _pushPlan();
    if (opening != null && wanted()) {
      await _store.saveWeek(plan, opening, built: true);
      _pushWeek(plan, opening.skeletonIndex, built: true);
    }

    // Materialise this week and the next, under the same spinner. One week
    // ahead is what plan-generation.md specifies, and doing it here rather than
    // lazily is what keeps [weekFor] off the network: by the time any screen
    // asks, the horizon the Coach tab shows is already on disk.
    // **From the plan's own start, not from `now`.** Since ADR-0034 a plan
    // begins on the coming Monday, so on creation day `now` is *before* it —
    // and a rhythm's week index wraps for such a date, which would have had a
    // brand-new plan materialise the last week of its cycle and then fail to
    // find a next one. Asking the start date gives week 1 for either shape,
    // which is what "the week this plan opens on" has always meant.
    if (!wanted()) return plan;
    final current = plan.weekOn(plan.startDate);
    await weekFor(plan, current, allowModel: true);
    _building.value = PlanBuildStep.firstWeek;
    final next = plan.skeleton.weeks.firstWhere(
      (w) => w.index == current.index + 1,
      orElse: () => current,
    );
    if (next.index != current.index && wanted()) {
      await weekFor(plan, next, allowModel: true);
    }
    // Said for a plan of one week too: there is no week after to write, and
    // the count the screen shows still has to reach its end.
    _building.value = PlanBuildStep.weekAfter;
    return plan;
  }

  /// The sessions for [slot], generating and storing them the first time the
  /// week is asked for.
  ///
  /// **[allowModel] defaults to false, and that default is the offline-first
  /// rule doing its job.** Every caller but [create] and [lookAhead] is a screen
  /// already drawn — the Today card, the week ribbon, the calendar — and a
  /// model call there means the Coach tab hangs on a spinner for as long as the
  /// network takes to fail. [PlanService] does fall back deterministically, but
  /// only after two attempts have timed out, so the runner in a tunnel waits
  /// twice for the answer Dart could have given at once. The plan is owned by
  /// the device (CLAUDE.md rule 1); reading it must never need the network.
  ///
  /// Weeks are stored as generated rather than re-validated on the way in: the
  /// deterministic builder satisfies [validateWeek] by construction, and the
  /// model path is already gated by [PlanService].
  ///
  /// A week the account changed under is answered and not stored.
  Future<TrainingWeek> weekFor(
    StoredPlan plan,
    SkeletonWeek slot, {
    bool allowModel = false,
  }) async {
    final runner = _runner;
    final stored = await _store.loadWeek(plan, slot.index);
    final int? raceWeekday = raceWeekdayIn(plan, slot);
    if (stored != null) {
      if (raceWeekday == null ||
          isRaceWeekShaped(stored, raceWeekday: raceWeekday)) {
        return stored;
      }
      // **A race week written before race week had a shape** (ADR-0044). A
      // stored week is never regenerated, so a plan built on an earlier build
      // went on showing a run on race day itself, or a long run the day
      // before, until the race had been and gone. Found on a phone, ten days
      // out.
      final repaired = _repairedRaceWeek(plan, slot, stored, raceWeekday);
      // A week already under way keeps the days behind it, which may be all
      // that was wrong with it. Nothing to write, and writing it would repeat
      // on every read until Sunday.
      if (_sameSessions(stored, repaired)) return stored;
      if (!_isStill(runner)) return repaired;
      await _store.saveWeek(plan, repaired, built: true);
      _pushWeek(plan, slot.index, built: true);
      return repaired;
    }

    final generator = _generator;
    final week = raceWeekday != null
        ? buildRaceWeek(slot, plan.profile, raceWeekday: raceWeekday)
        : (allowModel && generator != null)
        ? (await generator.generateWeek(
            slot,
            plan.profile,
            // So the validator's date rules actually run. Without a calendar
            // they are opt-in no-ops (see plan_validator.dart), and this was
            // the one call in the model path that never gave them one.
            weekStart: plan.dateFor(
              weekIndex: slot.index,
              weekday: 1,
              on: _now(),
            ),
            wanted: () => _isStill(runner),
          )).plan
        : buildFallbackWeek(slot, plan.profile);
    if (!_isStill(runner)) return week;
    await _store.saveWeek(plan, week, built: true);
    _pushWeek(plan, slot.index, built: true);
    return week;
  }

  /// The sessions on disk for [slot], or null when none have been written.
  ///
  /// **[weekFor] without building one**, for a caller that only wants to know. A
  /// week on disk is never built again, so building one here would settle what
  /// the runner trains because somebody asked about it.
  ///
  /// Nothing goes to the backup and nothing is asked of the network. The load
  /// itself can write, as it can for every screen: sessions stored before 2.0.0
  /// have no steps, and the ones worked out for them are kept on this phone
  /// (`DriftPlanStore.loadWeek`). A race week mended here is not saved.
  Future<TrainingWeek?> storedWeek(StoredPlan plan, SkeletonWeek slot) async {
    final stored = await _store.loadWeek(plan, slot.index);
    final int? raceWeekday = raceWeekdayIn(plan, slot);
    if (stored == null ||
        raceWeekday == null ||
        isRaceWeekShaped(stored, raceWeekday: raceWeekday)) {
      return stored;
    }
    // As every screen shows it.
    return _repairedRaceWeek(plan, slot, stored, raceWeekday);
  }

  static bool _sameSessions(TrainingWeek a, TrainingWeek b) {
    if (a.sessions.length != b.sessions.length) return false;
    String key(PlannedSession s) =>
        '${s.weekday}|${s.kind.name}|${s.distanceMeters.round()}';
    final Set<String> left = <String>{for (final s in a.sessions) key(s)};
    return b.sessions.every((s) => left.contains(key(s)));
  }

  /// [stored] made fit for the week of the race.
  ///
  /// **The days already gone are left exactly as they were.** They happened,
  /// and what was asked on them is a matter of record. From today on the week
  /// is the one [buildRaceWeek] gives, which for a week that has not started
  /// is the whole of it.
  TrainingWeek _repairedRaceWeek(
    StoredPlan plan,
    SkeletonWeek slot,
    TrainingWeek stored,
    int raceWeekday,
  ) {
    final rebuilt = buildRaceWeek(slot, plan.profile, raceWeekday: raceWeekday);
    final DateTime now = _now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    final DateTime monday = plan.dateFor(weekIndex: slot.index, weekday: 1);
    final DateTime start = DateTime(monday.year, monday.month, monday.day);
    if (today.isBefore(start)) return rebuilt;

    final int gone = daysBetweenDates(
      start,
      today,
    ); // weekdays 1..gone are past
    return TrainingWeek(
      skeletonIndex: slot.index,
      provisional: stored.provisional,
      sessions: <PlannedSession>[
        for (final s in stored.sessions)
          if (s.weekday <= gone) s,
        for (final s in rebuilt.sessions)
          if (s.weekday > gone) s,
      ],
    );
  }

  /// Fills the coming week's sessions from the model, if they are not there yet.
  ///
  /// Called after a screen has painted, never before it. The distinction from
  /// [weekFor] is who is waiting: nobody is waiting on this, so it can afford
  /// the network.
  ///
  /// **Only a week the model actually produced is written.** If it was
  /// unreachable, [PlanService] hands back a deterministic week and this drops
  /// it on the floor — because storing it would settle the question. A week on
  /// disk is never regenerated, so a fallback written here while the runner was
  /// on a train would be the week they trained, permanently, with nothing to
  /// say it had ever been second choice. Left unwritten, the screen that needs
  /// it still builds one in Dart and the next look-ahead tries the model again.
  ///
  /// Returns true if it wrote a week. Never throws — a look-ahead that surfaced
  /// an error would be reporting a failure at something the runner did not ask
  /// for and cannot see.
  Future<bool> lookAhead(StoredPlan plan) async {
    final generator = _generator;
    if (generator == null) return false;
    final runner = _runner;
    final now = _now();
    final current = plan.weekOn(now);
    final next = plan.skeleton.weeks.where((w) => w.index == current.index + 1);
    if (next.isEmpty) return false;

    final slot = next.first;
    try {
      if (await _store.loadWeek(plan, slot.index) != null) return false;
      if (!_isStill(runner)) return false;
      // Which weekday (if any) is race day, and a calendar to check sessions
      // against. Without these this was the path EDGE-17 named: a week
      // written a week ahead of time, by the only caller with no session
      // waiting on it, with nothing to say a race fell inside it.
      final result = await generator.generateWeek(
        slot,
        plan.profile,
        // Race week comes back built by rule, not proposed, and is kept.
        raceWeekday: raceWeekdayIn(plan, slot),
        weekStart: plan.dateFor(weekIndex: slot.index, weekday: 1, on: now),
        wanted: () => _isStill(runner),
      );
      if (result.isFallback || !_isStill(runner)) return false;
      await _store.saveWeek(plan, result.plan, built: true);
      _pushWeek(plan, slot.index, built: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Persists a week the runner revised through the adaptation flow.
  ///
  /// Mirrors [weekFor]'s storage path for the same reason it does not
  /// re-validate: [AdaptationService] already runs `validateWeek` against the
  /// slot and refuses a revision that fails, so anything arriving here has been
  /// disposed of by the validator. Statuses already recorded against the week
  /// survive — the store updates sessions in place rather than replacing them.
  Future<void> saveRevisedWeek(StoredPlan plan, TrainingWeek week) async {
    _mustStillBe(_runner);
    await _store.saveWeek(plan, week);
    _pushWeek(plan, week.skeletonIndex);
  }

  /// Everything the Today card needs, resolved against **one** reading of the
  /// clock — so the phase, the session and its status can never disagree about
  /// which day it is (a real hazard at midnight, or across a slow load).
  ///
  /// Materialises the current week first, so a null session unambiguously means
  /// "rest day" rather than "not generated yet".
  Future<TodayView> today(
    StoredPlan plan, {
    UnitSystem unit = UnitSystem.metric,
  }) async {
    final now = _now();
    // **Before the plan's first Monday nothing is asked of today** (ADR-0034).
    // `weekOn(now)` answers with week 1 for such a day, so this used to read
    // today's weekday out of *next* week and prescribe it: a Wednesday build
    // was told "5 km today" off the following Wednesday's session. What the
    // runner is owed instead is when it starts and what comes first.
    if (!plan.hasStartedBy(now)) {
      final first = plan.weekOn(plan.startDate);
      final week = await weekFor(plan, first);
      return TodayView(
        slot: first,
        session: null,
        status: SessionStatus.planned,
        heading: todayHeading(plan.profile, first),
        startsOn: plan.startDate,
        firstSession: nextRunAfter(week, 0),
      );
    }
    final slot = plan.weekOn(now);
    final week = await weekFor(plan, slot);
    final session = week.runOn(now.weekday);
    // A strength day is not a rest day. [runs] filters to running, so a day
    // carrying only support work came back null and Home called it "Rest day ·
    // Nothing scheduled" while the Plan tab, reading the same week, listed
    // Strength on it. Runio does not prescribe what is *in* a strength session
    // (ADR-0010) — it still has to admit the day is spoken for.
    final support = session == null ? week.sessionOn(now.weekday) : null;
    return TodayView(
      slot: slot,
      session: session,
      support: support,
      heading: todayHeading(plan.profile, slot),
      // Resolved here for the reason [heading] is: whether today is race day,
      // three days out, or the morning after is a property of the plan's
      // shape, and the card takes the answer and asks nothing (ADR-0011).
      // Null for a horizon, a rhythm and a log — none of which has a date to
      // arrive at — and for the ordinary run of a block, which is most days.
      race: raceOutlookFor(plan, now, unit: unit),
      status: session == null
          ? SessionStatus.planned
          : await _store.statusOn(plan, now) ?? SessionStatus.planned,
    );
  }

  /// Closes [plan] out — it reached its own end rather than being replaced.
  ///
  /// **The one write in this file the runner is watching.** Everything else
  /// here is a screen loading; this is the moment sixteen weeks stop being the
  /// plan, so it completes on disk before anything is shown (the same contract
  /// [markToday] has, for the same reason).
  ///
  /// [raceTime] is what they confirmed they ran, and is dropped for a runner
  /// who did not race — see [PlanStore.closePlan].
  ///
  /// **Not mirrored.** `finished_at` and `race_time_s` are schema 10 columns
  /// with no counterpart in the `run` Postgres schema, so [PlanBackup] does not
  /// carry them and there is nothing to push. That is the position `runs.steps`
  /// and `elevation_max_m` are in (ADR-0024) and for the same reason: the
  /// schema lives in `supabase/` at the repo root and is not this app's to
  /// change. The cost is stated at the seam in `plan_backup_rows.dart`.
  Future<void> finish(
    StoredPlan plan, {
    required PlanClosure closure,
    Duration? raceTime,
  }) => _store.closePlan(plan, closure: closure, raceTime: raceTime);

  /// Closes a plan whose race is long past and which the runner never closed,
  /// and answers how — or null when it is still theirs to close.
  ///
  /// **This is the runner who never races.** It is common: they get injured in
  /// week eleven, or the entry never happened, or the event was cancelled, and
  /// the thing they do next is stop opening the app. Nothing about that
  /// produces a tap, so nothing would ever end the plan — the coach would keep
  /// briefing against a marathon that happened last spring, and Profile would
  /// never list it among the things they have trained for.
  ///
  /// Called from the refresh that loads the plan rather than from [load],
  /// deliberately: a read that writes is a read nobody can reason about, and
  /// there are half a dozen callers of [load] that have no business closing
  /// anything.
  ///
  /// A store that refuses the close answers null rather than raising: the plan
  /// is then exactly as it was, which is the state this exists to tidy and not
  /// one that can hurt anybody in the meantime. Nobody asked for this and
  /// nobody can see it, so there is nothing to report.
  Future<PlanClosure?> closeIfOverdue(
    StoredPlan plan,
    List<RunSummary> runs,
  ) async {
    final closure = overdueClosureFor(plan, runs, _now());
    if (closure == null) return null;
    // Read from the log, which is the same evidence the runner would have been
    // shown before confirming. Null for the didNotRace case by construction —
    // [overdueClosureFor] only answers `raced` when there is a run to read.
    final result = raceResultFor(plan, runs);
    try {
      await finish(plan, closure: closure, raceTime: result?.time);
    } on PlanStoreException {
      return null;
    }
    return closure;
  }

  /// Marks today's session done / skipped / planned again.
  ///
  /// The returned future completes only once the mark is **on disk**, so a
  /// force-quit straight after tapping keeps it. Returns false if there was no
  /// session today to mark.
  Future<bool> markToday(StoredPlan plan, SessionStatus status) async {
    final now = _now();
    final marked = await _store.setStatusOn(plan, now, status);
    if (!marked) return false;
    _pushStatus(plan, plan.weekIndexOn(now), now.weekday);
    return true;
  }

  // --- backup: best effort, never load-bearing --------------------------------

  /// Sends the backup what this phone has changed about the plan and not had an
  /// answer for, and anything of it the server has no row for: an upload that
  /// failed or was closed over, or everything, after a spell with backup turned
  /// off. What another phone has changed since is left alone.
  ///
  /// It takes its turn among the uploads and gets as long as one, and whatever
  /// it did not reach is found again by the next. For the runner here when it
  /// is called, and only once the plan on the phone is known to be theirs
  /// (ADR-0035). Never throws.
  void catchUp() => _upload(
    (backup, wanted, sent) => backup.catchUp(
      () async => wanted() ? await _onPhone() : null,
      wanted: wanted,
      sent: sent,
    ),
    newChange: false,
  );

  /// The plan and everything stored under it, or null with no plan.
  Future<PlanOnPhone?> _onPhone() async {
    final plan = await _store.loadActivePlan();
    if (plan == null) return null;
    final unsent = await _store.unsent(plan);
    return PlanOnPhone(
      unsent: unsent,
      plan: plan,
      weeks: <TrainingWeek>[
        for (final slot in plan.skeleton.weeks)
          ?await _store.loadWeek(plan, slot.index),
      ],
      marks: await _store.marks(plan),
      earlier: <String>{
        for (final record in await _store.loadHistory())
          if (record.id != plan.id) record.id,
      },
    );
  }

  // Each of these sends what the phone holds when its turn comes, which may be
  // newer than when it was asked for, and nothing if that has gone already. The
  // record of the change is read before the change, so what is sent is never
  // older than what is struck off.

  void _pushPlan() => _upload((backup, _, sent) async {
    final plan = await _store.loadActivePlan();
    if (plan == null) return;
    final change = await _unsent(plan, UnsentKind.plan);
    if (change == null) return;
    await backup.pushPlan(plan);
    await sent(change);
  });

  /// [built] for a week nobody asked to change: the server's is left as it is.
  void _pushWeek(StoredPlan plan, int number, {bool built = false}) =>
      _upload((backup, _, sent) async {
        final change = await _unsent(plan, UnsentKind.week, week: number);
        if (change == null && !built) return;
        final week = await _store.loadWeek(plan, number);
        if (week == null) return;
        await backup.pushWeek(
          plan,
          week,
          marks: await _store.marks(plan),
          onlyIfMissing: change == null,
        );
        if (change != null) await sent(change);
      });

  void _pushStatus(StoredPlan plan, int week, int weekday) =>
      _upload((backup, _, sent) async {
        final change = await _unsent(
          plan,
          UnsentKind.mark,
          week: week,
          weekday: weekday,
        );
        if (change == null) return;
        for (final mark in await _store.marks(plan)) {
          if (mark.week != week || mark.weekday != weekday) continue;
          await backup.pushStatus(
            plan: plan,
            weekIndex: week,
            weekday: weekday,
            status: mark.status,
            at: mark.at,
          );
          await sent(change);
        }
      });

  Future<Unsent?> _unsent(
    StoredPlan plan,
    UnsentKind what, {
    int week = 0,
    int weekday = 0,
  }) async {
    for (final change in await _store.unsent(plan)) {
      if (change.what == what &&
          change.week == week &&
          change.weekday == weekday) {
        return change;
      }
    }
    return null;
  }

  /// The last upload asked for, which the next one waits its turn behind: a
  /// week refers to its plan, so the plan has to be there first.
  Future<void>? _pushes;

  /// How many uploads there have been of something just changed.
  int _asked = 0;

  /// How many are on their way, the ones given up on included.
  int _out = 0;

  /// Completes when every upload asked for so far has finished or been given up
  /// on. For a test that reads the server. Nothing in the app waits for it.
  @visibleForTesting
  Future<void> get pushesSettled async => _pushes;

  /// Runs [push] once the uploads before it are done, swallowing anything it
  /// throws. The local write has already committed, so a dead network is not an
  /// error the runner needs to see, and what was not sent is still on record as
  /// unsent. Deliberately silent: a plan is derived from health data, and
  /// CLAUDE.md rule 6 forbids logging those values.
  ///
  /// **Not waited for, and not for ever.** Opening a week used to wait for its
  /// upload, so a server that took the call and never answered kept Today and
  /// the Plan tab loading over a week already on the phone.
  ///
  /// **For the runner it was asked for, or not at all.** It goes under whoever
  /// is signed in when its turn comes.
  ///
  /// **One given up on is still out there**, and can write its rows after a
  /// later upload has written newer ones. So a later one, sent beside it,
  /// strikes nothing off, and when the late one lands [catchUp] sends what is
  /// still on record. Only if something was changed since: one that comes back
  /// late with nothing newer behind it left the server right, and looking again
  /// would go round for ever on a slow connection.
  void _upload(
    Future<void> Function(
      PlanBackup backup,
      bool Function() wanted,
      Future<void> Function(Unsent change) sent,
    )
    push, {
    bool newChange = true,
  }) {
    final backup = _backup;
    if (backup == null) return;
    final runner = _runner;
    final before = _pushes;
    _pushes = () async {
      await before;
      if (!_isStill(runner)) return;
      if (newChange) _asked++;
      final asked = _asked;
      final alone = _out++ == 0;
      var givenUpOn = false;
      try {
        await push(backup, () => !givenUpOn && _isStill(runner), (
              change,
            ) async {
              if (alone) await _store.sent(change);
            })
            .whenComplete(() {
              _out--;
              if (givenUpOn && _asked > asked && _isStill(runner)) catchUp();
            })
            .timeout(planPushTimeout);
      } catch (_) {
        // Ignored on purpose: see above.
      } finally {
        givenUpOn = true;
      }
    }();
  }
}

String _defaultId() => 'plan-${DateTime.now().microsecondsSinceEpoch}';

/// The Today card's state, read as one consistent snapshot by
/// [PlanRepository.today].
class TodayView {
  const TodayView({
    required this.slot,
    required this.session,
    required this.status,
    required this.heading,
    this.support,
    this.race,
    this.startsOn,
    this.firstSession,
  });

  /// The skeleton week today falls in. Week 1 before the plan has started,
  /// which is the week it will start with rather than one today is in.
  final SkeletonWeek slot;

  /// The Monday the plan starts on, while today is still before it; null once
  /// it has begun.
  ///
  /// Set means **a day before the plan**: [session] and [support] are null
  /// because nothing is asked of it, not because it is a rest day, and
  /// [firstSession] says what the plan opens with.
  final DateTime? startsOn;

  /// The first run of week 1, for a plan that has not started. Null once it
  /// has, and for a first week with no run in it.
  final PlannedSession? firstSession;

  /// What to head the card — already resolved for the plan's shape, so the
  /// card can draw it without knowing there are shapes ([todayHeading]).
  final String heading;

  /// Today's run, or null when nothing is prescribed to *run* today.
  final PlannedSession? session;

  /// Today's support work — strength — when there is no run. Null both on a
  /// genuine rest day and on a day that already has a run, so a non-null value
  /// means "no run, but the day is still spoken for".
  final PlannedSession? support;

  /// The race, when it is close enough to matter — already resolved for the
  /// plan's shape, so the card draws it without knowing there are shapes.
  ///
  /// Null on the overwhelming majority of days, and null for every plan that
  /// is not aimed at a date. A card reading this must not treat null as an
  /// error state: it means "an ordinary day", which is what most days are.
  final RaceOutlook? race;

  /// Only meaningful when [session] is non-null.
  final SessionStatus status;
}
