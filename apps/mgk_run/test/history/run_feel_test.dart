import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/history/domain/run_draft.dart';
import 'package:mgk_run/src/features/history/domain/run_feel.dart';

void main() {
  test('each answer stores its own number', () {
    expect(
      <String, int>{for (final f in RunFeel.values) f.word: f.effort},
      <String, int>{'Easy': 3, 'Fine': 5, 'Hard': 8, 'All out': 10},
    );
  });

  test('every stored effort reads back as a word', () {
    expect(
      <String?>[for (var e = 1; e <= 10; e++) RunFeel.of(e)?.word],
      <String>[
        for (final (String word, int times) in <(String, int)>[
          ('Easy', 3),
          ('Fine', 3),
          ('Hard', 2),
          ('All out', 2),
        ])
          for (var i = 0; i < times; i++) word,
      ],
    );
  });

  test('and an answer reads back as itself', () {
    for (final feel in RunFeel.values) {
      expect(RunFeel.of(feel.effort), feel);
    }
  });

  test('no effort, or one off the scale, is no word', () {
    for (final int? effort in <int?>[null, 0, -1, 11]) {
      expect(RunFeel.of(effort), isNull);
    }
  });

  test('answering a run changes nothing else on it, and can be taken back', () {
    final run = RunDraft(
      startedAt: DateTime(2026, 12, 20, 8),
      duration: const Duration(minutes: 40),
      distanceMeters: 8000,
      type: kTypeOutdoor,
      avgHr: 150,
      rpe: 6,
      notes: 'windy',
    );
    for (final int? effort in <int?>[8, null]) {
      final answered = run.withEffort(effort);
      expect(answered.rpe, effort);
      expect(answered.startedAt, run.startedAt);
      expect(answered.duration, run.duration);
      expect(answered.distanceMeters, run.distanceMeters);
      expect(answered.type, run.type);
      expect(answered.avgHr, run.avgHr);
      expect(answered.notes, run.notes);
    }
  });
}
