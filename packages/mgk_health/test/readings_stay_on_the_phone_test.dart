import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_health/mgk_health.dart';

/// **A reading goes to the app that asked for it, and nowhere else**: not to a
/// server, not to a file, not into a log line or a failure message.
void main() {
  test('the package has nothing to send, store or print one with', () {
    const allowed = <String>{
      'dart:async',
      'dart:math',
      'package:flutter/services.dart',
      'package:health/health.dart',
    };
    final sources = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(sources, isNotEmpty);
    for (final file in sources) {
      final text = file.readAsStringSync();
      final outside = RegExp(
        "^(?:import|export) '((?:dart|package):[^']+)'",
        multiLine: true,
      ).allMatches(text).map((m) => m.group(1)!);
      expect(allowed.containsAll(outside), isTrue, reason: file.path);
      expect(
        text,
        isNot(matches(RegExp(r'\b(print|debugPrint|log)\('))),
        reason: file.path,
      );
    }
  });

  test('nothing that holds a reading prints it', () {
    final at = DateTime(2026, 12, 23, 9);
    final sample = HeartSample(at: at, bpm: 98765);
    final holders = <Object>[
      const HeartReading(98765),
      sample,
      WorkoutFigures(
        averageBpm: 98765,
        maximumBpm: 98765,
        activeKilocalories: 98765,
        samples: <HeartSample>[sample],
      ),
      HealthWorkout(
        sourceBundleId: 'test.app',
        start: at,
        end: at,
        distanceMeters: 98765,
        energyKcal: 98765,
      ),
    ];
    for (final holder in holders) {
      expect(holder.toString(), isNot(contains('9876')));
    }
  });
}
