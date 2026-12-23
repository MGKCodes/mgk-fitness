import 'package:mgk_units/mgk_units.dart';

import '../../history/domain/run_writer.dart';
import '../../profile/domain/runner_stats.dart';
import '../../recording/domain/run_split.dart';
import '../../recording/domain/run_summary.dart';
import '../domain/coach_lookup.dart';
import '../domain/coach_lookup_answers.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import '../domain/training_prose.dart' show runsOn;
import 'plan_repository.dart';

/// How long one lookup may read for. A few rows off the phone, so one that has
/// taken this long is waiting on something else.
const Duration lookupReadTimeout = Duration(seconds: 5);

/// Answers the coach's lookups from what is on this phone.
///
/// **Builds no week, and reaches no network.** A plan week that was never
/// written is said to be missing rather than built: the first week stored for a
/// slot is the one the runner trains, and a question must not be what decides
/// it. The one thing it can write is what every screen's read of a week can:
/// the steps of sessions stored before 2.0.0, worked out as they are loaded and
/// kept on this phone ([PlanRepository.storedWeek]).
///
/// **Never throws.** What will not load is answered with [lookupUnreadable], so
/// the turn goes on and the coach can say so. Nothing here logs: what failed to
/// load is health data.
class CoachLookupReader {
  const CoachLookupReader({
    required this.plans,
    this.runs,
    this.editor,
    this.unit = UnitSystem.metric,
  });

  final PlanRepository plans;

  /// The log, the same one the brief is written from. Null in a build with no
  /// database, which has no runs.
  final Future<List<RunSummary>> Function()? runs;

  /// Asked for a run's effort, and for its splits when it can also read a run
  /// back. See `loadBriefTraining`.
  final RunWriter? editor;

  final UnitSystem unit;

  /// The answer to [lookup]. [today] is the day the runner asked on, and does
  /// not move while the turn lasts.
  Future<LookupAnswer> answer(CoachLookup lookup, DateTime today) async {
    try {
      return await _answer(lookup, today).timeout(lookupReadTimeout);
    } catch (_) {
      return const LookupAnswer(lookupUnreadable, looked: false);
    }
  }

  Future<LookupAnswer> _answer(CoachLookup lookup, DateTime today) async {
    final log = await runs?.call() ?? const <RunSummary>[];
    switch (lookup) {
      case DayLookup(:final date):
        return LookupAnswer(await _day(date, runsOn(date, log), today));
      case RunsBetween(:final from, :final to):
        final text = rangeAnswer(
          from: from,
          to: to,
          runs: log,
          today: today,
          // Not read for a range given by the week, which does not say them.
          efforts: isListedRange(from, to)
              ? await _efforts(<RunSummary>[
                  for (final run in log)
                    if (daysBetweenDates(from, run.startedAt) >= 0 &&
                        daysBetweenDates(run.startedAt, to) >= 0)
                      run,
                ])
              : const <String, int>{},
          unit: unit,
        );
        return LookupAnswer(text);
      case WeekLookup(:final week):
        final plan = await plans.load();
        final slot = plan?.skeleton.weeks.elementAtOrNull(week - 1);
        final text = weekAnswer(
          number: week,
          plan: plan,
          sessions: plan == null || slot == null
              ? null
              : await plans.storedWeek(plan, slot),
          runs: log,
          today: today,
          unit: unit,
        );
        return LookupAnswer(text, looked: slot != null);
      case RecordsLookup():
        return LookupAnswer(
          recordsAnswer(RunnerStats.from(log, now: today), unit: unit),
        );
    }
  }

  Future<String> _day(
    DateTime date,
    List<RunSummary> ran,
    DateTime today,
  ) async {
    // The runs are the answer. What was set is worth less, so not being able
    // to read it is said and does not lose them.
    StoredPlan? plan;
    TrainingWeek? week;
    var planUnread = false;
    try {
      plan = await plans.load();
      if (plan != null &&
          plan.hasStartedBy(date) &&
          !plan.hasEndedBy(date) &&
          keepsWhatWasSet(plan, date, today)) {
        week = await plans.storedWeek(plan, plan.weekOn(date));
      }
    } catch (_) {
      planUnread = true;
    }
    return dayAnswer(
      date: date,
      ran: <RunAsAsked>[for (final run in ran) await _detail(run)],
      today: today,
      plan: plan,
      week: week,
      planUnread: planUnread,
      unit: unit,
    );
  }

  /// [run] with its splits and effort, each left out when it will not load. The
  /// route is never read.
  Future<RunAsAsked> _detail(RunSummary run) async {
    final id = run.id;
    final editor = this.editor;
    if (id == null || editor == null) return RunAsAsked(run);
    var splits = const <RunSplit>[];
    try {
      if (editor case final RunDetailSource details) {
        splits = await details.splitsOf(id);
      }
    } catch (_) {
      // Said with less.
    }
    return RunAsAsked(run, splits: splits, effort: await _effortOf(id));
  }

  Future<Map<String, int>> _efforts(List<RunSummary> runs) async {
    final read = await Future.wait(<Future<(String, int?)>>[
      for (final run in runs)
        if (run.id case final String id)
          _effortOf(id).then((effort) => (id, effort)),
    ]);
    return <String, int>{for (final (id, effort) in read) id: ?effort};
  }

  /// Out of 10, or null when none was given or it will not load.
  Future<int?> _effortOf(String id) async {
    try {
      return (await editor?.draftOf(id))?.rpe;
    } catch (_) {
      return null;
    }
  }
}
