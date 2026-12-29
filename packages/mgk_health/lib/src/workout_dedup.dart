import 'health_workout.dart';

/// Collapses workouts that are the **same physical workout** into one.
///
/// The classic HealthKit duplicate: a single workout written to Health by the
/// watch, by this app, and by a third-party app, all overlapping in time.
/// Workouts whose time windows overlap (within [tolerance], to absorb small
/// clock skew between devices) are treated as one, and the best-sourced
/// representative is kept:
///
/// 1. the [preferredSourceBundleId] (the app's own — it has the detail),
///    else
/// 2. one that actually has a distance, else
/// 3. the longest, else
/// 4. the earliest (stable tiebreak).
///
/// The preferred id has to be the real bundle identifier, because that is what
/// `HKSource` reports. A wrong one is no preference at all, silently.
/// Invisible in single-device testing, immediately obvious in the wild — hence
/// it is pure and fixture-tested.
List<HealthWorkout> dedupeWorkouts(
  Iterable<HealthWorkout> workouts, {
  required String preferredSourceBundleId,
  Duration tolerance = const Duration(minutes: 1),
}) {
  final sorted = workouts.toList()..sort((a, b) => a.start.compareTo(b.start));

  final clusters = <List<HealthWorkout>>[];
  DateTime? clusterEnd;
  for (final workout in sorted) {
    final startsNewWorkout =
        clusterEnd == null || workout.start.isAfter(clusterEnd.add(tolerance));
    if (startsNewWorkout) {
      clusters.add(<HealthWorkout>[workout]);
      clusterEnd = workout.end;
    } else {
      clusters.last.add(workout);
      if (workout.end.isAfter(clusterEnd)) clusterEnd = workout.end;
    }
  }

  return <HealthWorkout>[
    for (final cluster in clusters)
      _representative(cluster, preferredSourceBundleId),
  ];
}

HealthWorkout _representative(List<HealthWorkout> cluster, String preferred) {
  cluster.sort((a, b) {
    final preferredCmp = _rank(a, preferred) - _rank(b, preferred);
    if (preferredCmp != 0) return preferredCmp;

    final aHasDistance = a.distanceMeters != null ? 0 : 1;
    final bHasDistance = b.distanceMeters != null ? 0 : 1;
    if (aHasDistance != bHasDistance) return aHasDistance - bHasDistance;

    final durationCmp = b.duration.compareTo(a.duration); // longer first
    if (durationCmp != 0) return durationCmp;

    return a.start.compareTo(b.start); // earliest first
  });
  return cluster.first;
}

int _rank(HealthWorkout w, String preferred) =>
    w.sourceBundleId == preferred ? 0 : 1;
