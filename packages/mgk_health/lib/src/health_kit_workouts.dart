import 'dart:async';

import 'package:health/health.dart';

import 'health_permission.dart';
import 'health_workout.dart';
import 'workout_channel.dart';
import 'workout_dedup.dart';
import 'workout_source.dart';

/// Workouts read from Apple Health (and Health Connect on Android).
///
/// **Everything here fails to empty.** A denied read, a platform without
/// Health, a plugin throwing on an OS that does not implement a type — all of
/// them produce "no workouts", because iOS makes a refusal indistinguishable
/// from an absence and the app is told to design for absence rather than
/// invent an error state.
///
/// **Nothing here logs a value.** Health data is special-category data: the
/// counts below are safe to print, the contents are not, and a stack trace
/// carrying somebody's workout is a data leak in a log file.
class HealthKitWorkouts implements WorkoutSource {
  HealthKitWorkouts({
    required WorkoutChannel channel,
    required this.types,
    required this.writeTypes,
    required this.liveWorkoutTypes,
    required this.ownSourceBundleId,
    Health? health,
    this.timeout = const Duration(seconds: 20),
  }) : assert(
         writeTypes.every(types.contains),
         'a type to write that is not in types is never asked for',
       ),
       _injected = health,
       _channel = channel;

  final Health? _injected;

  /// Built on first use: an app makes one of these as it starts, and nothing
  /// should touch a plugin just by existing.
  late final Health _health = _injected ?? Health();
  final WorkoutChannel _channel;

  /// Every type the app reads or writes, which is what [requestAccess] asks
  /// for.
  final List<HealthDataType> types;

  /// Those of [types] the app also writes.
  final Set<HealthDataType> writeTypes;

  /// Those of [types] only a live workout uses, so a phone that cannot run one
  /// is not asked for them.
  final Set<HealthDataType> liveWorkoutTypes;

  /// The app's own bundle identifier, whose copy of a workout wins.
  final String ownSourceBundleId;

  /// Health can block indefinitely on a device with a large store or a stalled
  /// daemon. Same reasoning as the coach's deadline: a call with no bound is a
  /// screen with no way out.
  final Duration timeout;

  bool _configured = false;

  /// What this class *queries* — workouts, and nothing else. Distance and
  /// energy ride on the workout itself, so asking for those quantity types
  /// separately would be reading data twice.
  ///
  /// Nothing calls [since]. An app asks for `WORKOUT` so it can save its own,
  /// and an import would have to say so to the person first.
  ///
  /// Deliberately not the same list as [types], which is what [requestAccess]
  /// asks *permission* for. iOS grants read access once per type at the one
  /// moment the sheet appears — so the request has to cover every type the app
  /// will ever read, while each query stays narrow.
  static const List<HealthDataType> _queried = <HealthDataType>[
    HealthDataType.WORKOUT,
  ];

  Future<void> _configure() async {
    if (_configured) return;
    await _health.configure();
    _configured = true;
  }

  /// **The app's one Health permission moment, for everything it reads.**
  ///
  /// It asks for [types], not [_queried]. A second sheet later — at the end of
  /// a first workout — would be a permission prompt arriving at the worst
  /// possible moment, in front of somebody who has just stopped and wants to
  /// see their numbers. One ask, covering everything (Run's ADR-0019). Somebody
  /// who was asked before a type was added is asked once more, for what is new,
  /// before a workout (`HealthWarmUp`).
  @override
  Future<bool> requestAccess() async {
    try {
      await _configure();
      final asked = healthTypesToAsk(
        types,
        liveWorkoutTypes: liveWorkoutTypes,
        liveWorkouts: await _liveWorkouts(),
      );
      return await _health
          .requestAuthorization(
            asked,
            permissions: healthAccessFor(asked, writeTypes: writeTypes),
          )
          .timeout(timeout);
    } on Object {
      // Includes the platform simply not having Health. Not an error worth
      // showing: the screen that asked will carry on with no workouts.
      return false;
    }
  }

  Future<bool> _liveWorkouts() async {
    try {
      return await _channel.isAvailable().timeout(const Duration(seconds: 2));
    } on Object {
      return false; // Android, or a build with no iPhone half.
    }
  }

  @override
  Future<List<HealthWorkout>> since(DateTime from) async {
    List<HealthDataPoint> points;
    try {
      await _configure();
      points = await _health
          .getHealthDataFromTypes(
            types: _queried,
            startTime: from,
            endTime: DateTime.now(),
          )
          .timeout(timeout);
    } on Object {
      return const <HealthWorkout>[];
    }

    final workouts = <HealthWorkout>[
      for (final HealthDataPoint p in points)
        if (_toWorkout(p) case final HealthWorkout w) w,
    ];

    // Deduplicated here rather than by the caller, so there is one place where
    // "the same workout reported three times" is dealt with and no way to read this
    // source and forget to.
    return dedupeWorkouts(workouts, preferredSourceBundleId: ownSourceBundleId);
  }

  HealthWorkout? _toWorkout(HealthDataPoint p) {
    final value = p.value;
    if (value is! WorkoutHealthValue) return null;
    return HealthWorkout(
      // On iOS this is the HKSource bundle identifier, which is the whole basis
      // of deduplication — see workout_dedup.dart.
      sourceBundleId: p.sourceId,
      start: p.dateFrom,
      end: p.dateTo,
      distanceMeters: metresFrom(
        value.totalDistance,
        value.totalDistanceUnit?.name,
      ),
      energyKcal: kcalFrom(
        value.totalEnergyBurned,
        value.totalEnergyBurnedUnit?.name,
      ),
      externalId: p.uuid,
    );
  }
}
