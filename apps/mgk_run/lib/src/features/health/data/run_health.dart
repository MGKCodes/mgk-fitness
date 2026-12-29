import 'package:health/health.dart';
import 'package:mgk_health/mgk_health.dart';

import 'health_read_types.dart';

/// Run's half of the workout channel. Both names are also written in
/// `WorkoutChannel.swift` in `packages/mgk_health`.
const WorkoutChannel runWorkoutChannel = WorkoutChannel(
  methodName: 'com.mgkcodes.fitness.run/workout',
  eventName: 'com.mgkcodes.fitness.run/workout/events',
);

/// This app's own HealthKit source bundle id. Its recordings carry the GPS
/// trace, so they win when the same run is reported by multiple sources.
///
/// **It has to be the real bundle identifier**, because that is what `HKSource`
/// reports and `dedupeWorkouts` is a comparison against it. It said
/// `com.mgkcodes.runio` while the app was built as `com.mgkcodes.fitness.run`,
/// which would have made every one of the app's own workouts look like a
/// stranger's: no preference, so the watch's copy wins and the run in the log
/// loses its GPS trace. Silent, and only in the wild.
const String ownSourceBundleId = 'com.mgkcodes.fitness.run';

/// Health as Run asks for it: Run's channel, and Run's lists of types. The one
/// place they are put together, so no screen can ask for something else.
HealthKitWorkouts runHealthWorkouts({
  Health? health,
  Duration timeout = const Duration(seconds: 20),
}) => HealthKitWorkouts(
  channel: runWorkoutChannel,
  types: kHealthReadTypes,
  writeTypes: kHealthWriteTypes,
  liveWorkoutTypes: kLiveWorkoutTypes,
  ownSourceBundleId: ownSourceBundleId,
  health: health,
  timeout: timeout,
);
