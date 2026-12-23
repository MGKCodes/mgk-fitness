import '../../history/domain/run_writer.dart';
import '../../recording/domain/run_split.dart';
import '../../recording/domain/run_summary.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import 'plan_repository.dart';

/// What `CoachBrief.write` needs beyond the log and the plan: the week's
/// sessions, and how the last run went.
class BriefTraining {
  const BriefTraining({
    this.week,
    this.lastRunSplits = const <RunSplit>[],
    this.lastRunEffort,
  });

  final TrainingWeek? week;
  final List<RunSplit> lastRunSplits;

  /// Out of 10, or null when the runner gave none.
  final int? lastRunEffort;
}

/// How long a question waits for the week before it goes without it.
///
/// The read is a few rows off the phone, so one that has taken three seconds is
/// waiting on something else. Long enough for a slow phone that is busy, and
/// short enough beside the seconds an answer takes anyway.
const Duration briefWeekTimeout = Duration(seconds: 3);

/// Reads [BriefTraining] off the phone, for the turn about to be sent.
///
/// [runs] is the log, newest first. [editor] is asked for the effort the runner
/// gave the last one, and for its splits when it can also read a run back,
/// which the real one can and a build with no database cannot.
///
/// **Never throws, and one read failing costs only its own part.** A brief is
/// context, not a precondition. No answer here comes from the network: a week
/// not on disk yet is built by rule, as it is when Today draws it.
///
/// **The week is not waited for past [briefWeekTimeout].** `weekFor` saves a
/// week it had to build and then awaits its push to the backup, which has no
/// time limit of its own. It is left to finish behind the question, so the week
/// is on disk for the next one.
///
/// The splits are read on their own. The run's route is never loaded.
Future<BriefTraining> loadBriefTraining({
  required PlanRepository plans,
  required StoredPlan? plan,
  required List<RunSummary> runs,
  RunWriter? editor,
  DateTime? now,
}) async {
  final today = now ?? DateTime.now();

  Future<T?> attempt<T>(Future<T?>? Function() read) async {
    try {
      return await read();
    } catch (_) {
      return null; // Not logged: what failed to load is health data.
    }
  }

  final week = plan == null || plan.hasEndedBy(today)
      ? null
      : await attempt(
          // `timeout` stops the waiting and not the work, and swallows an error
          // that arrives after it.
          () => plans
              .weekFor(
                plan,
                plan.weekOn(plan.hasStartedBy(today) ? today : plan.startDate),
              )
              .timeout(briefWeekTimeout),
        );

  // Found by cast, as the shell finds it: writing and reading a run are two
  // interfaces and one object.
  final details = editor is RunDetailSource ? editor as RunDetailSource : null;
  final id = runs.isEmpty ? null : runs.first.id;
  final splits = id == null ? null : await attempt(() => details?.splitsOf(id));
  final draft = id == null ? null : await attempt(() => editor?.draftOf(id));

  return BriefTraining(
    week: week,
    lastRunSplits: splits ?? const <RunSplit>[],
    lastRunEffort: draft?.rpe,
  );
}
