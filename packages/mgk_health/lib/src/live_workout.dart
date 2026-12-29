import 'live_heart.dart';

/// How long the Health question may hold up a workout: time to read the sheet,
/// and not for ever if iOS never answers.
const Duration kHealthAskLimit = Duration(seconds: 45);

/// The workout session that runs beside one recorded workout.
///
/// **Nothing here throws and nothing here waits without a limit**, and whoever
/// records the workout relies on both. It is on the phone before any of this is
/// asked, so whatever goes wrong ends as a workout with no figures.
abstract interface class LiveWorkout {
  LiveHeart get heart;

  /// Every change of [heart].
  Stream<LiveHeart> get heartChanges;

  Future<void> start();
  Future<void> pause();
  Future<void> resume();

  /// Ends the session and asks for the workout to be saved to Health. Null when
  /// nothing was measured.
  ///
  /// **Figures do not mean it was saved.** Nothing here knows whether it was, so
  /// no screen may say so.
  Future<WorkoutFigures?> finish();

  /// Ends the session and saves nothing.
  Future<void> discard();
}

/// What was measured beside a workout: Health's own figures, or worked out from
/// the live readings when Health gave none. One there was nothing for is null,
/// never 0.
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

  /// The readings that arrived while the workout was counting, oldest first,
  /// for an app that averages a part of it. Not to be stored.
  final List<HeartSample> samples;
}

/// What is asked of Health before a workout begins. Neither throws.
abstract interface class WorkoutWarmUp {
  /// Shows the Health sheet if there is anything on it the person has not been
  /// asked. Does nothing on a phone that cannot run a workout.
  Future<void> ask();

  /// Wakes the sensor, as the count-in starts.
  Future<void> prepare();
}
