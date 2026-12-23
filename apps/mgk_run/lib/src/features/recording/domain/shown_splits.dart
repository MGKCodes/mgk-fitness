import 'package:mgk_units/mgk_units.dart';

import 'live_metrics.dart';
import 'run_split.dart';
import 'run_summary.dart';
import 'split_marker.dart';

/// How long a split is for a runner who reads [unit]: a kilometre or a mile.
double splitMetersFor(UnitSystem unit) =>
    unit.isMetric ? metersPerKilometer : metersPerMile;

/// The last stretch of a run, which is not a whole split and must not be read
/// as one.
bool isPartSplit(RunSplit split, UnitSystem unit) =>
    split.distanceMeters < splitMetersFor(unit) - 1;

/// A run's splits as its runner is shown them.
class ShownSplits {
  const ShownSplits({
    this.splits = const <RunSplit>[],
    this.markers = const <SplitMarker>[],
    this.heartRates = const <int, int>{},
  });

  /// In order, the last one short unless the run ended on a boundary.
  final List<RunSplit> splits;

  /// Where each whole one ended, for the pins on the map.
  final List<SplitMarker> markers;

  /// The average heart rate of each split that has one, by [RunSplit.index].
  final Map<int, int> heartRates;
}

/// The splits of [run], a kilometre or a mile each.
///
/// **Splits are recorded and stored a kilometre each, whatever the runner's
/// unit.** A runner in kilometres is shown those, as they were stored. A runner
/// in miles is shown the same trace cut again by the same walk ([splitRun]),
/// so a gap in the recording and a pause are left out of a mile exactly as
/// they are left out of a kilometre.
///
/// Without a trace there are no miles. The stored kilometres could be shared
/// out into them, but only by supposing each was run at one pace, and that
/// would be drawn as if it had been measured. A run typed in by hand and one on
/// a treadmill have no kilometres to show either.
ShownSplits shownSplits(RunSummary run, UnitSystem unit) {
  if (unit.isMetric) {
    return ShownSplits(
      splits: run.splits,
      markers: splitMarkersFor(run.points),
      heartRates: run.heart?.splitBpm ?? const <int, int>{},
    );
  }
  if (!run.hasRoute) return const ShownSplits();

  final RunSplitting cut = splitRun(
    run.points,
    splitMeters: splitMetersFor(unit),
  );
  final List<RunSplit> miles = <RunSplit>[
    for (final RunSplit s in cut.splits)
      // A last stretch that would be written 0.00 mi is where the run ended on
      // the boundary, give or take a rounding.
      if (s.distanceMeters >= 0.005 * metersPerMile) s,
  ];
  final Map<int, int> measured = <int, int>{
    for (final RunSplit s in run.splits) s.index: ?s.avgHr,
    ...?run.heart?.splitBpm,
  };
  return ShownSplits(
    splits: miles,
    markers: cut.markers,
    heartRates: measured.isEmpty
        ? const <int, int>{}
        : sharedHeartRates(
            miles,
            // Cut again and not the stored rows, whose times are rounded down
            // to the second and would drift out of step over a long run.
            measuredOver: splitsFor(run.points),
            measured: measured,
          ),
  );
}

/// An average heart rate for each of [splits], from averages that were measured
/// over [measuredOver]: the same run cut at other distances.
///
/// **An estimate, and the only heart rate a mile can have.** The readings are
/// not kept after a run, only the average of each kilometre. So a mile takes
/// each kilometre it covers part of, weighted by how much of its time was spent
/// there, as though the heart held one rate across that kilometre. It cannot be
/// outside the averages it came from.
///
/// A split that covers any part of a stretch with no average is left out: the
/// rest of it would stand for time nobody measured.
Map<int, int> sharedHeartRates(
  List<RunSplit> splits, {
  required List<RunSplit> measuredOver,
  required Map<int, int> measured,
}) {
  final Map<int, int> averages = <int, int>{};
  int from = 0;
  for (final RunSplit split in splits) {
    final int to = from + split.duration.inMilliseconds;
    int start = 0;
    int covered = 0;
    double beats = 0;
    bool whole = true;
    for (final RunSplit over in measuredOver) {
      final int end = start + over.duration.inMilliseconds;
      final int inside = (to < end ? to : end) - (from > start ? from : start);
      start = end;
      if (inside <= 0) continue;
      final int? bpm = measured[over.index];
      if (bpm == null) {
        whole = false;
        break;
      }
      beats += bpm * inside;
      covered += inside;
    }
    if (whole && covered > 0) averages[split.index] = (beats / covered).round();
    from = to;
  }
  return averages;
}
