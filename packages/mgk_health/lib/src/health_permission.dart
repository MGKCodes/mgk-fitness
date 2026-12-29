import 'package:health/health.dart';

/// The types to ask for on this phone: [types], without those in
/// [liveWorkoutTypes] when the phone cannot run a live workout.
///
/// **The lists are the app's.** A type on the list widens the sheet a person is
/// shown, so which ones are there is that app's product decision, and one left
/// off has no symptom: iOS answers a type that was never asked for with nothing,
/// for the life of the install.
List<HealthDataType> healthTypesToAsk(
  List<HealthDataType> types, {
  required Set<HealthDataType> liveWorkoutTypes,
  required bool liveWorkouts,
}) => <HealthDataType>[
  for (final type in types)
    if (liveWorkouts || !liveWorkoutTypes.contains(type)) type,
];

/// The access to ask for with [types], one for one: read and write for those in
/// [writeTypes], read for the rest.
///
/// Built from the list rather than written out beside it, because the plugin
/// throws `ArgumentError` when the two lengths disagree — so a type added to an
/// app's list and forgotten here would turn its Health permission moment into a
/// crash.
List<HealthDataAccess> healthAccessFor(
  List<HealthDataType> types, {
  required Set<HealthDataType> writeTypes,
}) => <HealthDataAccess>[
  for (final type in types)
    writeTypes.contains(type)
        ? HealthDataAccess.READ_WRITE
        : HealthDataAccess.READ,
];
