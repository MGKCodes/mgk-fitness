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

/// Reads [BriefTraining] off the phone, for the turn about to be sent.
///
/// [runs] is the log, newest first. [editor] is asked for the effort the runner
/// gave the last one, and for its splits when it can also read a run in full,
/// which the real one can and a build with no database cannot.
///
/// **Never throws, and one read failing costs only its own part.** A brief is
/// context, not a precondition. No answer here comes from the network: a week
/// not on disk yet is built by rule, as it is when Today draws it.
///
/// **That one case can still wait on the network.** `weekFor` saves the week it
/// has built and then awaits its push to the backup, which has no time limit of
/// its own, so on a bad connection the question waits behind it. It needs a
/// backup the runner agreed to and a week nothing has opened yet, and Today
/// opens each week first, so in practice it is an app left on another tab over
/// a Sunday night.
///
/// The stored run comes back with its route and heart rate. Neither leaves this
/// function, because [BriefTraining] has nowhere to put them.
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
          () => plans.weekFor(
            plan,
            plan.weekOn(plan.hasStartedBy(today) ? today : plan.startDate),
          ),
        );

  // Found by cast, as the shell finds it: writing and reading a run are two
  // interfaces and one object.
  final details = editor is RunDetailSource ? editor as RunDetailSource : null;
  //
  // It reads every point of the route to get at a few splits. There is no read
  // of the splits alone to ask for instead; one belongs on [RunDetailSource].
  final id = runs.isEmpty ? null : runs.first.id;
  final run = id == null ? null : await attempt(() => details?.runDetail(id));
  final draft = id == null ? null : await attempt(() => editor?.draftOf(id));

  return BriefTraining(
    week: week,
    lastRunSplits: run?.splits ?? const <RunSplit>[],
    lastRunEffort: draft?.rpe,
  );
}
