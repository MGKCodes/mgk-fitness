import 'package:health/health.dart';

/// **Every Health type Lift asks for, in one list, because it is the list
/// iOS shows the lifter.**
///
/// So adding one is a product decision before it is a technical one, and
/// nothing belongs here that no screen shows. The other direction fails
/// without a symptom: iOS grants reading per type, at the one moment its sheet
/// is up, and a type left out is a reading that never comes, which looks the
/// same as a lifter who said no.
///
/// - `HEART_RATE` and `ACTIVE_ENERGY_BURNED`: read live from the workout that
///   runs beside a session (`WorkoutChannel.swift`), and shown on the session.
/// - `WORKOUT`: saved. Reading is asked for with it because Apple's page for
///   AirPods says an app needs both before they measure heart rate. Nothing
///   reads one back, and Lift imports nobody's other workouts.
///
/// No steps: Run asks for them, and there is nothing in Lift to put them on.
/// No body weight either, which the first drawing had and no screen does.
const List<HealthDataType> kHealthReadTypes = <HealthDataType>[
  HealthDataType.HEART_RATE,
  HealthDataType.ACTIVE_ENERGY_BURNED,
  HealthDataType.WORKOUT,
];

/// The one thing Lift saves to Health: the workout a session was.
const Set<HealthDataType> kHealthWriteTypes = <HealthDataType>{
  HealthDataType.WORKOUT,
};

/// What only a phone that can run a live workout uses. All of it, so a phone
/// that cannot is asked for nothing.
const Set<HealthDataType> kLiveWorkoutTypes = <HealthDataType>{
  HealthDataType.HEART_RATE,
  HealthDataType.ACTIVE_ENERGY_BURNED,
  HealthDataType.WORKOUT,
};
