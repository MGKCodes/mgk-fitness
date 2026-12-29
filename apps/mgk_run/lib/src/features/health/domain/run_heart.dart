import 'package:mgk_health/mgk_health.dart';

import '../../recording/domain/live_metrics.dart';
import '../../recording/domain/run_point.dart';

/// What is stored about the heart and energy of a finished run.
///
/// **Every figure is nullable and none is ever 0.** A run with no figures at
/// all has no [RunHeart] rather than one full of nulls.
///
/// Kept off `RunSummary.avgHr`, `maxHr`, `caloriesEst` and `RunSplit.avgHr` on
/// purpose. Those columns are in the backup and are read by the run's note, and
/// these figures are not to leave the phone until the runner has been told
/// (docs/run-2.0.0.md, package R1).
class RunHeart {
  const RunHeart({
    this.averageBpm,
    this.maximumBpm,
    this.activeKilocalories,
    this.splitBpm = const <int, int>{},
  });

  final int? averageBpm;
  final int? maximumBpm;

  /// Apple's active energy, which it works out from movement when no heart rate
  /// is there. So it can be present on a run with no heart rate.
  final double? activeKilocalories;

  /// The average for each split that has one, by `RunSplit.index`. Filled when
  /// a single run is read, and empty in the log.
  final Map<int, int> splitBpm;

  bool get isEmpty =>
      averageBpm == null &&
      maximumBpm == null &&
      activeKilocalories == null &&
      splitBpm.isEmpty;
}

/// The average heart rate of each split of [trace], by `RunSplit.index`.
///
/// The boundaries come from the same walk that cut the splits. A split with
/// fewer than [kMinHeartReadings] readings is left out.
Map<int, int> splitHeartRates(List<RunPoint> trace, List<HeartSample> samples) {
  if (samples.isEmpty || trace.isEmpty) return const <int, int>{};
  final splitting = splitRun(trace);
  final averages = <int, int>{};
  var from = trace.first.timestamp;
  for (var i = 0; i < splitting.splits.length; i++) {
    final last = i >= splitting.markers.length;
    final to = last ? trace.last.timestamp : splitting.markers[i].at;
    var sum = 0.0;
    var count = 0;
    for (final sample in samples) {
      if (sample.at.isBefore(from)) continue;
      if (last ? sample.at.isAfter(to) : !sample.at.isBefore(to)) continue;
      sum += sample.bpm;
      count++;
    }
    if (count >= kMinHeartReadings) {
      averages[splitting.splits[i].index] = (sum / count).round();
    }
    from = to;
  }
  return averages;
}
