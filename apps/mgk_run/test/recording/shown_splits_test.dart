import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/health/domain/run_heart.dart';
import 'package:mgk_run/src/features/recording/domain/live_metrics.dart';
import 'package:mgk_run/src/features/recording/domain/route_metrics.dart';
import 'package:mgk_run/src/features/recording/domain/run_point.dart';
import 'package:mgk_run/src/features/recording/domain/run_split.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_run/src/features/recording/domain/shown_splits.dart';
import 'package:mgk_units/mgk_units.dart';

final DateTime _start = DateTime(2026, 12, 20, 8);

/// Degrees along the equator for a metre, by the app's own measure.
final double _perMetre = 1 / haversineMeters(0, 0, 0, 1);

/// A fix [metres] into the run at [seconds] on the clock.
RunPoint _at(double metres, num seconds) => RunPoint(
  latitude: 0,
  longitude: metres * _perMetre,
  accuracyMeters: 5,
  timestamp: _start.add(Duration(milliseconds: (seconds * 1000).round())),
);

/// [metres] at [secondsPerKm], a fix every 10 m, and one on the finish.
List<RunPoint> _steady(double metres, {double secondsPerKm = 300}) =>
    <RunPoint>[
      for (double m = 0; m < metres; m += 10) _at(m, m * secondsPerKm / 1000),
      _at(metres, metres * secondsPerKm / 1000),
    ];

RunSummary _run(
  List<RunPoint> points, {
  List<RunSplit>? splits,
  RunHeart? heart,
}) => RunSummary(
  startedAt: _start,
  duration: points.isEmpty
      ? const Duration(minutes: 30)
      : points.last.timestamp.difference(points.first.timestamp),
  distanceMeters: processedDistanceMeters(points),
  points: points,
  splits: splits ?? splitsFor(points),
  heart: heart,
);

RunSplit _split(int index, double metres, int seconds, {int? avgHr}) =>
    RunSplit(
      index: index,
      distanceMeters: metres,
      duration: Duration(seconds: seconds),
      avgHr: avgHr,
    );

