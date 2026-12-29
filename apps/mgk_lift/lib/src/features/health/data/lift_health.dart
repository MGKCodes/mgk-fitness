import 'package:health/health.dart';
import 'package:mgk_health/mgk_health.dart';

import '../domain/health_access.dart';
import 'health_types.dart';
import 'local_health_answer.dart';

/// Lift's half of the workout channel. Both names are also written in
/// `WorkoutChannel.swift` in `packages/mgk_health`.
const WorkoutChannel liftWorkoutChannel = WorkoutChannel(
  methodName: 'com.mgkcodes.fitness.lift/workout',
  eventName: 'com.mgkcodes.fitness.lift/workout/events',
);

/// Lift's own HealthKit source: the bundle identifier it is built with, which
/// is still Liftio's. `HKSource` reports that and nothing else, so any other
/// string would make Lift's own workouts look like a stranger's.
const String ownSourceBundleId = 'com.mgkcodes.liftio';

/// Health as Lift asks for it: Lift's channel and Lift's lists. The one place
/// they are put together, so no screen can ask for something else.
HealthKitWorkouts liftHealthWorkouts({
  Health? health,
  Duration timeout = kHealthAskLimit,
}) => HealthKitWorkouts(
  channel: liftWorkoutChannel,
  types: kHealthReadTypes,
  writeTypes: kHealthWriteTypes,
  liveWorkoutTypes: kLiveWorkoutTypes,
  ownSourceBundleId: ownSourceBundleId,
  health: health,
  timeout: timeout,
);

/// The iOS question. Given longer than Health is elsewhere, because a sheet is
/// being read.
HealthWarmUp liftHealthWarmUp({Health? health}) => HealthWarmUp(
  channel: liftWorkoutChannel,
  health: liftHealthWorkouts(health: health),
);

HealthAccess liftHealthAccess({Health? health, HealthAnswerStore? store}) =>
    HealthAccess(
      isAvailable: liftWorkoutChannel.isAvailable,
      warmUp: liftHealthWarmUp(health: health),
      store: store ?? LocalHealthAnswer(),
    );

/// The workout for one session. Never used for a second.
LiveWorkout liftWorkout() => ChannelWorkout(channel: liftWorkoutChannel);
