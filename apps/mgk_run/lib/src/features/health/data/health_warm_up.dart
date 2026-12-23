import '../domain/run_workout.dart';
import '../domain/workout_source.dart';
import 'health_kit_workouts.dart';
import 'workout_channel.dart';

/// The real [WorkoutWarmUp].
///
/// A new runner has already answered the Health sheet in the intro. This is for
/// one who set Run up before it could measure heart rate: iOS shows the sheet
/// again only for what has not been asked, so it appears once.
class HealthWarmUp implements WorkoutWarmUp {
  HealthWarmUp({
    WorkoutChannel channel = const WorkoutChannel(),
    WorkoutSource? health,
  }) : _channel = channel,
       _health = health;

  final WorkoutChannel _channel;
  final WorkoutSource? _health;

  @override
  Future<void> ask() async {
    try {
      final live = await _channel.isAvailable().timeout(
        const Duration(seconds: 2),
      );
      if (!live) return;
      // Longer than Health is given elsewhere: a sheet is being read.
      await (_health ?? HealthKitWorkouts(timeout: kHealthAskLimit))
          .requestAccess();
    } on Object {
      // No Health here.
    }
  }

  @override
  Future<void> prepare() async {
    try {
      await _channel.prepare();
    } on Object {
      // The run starts its own session either way.
    }
  }
}