void main() {
  const UnitSystem miles = UnitSystem.imperial;

  group('cut into miles', () {
    test('at an even pace: whole miles, and the last part on its own', () {
      // 5 km at 5:00 a kilometre. A mile is 1,609.344 m, so 482.8 s.
      final shown = shownSplits(_run(_steady(5000)), miles).splits;

      expect(shown.map((s) => s.index), <int>[1, 2, 3, 4]);
      for (final s in shown.take(3)) {
        expect(s.distanceMeters, metersPerMile);
        expect(s.duration.inMilliseconds, closeTo(482803, 5));
        expect(isPartSplit(s, miles), isFalse);
      }
      expect(shown.last.distanceMeters, closeTo(5000 - 3 * 1609.344, 0.1));
      expect(shown.last.duration.inMilliseconds, closeTo(51590, 20));
      expect(isPartSplit(shown.last, miles), isTrue);
    });

    test('a run that ends on the boundary has no nought at the end', () {
      for (final double over in <double>[-0.4, 0, 0.4]) {
        final shown = shownSplits(
          _run(_steady(2 * metersPerMile + over)),
          miles,
        ).splits;
        expect(shown, hasLength(2), reason: '$over m past');
        expect(shown.last.distanceMeters, closeTo(metersPerMile, 0.5));
      }
    });

    test('a pace that changes is charged to the mile it changed in', () {
      // The first mile at 300 s a kilometre and the second at 360.
      final List<RunPoint> points = <RunPoint>[
        ..._steady(metersPerMile),
        for (double m = 10; m <= metersPerMile; m += 10)
          _at(metersPerMile + m, metersPerMile * 0.3 + m * 0.36),
        _at(2 * metersPerMile, metersPerMile * 0.66),
      ];
      final shown = shownSplits(_run(points), miles).splits;
      expect(shown.first.duration.inMilliseconds, closeTo(482803, 5));
      expect(shown[1].duration.inMilliseconds, closeTo(579364, 100));
    });

    test('a pause is in no mile', () {
      // Ten minutes standing still, a kilometre in.
      final List<RunPoint> whole = _steady(3 * metersPerMile);
      final List<RunPoint> paused = <RunPoint>[
        for (final (int i, RunPoint p) in whole.indexed)
          RunPoint(
            latitude: p.latitude,
            longitude: p.longitude,
            accuracyMeters: p.accuracyMeters,
            timestamp: i <= 100
                ? p.timestamp
                : p.timestamp.add(const Duration(minutes: 10)),
          ),
      ];
      final shown = shownSplits(_run(paused), miles).splits;
      // The 10 m walked across the pause is not measured, so the first mile
      // ends 10 m later and takes no longer.
      for (final s in shown.take(2)) {
        expect(s.distanceMeters, metersPerMile);
        expect(s.duration.inMilliseconds, closeTo(482803, 10));
      }
    });

    test('and nor is a stretch with no signal, or its distance', () {
      // Nothing between 1,000 m and 1,500 m, which took 150 s.
      final List<RunPoint> points = <RunPoint>[
        for (final (int i, RunPoint p) in _steady(4000).indexed)
          if (i <= 100 || i >= 150) p,
      ];
      final shown = shownSplits(_run(points), miles).splits;
      final double measured = shown.fold(0, (sum, s) => sum + s.distanceMeters);
      expect(measured, closeTo(3500, 0.5));
      expect(shown, hasLength(3));
      expect(shown.first.duration.inMilliseconds, closeTo(482803, 10));
    });

    test('one long hop between two fixes can close a mile inside it', () {
      final shown = shownSplits(
        _run(<RunPoint>[
          for (double m = 0; m <= 1600; m += 100) _at(m, m * 0.03),
          _at(1700, 51),
        ]),
        miles,
      ).splits;
      expect(shown.first.duration.inMilliseconds, closeTo(48280, 2));
      expect(shown.last.distanceMeters, closeTo(90.7, 0.1));
    });

    test('each pin is where its row ends', () {
      final shown = shownSplits(_run(_steady(5000)), miles);
      expect(shown.markers.map((m) => m.index), <int>[1, 2, 3]);
      expect(
        haversineMeters(
          0,
          0,
          shown.markers[1].latitude,
          shown.markers[1].longitude,
        ),
        closeTo(2 * metersPerMile, 0.5),
      );
      expect(
        shown.markers[1].elapsed,
        shown.splits[0].duration + shown.splits[1].duration,
      );
    });

    test('there are none without a trace, whatever is stored', () {
      final RunSummary run = _run(
        const <RunPoint>[],
        splits: <RunSplit>[_split(1, 1000, 300), _split(2, 1000, 310)],
        heart: const RunHeart(splitBpm: <int, int>{1: 140, 2: 150}),
      );
      final shown = shownSplits(run, miles);
      expect(shown.splits, isEmpty);
      expect(shown.markers, isEmpty);
      expect(shown.heartRates, isEmpty);
    });
  });

  test('a runner in kilometres is shown what was stored, not a new cut', () {
    // Stored figures the trace would not give.
    final List<RunSplit> stored = <RunSplit>[
      _split(1, 1000, 327),
      _split(2, 1000, 322),
      _split(3, 17, 6),
    ];
    const heart = RunHeart(splitBpm: <int, int>{1: 140, 2: 150});
    final RunSummary run = _run(_steady(5010), splits: stored, heart: heart);
    final shown = shownSplits(run, UnitSystem.metric);
    expect(shown.splits, same(stored));
    expect(shown.heartRates, same(heart.splitBpm));
    expect(shown.markers, hasLength(5));
    expect(isPartSplit(stored.first, UnitSystem.metric), isFalse);
    expect(isPartSplit(stored.last, UnitSystem.metric), isTrue);
  });

  group('the heart rate of a mile', () {
    Map<int, int> rates(Map<int, int> bpm, {List<RunSplit>? splits}) =>
        shownSplits(
          _run(
            _steady(5000),
            splits: splits,
            heart: bpm.isEmpty ? null : RunHeart(splitBpm: bpm),
          ),
          miles,
        ).heartRates;

    test('is its kilometres, each by the time spent in it', () {
      // At one pace, time goes as distance. Mile 1 is all of kilometre 1 and
      // 609 m of kilometre 2: (1000 x 140 + 609.3 x 160) / 1609.3 = 147.6.
      // Mile 2 is 390.7 m of 2, all of 3 and 218.7 m of 4: 160, 150, 170 gives
      // 155.1. Mile 3 is 781.3 m of 4 and 828 m of 5: 170, 180 gives 175.1.
      // The last 172 m is all in 5.
      expect(
        rates(const <int, int>{1: 140, 2: 160, 3: 150, 4: 170, 5: 180}),
        <int, int>{1: 148, 2: 155, 3: 175, 4: 180},
      );
    });

    test('goes by time and not by distance', () {
      // Half the metres, three quarters of the time.
      expect(
        sharedHeartRates(
          <RunSplit>[_split(1, 2000, 400)],
          measuredOver: <RunSplit>[_split(1, 1000, 300), _split(2, 1000, 100)],
          measured: const <int, int>{1: 160, 2: 120},
        ),
        <int, int>{1: 150},
      );
    });

    test('is left out when a kilometre it needs has none', () {
      expect(
        rates(const <int, int>{1: 140, 2: 160, 4: 170, 5: 180}),
        <int, int>{1: 148, 3: 175, 4: 180},
        reason: 'only mile 2 runs through kilometre 3',
      );
      expect(rates(const <int, int>{}), isEmpty);
    });

    test('comes from a split that carries its own, too', () {
      expect(
        rates(
          const <int, int>{},
          splits: <RunSplit>[
            for (var i = 1; i <= 5; i++) _split(i, 1000, 300, avgHr: 150),
          ],
        ),
        <int, int>{1: 150, 2: 150, 3: 150, 4: 150},
      );
    });

    test('keeps in step over a marathon', () {
      final List<RunPoint> points = _steady(42195, secondsPerKm: 300.9);
      final Map<int, int> bpm = <int, int>{
        for (var i = 1; i <= 43; i++) i: i.isEven ? 180 : 120,
      };
      final RunSummary run = _run(
        points,
        splits: <RunSplit>[
          for (final s in splitsFor(points))
            _split(s.index, s.distanceMeters, s.duration.inSeconds),
        ],
        heart: RunHeart(splitBpm: bpm),
      );
      // Mile 26 is 40,233.6 m to 41,842.9 m: 766.4 m of kilometre 41 and
      // 842.9 m of 42. (766.4 x 120 + 842.9 x 180) / 1609.3 = 151.4.
      expect(shownSplits(run, miles).heartRates[26], 151);
    });
  });
}
