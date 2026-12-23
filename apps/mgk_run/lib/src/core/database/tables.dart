import 'package:drift/drift.dart';

/// Local mirror of the `runs` table (see docs/architecture/data-model.md).
///
/// All distances/paces are stored in **metric**. The row class is named
/// `RunRow` to keep persistence rows distinct from domain models.
@DataClassName('RunRow')
class Runs extends Table {
  /// UUID, shared with the Supabase row so local and remote reconcile.
  TextColumn get id => text()();

  DateTimeColumn get startedAt => dateTime()();

  /// When recording finished. **Null while a run is in progress** — the marker
  /// used to recover an interrupted run after a crash (see run-recording.md).
  DateTimeColumn get endedAt => dateTime().nullable()();

  IntColumn get durationS => integer()();
  RealColumn get distanceM => real()();
  RealColumn get avgPaceSPerKm => real().nullable()();
  RealColumn get elevationGainM => real().nullable()();

  /// The highest point on the route, in metres above sea level.
  ///
  /// Distinct from [elevationGainM], which is the sum of every climb: a runner
  /// doing hill repeats has enormous gain and an unremarkable maximum, and a
  /// runner going up one mountain has the opposite. Strava shows both for the
  /// same reason.
  RealColumn get elevationMaxM => real().nullable()();
  IntColumn get avgHr => integer().nullable()();
  IntColumn get maxHr => integer().nullable()();
  IntColumn get cadence => integer().nullable()();

  /// Steps taken, read from Health rather than counted here.
  ///
  /// Nullable and expected to be null often: a runner who declined the Health
  /// read is indistinguishable from one whose phone recorded nothing, and both
  /// are shown as absent rather than as zero.
  IntColumn get steps => integer().nullable()();
  RealColumn get caloriesEst => real().nullable()();

  /// `gps` | `healthkit` | `manual`.
  TextColumn get source => text()();

  /// `outdoor` | `treadmill`.
  TextColumn get type => text()();

  /// Source-specific id (e.g. HKWorkout UUID) used for deduplication.
  TextColumn get externalId => text().nullable()();

  IntColumn get rpe => integer().nullable()();
  TextColumn get notes => text().nullable()();

  /// The planned session this run fulfilled, if any.
  TextColumn get sessionId => text().nullable()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// Seconds excluded from [durationS] so far because the runner pressed
  /// Pause — the running total [RecordingRunRecorder] keeps in memory,
  /// mirrored here so it survives a crash.
  ///
  /// Written in `pause()`/`resume()`, not just at `stop()`. A run recovered
  /// after the process died mid-pause has no `stop()` call to compute this
  /// from, so the figure has to already be on disk (see run-recording.md).
  IntColumn get pausedTotalS => integer().withDefault(const Constant(0))();

  /// When the run most recently stopped counting, or null while it is
  /// counting. Paired with [pausedTotalS] the way the in-memory recorder
  /// pairs `_pausedTotal` with `_notCountingSince`: the total only grows when
  /// a pause *ends*, so a pause still open when the process dies is finished
  /// by treating this moment as the run's last countable instant.
  DateTimeColumn get notCountingSince => dateTime().nullable()();

  /// The race distance in metres, when the runner says this run was a race.
  ///
  /// **Null is a training run**, which is nearly every row. Non-null is the
  /// whole of "this was a race": the distance of the course, never the
  /// trace's — a half marathon whose phone read 21.69 km is stored as 21,097.5
  /// here and keeps its 21,686 in [distanceM], so the two can be shown side
  /// by side rather than one quietly replacing the other (ADR-0049).
  RealColumn get raceDistanceM => real().nullable()();

  /// The official finish time, in seconds, when the runner gave one.
  ///
  /// Null on a race means the phone's time is the only time there is. Never
  /// written without [raceDistanceM]: an official time for a run that is not a
  /// race would be a number with nothing to be the time *of*.
  IntColumn get raceTimeS => integer().nullable()();

  /// What the runner calls the race. Optional, and only on a race.
  TextColumn get raceName => text().nullable()();

