import '../../recording/domain/live_metrics.dart';
import '../../recording/domain/run_point.dart';

/// What the running screen can say about the heart right now.
///
/// Sealed, so a screen has to answer for all four. Only [HeartReading] carries
/// a number: there is no way to be handed a stale one.
sealed class LiveHeart {
  const LiveHeart();
}

/// Nothing is measuring and nothing will be on this run: a phone below iOS 26,
/// Android, a refusal, or a workout session that ended by itself. The app
/// cannot tell most of these apart and does not try.
class HeartOff extends LiveHeart {
  const HeartOff();
}

/// The session is running and no reading has come yet. With no sensor worn this
/// lasts the whole run.
class HeartWaiting extends LiveHeart {
  const HeartWaiting();
}

/// A reading less than [kStaleHeartAfter] old.
class HeartReading extends LiveHeart {
  const HeartReading(this.bpm);

  final int bpm;

  @override
  bool operator ==(Object other) => other is HeartReading && other.bpm == bpm;

  @override
  int get hashCode => bpm.hashCode;

  // No value in here: this ends up in test failures and crash reports.
  @override
  String toString() => 'HeartReading';
}

/// Readings were coming and have stopped, for now. A sensor taken off, or a
/// paused run. The next reading goes back to [HeartReading].
class HeartLost extends LiveHeart {
  const HeartLost();
}

/// How old the newest reading may be before it is no longer shown.
///
/// On a real phone readings came about every 5 seconds, with 9 the longest gap
/// and 4 the longest a reading took to arrive. Those two at once is 13, so 15
/// does not blink on a healthy sensor and is three missed readings on a silent
/// one. Counted from when it was measured, not from when it arrived.
const Duration kStaleHeartAfter = Duration(seconds: 15);

/// One reading, held only while the run is being recorded and never stored.
class HeartSample {
  const HeartSample({required this.at, required this.bpm});

  /// When the sensor measured it.
  final DateTime at;
  final double bpm;
}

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

/// Fewer readings than this in a split is not an average of it.
const int kMinReadingsPerSplit = 3;

/// The average heart rate of each split of [trace], by `RunSplit.index`.
///
/// The boundaries come from the same walk that cut the splits. A split with
/// fewer than [kMinReadingsPerSplit] readings is left out.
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
    if (count >= kMinReadingsPerSplit) {
      averages[splitting.splits[i].index] = (sum / count).round();
    }
    from = to;
  }
  return averages;
}
