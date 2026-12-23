import 'package:health/health.dart';

/// **Every Health type this app reads, in one list, because the permission
/// request and the reads must not be allowed to drift apart.**
///
/// iOS grants read access per type, at the one moment the sheet is shown, and
/// then never mentions it again: a type left out of the request is not an
/// error, it is a query that quietly returns nothing forever. That is
/// indistinguishable from a runner who declined and from a phone with no data
/// (CLAUDE.md rule 6), so the failure has no symptom at all — which is exactly
/// why the list lives here and not inline at either call site.
///
/// Adding a type to this list widens the sheet the runner is shown, so it is a
/// product decision as much as a technical one. Nothing belongs here that the
/// app does not actually put on a screen.
///
/// The write side is here too, for the same reason: [kHealthWriteTypes].
///
/// - `STEPS` — the one figure on a run summary that a GPS trace cannot produce.
///   Strava's summary for the same 10 km carried 8,468 of them and ours carried
///   nothing, which is what put this here. Cadence on the summary is derived
///   from it.
/// - `HEART_RATE` and `ACTIVE_ENERGY_BURNED` — read live from the workout that
///   runs beside a recorded run (`WorkoutChannel.swift`), and shown on the run.
/// - `WORKOUT` — saved. Read access is asked for with it because Apple's page
///   for AirPods says an app needs both before they measure heart rate; nothing
///   reads one back. **Not an import**: runs from a watch are not brought into the log, and it was off
///   this list from 2026-09-29 until 2.0.0 because asking for that was a
///   promise nothing kept.
const List<HealthDataType> kHealthReadTypes = <HealthDataType>[
  HealthDataType.STEPS,
  HealthDataType.HEART_RATE,
  HealthDataType.ACTIVE_ENERGY_BURNED,
  HealthDataType.WORKOUT,
];

/// The one thing Run saves to Health: the workout a recorded run was.
const Set<HealthDataType> kHealthWriteTypes = <HealthDataType>{
  HealthDataType.WORKOUT,
};

/// What only a phone that can run a live workout uses, and so what the others
/// are not asked for.
const Set<HealthDataType> kLiveWorkoutTypes = <HealthDataType>{
  HealthDataType.HEART_RATE,
  HealthDataType.ACTIVE_ENERGY_BURNED,
  HealthDataType.WORKOUT,
};

/// The types to ask for on this phone.
List<HealthDataType> healthTypesToAsk({required bool liveWorkouts}) =>
    <HealthDataType>[
      for (final type in kHealthReadTypes)
        if (liveWorkouts || !kLiveWorkoutTypes.contains(type)) type,
    ];

/// The access to ask for with [types], one for one.
///
/// Built from the list rather than written out beside it, because the plugin
/// throws `ArgumentError` when the two lengths disagree — so a type added above
/// and forgotten here would turn the app's Health permission moment into a
/// crash.
List<HealthDataAccess> healthAccessFor(List<HealthDataType> types) =>
    <HealthDataAccess>[
      for (final type in types)
        kHealthWriteTypes.contains(type)
            ? HealthDataAccess.READ_WRITE
            : HealthDataAccess.READ,
    ];
