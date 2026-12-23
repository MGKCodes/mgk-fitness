import 'pace_model.dart';

/// Training block phases (the arc of a plan).
enum Phase { base, build, peak, taper }

/// The kind of a planned session.
///
/// **[strength] is deliberately empty of prescription.** Runio plans running;
/// what a strength session contains is Liftio's job, and duplicating it here
/// would give a runner two apps disagreeing about the same workout. The plan
/// says *when*, not *what* — see docs/decisions/0010-strength-sessions-not-prescribed.md.
///
/// There is no `treadmill` kind, and there should not be: a treadmill is a
/// *venue*, not a session. A 6 km easy run is the same session indoors or out,
/// and a plan that prescribed the machine would be telling the runner something
/// it has no business deciding.
enum SessionKind {
  rest,
  recovery,
  easy,
  long,
  marathonPace,
  threshold,
  interval,

  /// A fixed distance run at race effort, repeated — a parkrun, a weekly mile.
  ///
  /// Its own kind because calling it a threshold session gives a runner the
  /// wrong instruction: threshold is an effort you could hold for about an
  /// hour, and nobody runs their parkrun that way. It is also the thing a
  /// runner without a race measures themselves by, which is why a
  /// [PlanShape.rhythm] revolves around one.
  timeTrial,
  strength;

  /// Quality sessions that stress the runner and must not land on consecutive
  /// days.
  bool get isHard => this == threshold || this == interval || this == timeTrial;

  /// Whether this session contributes to running volume.
  ///
  /// Strength is a session but not a run: counting it would put a zero into
  /// every weekly total, make it eligible to be the "long run", and spend one of
  /// the runner's stated running days on a session they do in a gym.
  bool get isRun => this != rest && this != strength;

  /// Sessions that occupy a day without adding kilometres.
  bool get isSupport => this == strength;
}

/// One week of the **skeleton** — the arc, generated once at plan creation and
/// shown to the user in full (docs/architecture/plan-generation.md).
class SkeletonWeek {
  const SkeletonWeek({
    required this.index,
    required this.phase,
    required this.volumeMeters,
    required this.longRunMeters,
    this.isDeload = false,
    this.easyOnly = false,
  });

  /// 1-based position in the plan.
  final int index;
  final Phase phase;
  final double volumeMeters;
  final double longRunMeters;
  final bool isDeload;

  /// Whether this is a base week ahead of the build, which holds easy running
  /// and nothing harder (ADR-0053).
  ///
  /// **Not stored.** It is worked out again when a plan is loaded, from its
  /// length and its volumes (`markBaseWeeks` in `plan_builder.dart`).
  final bool easyOnly;

  /// What this week asks for outside its long run.
  ///
  /// The running a race week holds ahead of the race: the race takes the long
  /// run's place, so the week is judged against what is left (ADR-0044).
  double get beforeRaceMeters =>
      volumeMeters > longRunMeters ? volumeMeters - longRunMeters : 0;
}

/// The longest build a race plan has. A race further off than this gets base
/// weeks first (ADR-0053).
const int kBuildWeeks = 24;

/// How many base weeks a new race plan of [totalWeeks] has ahead of the build.
///
/// **Not to be asked of a stored plan.** One the model laid out before 2.0.0
/// could be any length, and has no base weeks however long it is.
int baseWeeksIn(int totalWeeks) =>
    totalWeeks > kBuildWeeks ? totalWeeks - kBuildWeeks : 0;

/// The full skeleton — the sequence of weeks.
class PlanSkeleton {
  const PlanSkeleton({required this.weeks});

  final List<SkeletonWeek> weeks;
}

/// One session in a generated week. [weekday] is `DateTime.monday`..`sunday`.
class PlannedSession {
  const PlannedSession({
    required this.weekday,
    required this.kind,
    this.distanceMeters = 0,
    this.label,
    this.steps = const <SessionStep>[],
  });

  final int weekday;
  final SessionKind kind;
  final double distanceMeters;

  /// What the runner calls this one, when they call it something.
  ///
  /// "parkrun" beats "Time trial 5.0 km" on their own week, for the same reason
  /// ADR-0010 keeps a strength session unprescribed: the plan's job is to say
  /// when, in the runner's language, not to rename what they already do.
  final String? label;

  /// What the session is made of, in the order it is run.
  ///
  /// Derived in Dart from [kind], [distanceMeters] and the runner's paces, and
  /// never proposed by the model (`session_steps.dart`).
  ///
  /// **Empty is a real answer.** A rest day and a strength day have none, and
  /// neither does a session stored before 2.0.0. Whatever reads this falls back
  /// to the kind and the distance, which are always there.
  final List<SessionStep> steps;
}

/// What a step is for.
enum StepRole {
  warmUp,
  work,

