import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:mgk_health/mgk_health.dart';
import 'package:mgk_run/src/features/health/data/health_read_types.dart';

/// **A Health type left out of the permission request has no symptom.**
///
/// iOS grants read access per type, once, at the moment the sheet is shown, and
/// then never mentions it again — a type that was never asked for is not an
/// error, it is a query that returns nothing for the life of the install. That
/// is indistinguishable from a runner who declined and from a phone with no
/// data (CLAUDE.md rule 6), so nothing on any screen would ever look wrong.
/// These are the assertions that stand in for the symptom.
void main() {
  test('every type the app reads is a type the app asks permission for', () {
    // Steps, read over a finished run's window — the figure Strava had for the
    // 23 Aug 10 km (8,468) and this app had no way to produce, because a GPS
    // trace cannot count them.
    expect(kHealthReadTypes, contains(HealthDataType.STEPS));
  });

  test('what a live workout needs is asked for only where one can run', () {
    // Apple's page for AirPods asks an app to read heart rate and to read and
    // record workouts. A phone below iOS 26, and every Android phone, does none
    // of it yet, so it is not asked to agree to it.
    expect(_asked(liveWorkouts: true), <HealthDataType>[
      HealthDataType.STEPS,
      HealthDataType.HEART_RATE,
      HealthDataType.ACTIVE_ENERGY_BURNED,
      HealthDataType.WORKOUT,
    ]);
    expect(_asked(liveWorkouts: false), <HealthDataType>[HealthDataType.STEPS]);
  });

  test('the only thing Run may write is the workout', () {
    // One for one with the types: the plugin throws ArgumentError when the two
    // lists differ in length, which would turn the permission moment into a
    // crash.
    final types = _asked(liveWorkouts: true);
    final access = healthAccessFor(types, writeTypes: kHealthWriteTypes);
    expect(access, hasLength(types.length));
    for (var i = 0; i < types.length; i++) {
      expect(
        access[i],
        types[i] == HealthDataType.WORKOUT
            ? HealthDataAccess.READ_WRITE
            : HealthDataAccess.READ,
        reason: types[i].name,
      );
    }
  });

  test('nothing is requested that no screen shows', () {
    // The sheet a runner is shown is a product surface, not a convenience. A
    // type earns its place by appearing somewhere: steps, heart rate and
    // energy on a run, and the workout Run itself saves.
    expect(kHealthReadTypes, hasLength(4));
  });
}

/// Run's own lists, as `runHealthWorkouts` passes them.
List<HealthDataType> _asked({required bool liveWorkouts}) => healthTypesToAsk(
  kHealthReadTypes,
  liveWorkoutTypes: kLiveWorkoutTypes,
  liveWorkouts: liveWorkouts,
);
