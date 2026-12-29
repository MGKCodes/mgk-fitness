import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_health/mgk_health.dart';
import 'package:mgk_run/src/features/health/domain/run_heart.dart';
import 'package:mgk_run/src/features/recording/domain/run_point.dart';

void main() {
  group('the average of each split', () {
    final start = DateTime(2026, 12, 23, 9);
    // A fix every 10 s, about 50 m apart: a kilometre every 200 s or so, and
    // 1.5 km in all.
    final trace = <RunPoint>[
      for (var i = 0; i <= 30; i++)
        RunPoint(
          latitude: 51.5 + i * 0.00045,
          longitude: -0.1,
          accuracyMeters: 5,
          timestamp: start.add(Duration(seconds: i * 10)),
        ),
    ];
    HeartSample at(int second, double bpm) => HeartSample(
      at: start.add(Duration(seconds: second)),
      bpm: bpm,
    );

    test('takes the readings from its own stretch', () {
      final rates = splitHeartRates(trace, <HeartSample>[
        for (var s = 0; s < 190; s += 5) at(s, 1),
        for (var s = 210; s <= 300; s += 5) at(s, 3),
      ]);
      expect(rates, <int, int>{1: 1, 2: 3});
    });

    test('is absent where there were too few, never 0', () {
      final rates = splitHeartRates(trace, <HeartSample>[
        for (var s = 0; s < 190; s += 5) at(s, 1),
        at(220, 3),
        at(225, 3),
        at(400, 3), // after the last fix
      ]);
      expect(rates, <int, int>{1: 1});
      expect(splitHeartRates(trace, const <HeartSample>[]), isEmpty);
      expect(
        splitHeartRates(const <RunPoint>[], <HeartSample>[at(1, 1)]),
        isEmpty,
      );
    });
  });
}
