import 'package:flutter/services.dart';

/// The calls and events of `WorkoutChannel.swift`, and nothing more.
///
/// These can throw, on every platform but iOS and on any refusal. Only
/// `ChannelRunWorkout` and `HealthWarmUp` call them, and they do not.
class WorkoutChannel {
  const WorkoutChannel();

  /// Both names are also written in `WorkoutChannel.swift`.
  static const MethodChannel methods = MethodChannel(
    'com.mgkcodes.fitness.run/workout',
  );
  static const EventChannel eventChannel = EventChannel(
    'com.mgkcodes.fitness.run/workout/events',
  );

  /// Whether this phone can run a live workout: iOS 26 or later, with Health.
  Future<bool> isAvailable() async =>
      await methods.invokeMethod<bool>('isAvailable') ?? false;

  Future<void> prepare() => methods.invokeMethod<void>('prepare');
  Future<void> start() => methods.invokeMethod<void>('start');
  Future<void> pause() => methods.invokeMethod<void>('pause');
  Future<void> resume() => methods.invokeMethod<void>('resume');
  Future<void> discard() => methods.invokeMethod<void>('discard');

  /// Ends a session iOS kept alive after the app was closed mid-run.
  Future<void> endLeftover() => methods.invokeMethod<void>('endLeftover');

  /// Ends the session and answers with what Health collected. The save goes on
  /// after the answer, and nothing says how it went.
  Future<Map<Object?, Object?>?> end() =>
      methods.invokeMethod<Map<Object?, Object?>>('end');

  Stream<Object?> get events => eventChannel.receiveBroadcastStream();
}