  /// Heart rate and active energy measured by the workout that ran beside this
  /// run (`RunHeart`). Null is "not measured", never 0.
  ///
  /// **On the phone only.** Not [avgHr], [maxHr] or [caloriesEst], which the
  /// backup sends: these stay here until the runner has been told what is
  /// backed up (docs/run-2.0.0.md, package R1).
  IntColumn get heartAvgBpm => integer().nullable()();
  IntColumn get heartMaxBpm => integer().nullable()();
  RealColumn get activeEnergyKcal => real().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// The raw GPS trace for a run. A point is persisted here **as it arrives**;
/// a run is never held only in memory (see run-recording.md).
@DataClassName('RunPointRow')
class RunPoints extends Table {
  TextColumn get runId => text().references(Runs, #id)();
  IntColumn get seq => integer()();
  RealColumn get lat => real()();
  RealColumn get lng => real()();

  /// Barometric altitude in meters, if available.
  RealColumn get altitudeM => real().nullable()();

  /// Horizontal accuracy in meters; larger is worse.
  RealColumn get accuracyM => real()();

  DateTimeColumn get timestamp => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {runId, seq};
}

/// Per-unit splits for a run. Absent for treadmill/manual runs.
@DataClassName('RunSplitRow')
class RunSplits extends Table {
  TextColumn get runId => text().references(Runs, #id)();
  IntColumn get seq => integer()();
  RealColumn get distanceM => real()();
  IntColumn get durationS => integer()();
  IntColumn get avgHr => integer().nullable()();

  /// The split's average from the live workout. On the phone only, for the
  /// reason given on [Runs.heartAvgBpm].
  IntColumn get heartAvgBpm => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {runId, seq};
}

/// A training block — the local mirror of `runio.plans`, and the **source of
/// truth** for the plan (Supabase is a backup; see data-model.md).
///
/// The row carries a **snapshot of the runner profile the plan was built for**.
/// The validator checks a skeleton against a profile
/// (docs/architecture/plan-generation.md); reading the profile live would mean a
/// later profile edit retroactively invalidates a stored plan. Snapshotting
/// keeps a reloaded plan exactly as valid as the day it was generated.
///
/// Metric throughout — imperial exists only at the display layer.
@DataClassName('PlanRow')
class Plans extends Table {
  /// Client-generated id, shared with the Supabase row. Same convention as
  /// [Runs.id].
  TextColumn get id => text()();

  /// The goal distance, when there is one. Nullable because a plan need not be
  /// aimed at a distance — see ADR-0011.
  RealColumn get goalDistanceM => real().nullable()();
  IntColumn get goalTimeS => integer().nullable()();

  /// Race day, when there is a race. Null with a goal set is a horizon plan:
  /// a distance to reach with nothing entered yet.
  DateTimeColumn get eventDate => dateTime().nullable()();

  /// The Monday of week 1 — what maps a week index onto real calendar dates, so
  /// today's session stays correct as weeks pass.
  DateTimeColumn get startDate => dateTime()();

  IntColumn get weeks => integer()();

  /// `active` | `superseded` | `completed` | `abandoned`. Running the coach
  /// again supersedes the previous plan rather than deleting it.
  ///
  /// `completed` and `abandoned` are the two ways a plan reaches its **own**
  /// end rather than being replaced: the runner got to race day and ran it, or
  /// race day came and went without them (ADR-0027). Both were documented here
  /// from the day the table was written and neither was ever produced, which is
  /// how a sixteen-week block came to end by being quietly superseded.
  TextColumn get status => text().withDefault(const Constant('active'))();

  /// When the plan was closed out. Null while it is still running.
  ///
  /// **Its presence is what makes an ending knowable.** A plan's end was
  /// otherwise derived from the creation date of whatever replaced it
  /// (`plan_history.dart`), which is exactly right for a plan that *was*
  /// replaced and says nothing at all about one that simply finished — a runner
  /// who ran their marathon and has not started anything since had a plan with
  /// no end date and no way to tell it from the plan they are on.
  DateTimeColumn get finishedAt => dateTime().nullable()();

  /// The finish time the runner confirmed on race day, in seconds.
  ///
  /// **Stored rather than re-derived, and that is deliberate against the usual
  /// rule here.** Most of what this app shows about a run is read back off the
  /// log every time, because a second copy of a fact eventually disagrees with
  /// the first. A race result is the exception: it is what the runner *agreed*
  /// their race was, and the evidence underneath it is allowed to move without
  /// taking it with them. A GPS run edited down to 41.8 km (ADR-0016 permits
  /// exactly that), or deleted a year later, must not silently rewrite the
  /// marathon time they tell people.
  ///
  /// Null with a `completed` status means they raced and the app does not know
  /// the time — which happens, and is a better thing to store than a guess.
  IntColumn get raceTimeS => integer().nullable()();

