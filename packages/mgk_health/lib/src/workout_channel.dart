import 'package:flutter/services.dart';

/// The calls and events of an app's native half, and nothing more. What each
/// one answers is in README.md, from this package's `WorkoutChannel.swift`.
///
/// These can throw, on every platform but iOS and on any refusal. Only the
/// other classes here call them, and those do not.
class WorkoutChannel {
  const WorkoutChannel({required this.methodName, required this.eventName});

  /// The app's own two names. Both are also written in `WorkoutChannel.swift`,
  /// in that app's `WorkoutChannelConfiguration`.
  final String methodName;
  final String eventName;

  MethodChannel get methods => MethodChannel(methodName);
  EventChannel get eventChannel => EventChannel(eventName);

  /// Whether this phone can run a live workout: iOS 26 or later, with Health.
  Future<bool> isAvailable() async =>
      await methods.invokeMethod<bool>('isAvailable') ?? false;

  Future<void> prepare() => methods.invokeMethod<void>('prepare');
  Future<void> start() => methods.invokeMethod<void>('start');
  Future<void> pause() => methods.invokeMethod<void>('pause');
  Future<void> resume() => methods.invokeMethod<void>('resume');
  Future<void> discard() => methods.invokeMethod<void>('discard');

  /// Ends a session iOS kept alive after the app was closed mid-workout.
  Future<void> endLeftover() => methods.invokeMethod<void>('endLeftover');

  /// Ends the session and answers with what Health collected. The save goes on
  /// after the answer, and nothing says how it went.
  Future<Map<Object?, Object?>?> end() =>
      methods.invokeMethod<Map<Object?, Object?>>('end');

  Stream<Object?> get events => eventChannel.receiveBroadcastStream();
}
