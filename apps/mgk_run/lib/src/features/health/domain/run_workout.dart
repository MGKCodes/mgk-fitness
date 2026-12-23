import 'run_heart.dart';

/// The workout session that runs beside one recorded run.
///
/// **Nothing here throws and nothing here waits without a limit**, and the
/// recorder relies on both. The run is on the phone before any of it is asked,
/// so whatever goes wrong ends as a run with no figures.
abstract interface class RunWorkout {
  LiveHeart get heart;

  /// Every change of [heart].
  Stream<LiveHeart> get heartChanges;

  Future<void> start();
  Future<void> pause();
  Future<void> resume();

  /// Ends the session and saves the workout to Health. Null when there are no
  /// figures, for any reason.
  Future<WorkoutFigures?> finish();

  /// Ends the session and saves nothing.
  Future<void> discard();
}

/// What a saved workout came back with. A figure Health had nothing for is
/// null, never 0.
class WorkoutFigures {
  const WorkoutFigures({
    this.averageBpm,
    this.maximumBpm,
    this.activeKilocalories,
    this.samples = const <HeartSample>[],
  });

  final int? averageBpm;
  final int? maximumBpm;
  final double? activeKilocalories;

  /// The readings that arrived while the run was counting, oldest first, for
  /// the average of each split. Dropped once those are worked out.
  final List<HeartSample> samples;
}

/// What the start screen asks of Health before a run begins. Neither throws.
abstract interface class WorkoutWarmUp {
  /// Shows the Health sheet if there is anything on it the runner has not been
  /// asked. Does nothing on a phone that cannot run a workout.
  Future<void> ask();

  /// Wakes the sensor, as the count-in starts.
  Future<void> prepare();
}