  // --- runner profile snapshot ---
  RealColumn get currentWeeklyM => real()();
  RealColumn get longestRecentM => real()();
  IntColumn get daysPerWeek => integer()();

  /// Available weekdays as a sorted comma-separated list of `1`(Mon)..`7`(Sun) —
  /// SQLite has no array type, and Drift's mirror stays flat on purpose.
  TextColumn get availableWeekdays => text()();

  /// Repeating commitments, as `weekday|meters|timed|label` rows separated by
  /// `;`. Flat for the same reason as [availableWeekdays]. Empty for every
  /// shape but a rhythm.
  TextColumn get commitments => text().withDefault(const Constant(''))();

  /// Strength sessions a week, on top of the runs. Defaulted rather than
  /// nullable so plans written before strength existed read back as zero, which
  /// is what they meant.
  IntColumn get strengthDaysPerWeek =>
      integer().withDefault(const Constant(0))();

  RealColumn get timeTrialDistanceM => real().nullable()();
  IntColumn get timeTrialSeconds => integer().nullable()();
  TextColumn get injuryNotes => text().nullable()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// One week of the skeleton — the arc, generated once at plan creation
/// (plan-generation.md, stage 1). Mirrors `runio.plan_weeks`.
@DataClassName('PlanWeekRow')
class PlanWeeks extends Table {
  TextColumn get planId => text().references(Plans, #id)();

  /// 1-based position in the plan.
  IntColumn get weekNumber => integer()();

  /// `base` | `build` | `peak` | `taper`.
  TextColumn get phase => text()();

  RealColumn get targetVolumeM => real()();
  RealColumn get longRunM => real()();
  BoolColumn get isDeload => boolean().withDefault(const Constant(false))();

  DateTimeColumn get generatedAt =>
      dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {planId, weekNumber};
}

/// A generated session (plan-generation.md, stage 2 — one week ahead, so a week
/// legitimately has no sessions yet). Mirrors `runio.plan_sessions`.
///
/// One row per **training** day: a rest day is the *absence* of a row. The
/// primary key `(planId, weekNumber, weekday)` means regenerating or adapting a
/// week updates it in place instead of duplicating sessions.
@DataClassName('PlanSessionRow')
class PlanSessions extends Table {
  TextColumn get planId => text().references(Plans, #id)();
  IntColumn get weekNumber => integer()();

  /// `DateTime.monday`(1)..`DateTime.sunday`(7).
  IntColumn get weekday => integer()();

  /// Derived from the plan's [Plans.startDate] and stored, so today's session is
  /// a plain indexed lookup rather than arithmetic against whenever the app was
  /// last opened. Date-only (midnight local).
  DateTimeColumn get scheduledDate => dateTime()();

  /// `recovery` | `easy` | `long` | `marathon_pace` | `threshold` |
  /// `interval` | `time_trial` for a run, or `strength` for a day that carries
  /// strength work and no run. A rest day has no row.
  TextColumn get kind => text()();

  /// **Strength work on this day as well as the run.**
  ///
  /// Strength can share a day with a run (`_strengthDays` stacks it onto run
  /// days once the free ones are used up), and a day is one row here: the key
  /// is the plan, the week and the weekday. So a shared day is the run's row
  /// with this set, and a strength-only day is a row of kind `strength`.
  ///
  /// Before schema 12 only the runs were written at all, so every strength day
  /// read back as rest the first time a week was loaded from disk rather than
  /// from the builder, and Home called a gym day "Rest day".
  BoolColumn get withStrength => boolean().withDefault(const Constant(false))();

  RealColumn get targetDistanceM => real().withDefault(const Constant(0))();

  /// **What the runner calls this session**, when they call it something.
  ///
  /// The plan builder sets it from a [PlanCommitment] — "parkrun" rather than
  /// "Easy 5 km" — and it had nowhere to be written, so every rhythm runner's
  /// own word for their own session was dropped on the way to disk and read
  /// back as the generic kind. The headline kept it (it reads the profile) and
  /// the week lost it, so one screen said "Your parkrun week" over a Saturday
  /// labelled "Easy".
  TextColumn get label => text().nullable()();

  /// Nullable and unwritten by the app: paces are derived deterministically in
  /// Dart from the time trial at display time (pace_model.dart). Present for a
  /// coach-authored override, not as a cache of a derived value.
  RealColumn get targetPaceSPerKm => real().nullable()();

  /// The session's steps (warm-up, reps, cool-down) as a JSON list, written and
  /// read by `session_step_json.dart`. Derived in Dart, never model text.
  ///
  /// Here since schema 3 and written since 2.0.0, so it needed no schema step.
  /// Null is strength, or a row older than 2.0.0 (see `DriftPlanStore`).
  TextColumn get structureJson => text().nullable()();
  TextColumn get rationale => text().nullable()();

  /// `planned` | `completed` | `skipped`.
  TextColumn get status => text().withDefault(const Constant('planned'))();

  /// When the runner marked it. Null while planned.
  DateTimeColumn get statusAt => dateTime().nullable()();

  /// True when the week was filled deterministically from the skeleton rather
  /// than generated — plan-generation.md's provisional fallback.
  BoolColumn get provisional => boolean().withDefault(const Constant(false))();

  /// The run that fulfilled this session, if any.
  TextColumn get runId => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {planId, weekNumber, weekday};
}

/// **What this phone has changed and the server has not confirmed.**
///
/// One row for each thing changed: a plan, a week, a session's mark, the
/// coach's summary. It is written in the transaction that makes the change, so
/// closing the app cannot part the two, and it goes when the upload is
/// answered. A row on the server that differs from the phone's, with nothing
/// here to say this phone changed it, came from somewhere else and is left
/// alone (ADR-0012).
///
/// It holds no training and no words, only which thing changed and when. Like
/// every table here it is part of the phone's copy: an erase clears it, and an
/// account that claims the phone gets it with the rest (ADR-0035).
@DataClassName('UnsentRow')
class UnsentChanges extends Table {
  /// Numbers the changes, and never the same twice. A thing changed again gets
  /// a new number, so the answer to an older upload cannot settle it.
  IntColumn get change => integer().autoIncrement()();