  /// The easy jog between reps. Only ever the second half of a [RepeatStep].
  recovery,
  coolDown,

  /// The whole session as one block, with nothing before or after it.
  steady,
}

/// One entry in [PlannedSession.steps]: a [SingleStep] or a [RepeatStep].
sealed class SessionStep {
  const SessionStep();
}

/// A stretch of running with one effort, for a distance **or** a time.
///
/// The two constructors are the only way to make one, so a step can never have
/// both or neither.
///
/// Two steps with the same values are equal, so a stored step can be compared
/// with the one that was written.
final class SingleStep extends SessionStep {
  const SingleStep.distance({
    required this.role,
    required double meters,
    required this.effort,
    this.pace,
  }) : distanceMeters = meters,
       duration = null,
       estimatedMeters = null;

  const SingleStep.time({
    required this.role,
    required Duration this.duration,
    required double this.estimatedMeters,
    required this.effort,
    this.pace,
  }) : distanceMeters = null;

  final StepRole role;

  /// How far, or null when the step is timed.
  final double? distanceMeters;

  /// How long, or null when the step is measured.
  final Duration? duration;

  /// How much ground a timed step was counted as covering when it was derived,
  /// or null when the step is measured.
  ///
  /// Kept on the step because it depends on the runner's easy pace that day.
  /// Worked out again later, at a newer pace, the steps of an old session would
  /// stop adding up to it. For arithmetic only, never shown as a distance.
  final double? estimatedMeters;

  /// How far this step counts for in its session's distance.
  double get countedMeters => distanceMeters ?? estimatedMeters!;

  /// How hard, as the kind of session that is run at that effort.
  ///
  /// A warm-up is [SessionKind.easy]. Reusing the kind means the name, the cue
  /// and the feel all come from `effortFor`, and a step cannot describe an
  /// effort in different words from the rest of the app.
  final SessionKind effort;

  /// The range to run it in, or null when the runner's paces are not known.
  final PaceBand? pace;

  @override
  bool operator ==(Object other) =>
      other is SingleStep &&
      other.role == role &&
      other.distanceMeters == distanceMeters &&
      other.duration == duration &&
      other.estimatedMeters == estimatedMeters &&
      other.effort == effort &&
      other.pace == pace;

  @override
  int get hashCode => Object.hash(
    role,
    distanceMeters,
    duration,
    estimatedMeters,
    effort,
    pace,
  );
}

/// [work] then [recovery], [count] times over: "4 x 1 km, 90 second jog".
///
/// Kept as one entry rather than eight so a screen can draw it as one row and
/// still say "rep 3 of 4". `expandSteps` writes it out for a screen that
/// follows the run.
final class RepeatStep extends SessionStep {
  const RepeatStep({
    required this.count,
    required this.work,
    required this.recovery,
  });

  final int count;
  final SingleStep work;
  final SingleStep recovery;

  @override
  bool operator ==(Object other) =>
      other is RepeatStep &&
      other.count == count &&
      other.work == work &&
      other.recovery == recovery;

  @override
  int get hashCode => Object.hash(count, work, recovery);
}

/// A **generated week** — seven sessions tied to their [skeletonIndex] slot,
/// generated one week ahead (docs/architecture/plan-generation.md).
class TrainingWeek {
  const TrainingWeek({
    required this.skeletonIndex,
    required this.sessions,
    this.provisional = false,
  });

  final int skeletonIndex;
  final List<PlannedSession> sessions;

  /// True when this week was filled deterministically from the skeleton (the
  /// fallback after two failed generations) rather than generated — surfaced to
  /// the runner and regenerated when possible (plan-generation.md).
  final bool provisional;

  Iterable<PlannedSession> get runs => sessions.where((s) => s.kind.isRun);

  /// Sessions that occupy a day without adding kilometres — strength work.
  Iterable<PlannedSession> get support =>
      sessions.where((s) => s.kind.isSupport);

  /// The run scheduled on [weekday] (`DateTime.monday`..`sunday`), or null for a
  /// rest day.
  PlannedSession? runOn(int weekday) {
    for (final s in runs) {
      if (s.weekday == weekday) return s;
    }
    return null;
  }

  /// Anything scheduled on [weekday] — a run, or strength on a day with no run.
  ///
  /// A run wins when a day carries both, since the run is what the day's
  /// distance and pace belong to.
  PlannedSession? sessionOn(int weekday) =>
      runOn(weekday) ?? support.where((s) => s.weekday == weekday).firstOrNull;

  double get volumeMeters =>
      runs.fold<double>(0, (sum, s) => sum + s.distanceMeters);

  double get longRunMeters => runs.isEmpty
      ? 0
      : runs.map((s) => s.distanceMeters).reduce((a, b) => a > b ? a : b);
}
