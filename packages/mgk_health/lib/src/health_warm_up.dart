import 'live_workout.dart';
import 'workout_channel.dart';
import 'workout_source.dart';

/// The real [WorkoutWarmUp].
///
/// Somebody new may already have answered the Health sheet when they set the app
/// up. This is for one who did that before it could measure heart rate: iOS
/// shows the sheet again only for what has not been asked, so it appears once.
class HealthWarmUp implements WorkoutWarmUp {
  HealthWarmUp({required WorkoutChannel channel, required WorkoutSource health})
    : _channel = channel,
      _health = health;

  final WorkoutChannel _channel;

  /// Give it [kHealthAskLimit]: longer than Health is given elsewhere, because
  /// a sheet is being read.
  final WorkoutSource _health;

  @override
  Future<void> ask() async {
    try {
      final live = await _channel.isAvailable().timeout(
        const Duration(seconds: 2),
      );
      if (!live) return;
      await _health.requestAccess();
    } on Object {
      // No Health here.
    }
  }

  @override
  Future<void> prepare() async {
    try {
      await _channel.prepare();
    } on Object {
      // The workout starts its own session either way.
    }
  }
}