  /// `plan` | `week` | `mark` | `summary`.
  TextColumn get what => text()();

  /// The rest of its name, for as much as it has one.
  TextColumn get planId => text().withDefault(const Constant(''))();
  IntColumn get weekNumber => integer().withDefault(const Constant(0))();
  IntColumn get weekday => integer().withDefault(const Constant(0))();

  DateTimeColumn get changedAt => dateTime()();

  @override
  List<Set<Column<Object>>> get uniqueKeys => <Set<Column<Object>>>[
    {what, planId, weekNumber, weekday},
  ];
}

/// The values of [UnsentChanges.what].
const String unsentPlan = 'plan';
const String unsentWeek = 'week';
const String unsentMark = 'mark';
const String unsentSummary = 'summary';

/// A run's fastest continuous stretch at each of the standard distances —
/// **searched for inside the run, not read off its summary**.
///
/// Rows here are derived from `run_points` at the moment the run finishes, from
/// the same walk over the same trace the distance, the splits and the elevation
/// figures come from. See `best_effort.dart` for the window itself, and
/// ADR-0026 for why the whole run's time is not an acceptable substitute.
///
/// **Absence is the normal state and it carries meaning.** A run with no row
/// for a distance did not contain that distance: it was too short, or it has no
/// trace to search at all because it was typed in by hand or came from Health.
/// Neither is a gap to be filled in later with the run's own time — that would
/// put two different measurements in one column, and nothing reading it back
/// could tell them apart.
///
/// Metric, like everything stored: 21,097.5 m is a half marathon, and the word
/// for it belongs at the display layer (CLAUDE.md rule 4).
@DataClassName('RunBestEffortRow')
class RunBestEfforts extends Table {
  TextColumn get runId => text().references(Runs, #id)();

  /// The record distance, exactly — one of `kRecordDistancesMeters`.
  RealColumn get distanceM => real()();

  IntColumn get durationS => integer()();

  @override
  Set<Column<Object>> get primaryKey => {runId, distanceM};
}
