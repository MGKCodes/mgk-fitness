import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/session_steps.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/voice/domain/cue_words.dart';
import 'package:mgk_units/mgk_units.dart';

PaceBand _band(int fast, int slow) => PaceBand(
  fast: Pace.secondsPerKilometer(fast.toDouble()),
  slow: Pace.secondsPerKilometer(slow.toDouble()),
);

/// Every spoken line, as it is said.
void main() {
  const UnitSystem km = UnitSystem.metric;
  const UnitSystem mi = UnitSystem.imperial;

  final RunStep rep = (
    step: SingleStep.distance(
      role: StepRole.work,
      meters: 1000,
      effort: SessionKind.threshold,
      pace: _band(304, 314),
    ),
    rep: 3,
    of: 4,
  );
  const RunStep jog = (
    step: SingleStep.time(
      role: StepRole.recovery,
      duration: Duration(seconds: 90),
      estimatedMeters: 250,
      effort: SessionKind.recovery,
    ),
    rep: 3,
    of: 4,
  );
  RunStep easy(StepRole role, {PaceBand? pace}) => (
    step: SingleStep.distance(
      role: role,
      meters: 2000,
      effort: SessionKind.easy,
      pace: pace,
    ),
    rep: null,
    of: null,
  );

  test('a step starting', () {
    expect(
      CueWords.step(rep, km, capped: false),
      'Rep three of four. One kilometre. Hold five oh four to five fourteen.',
    );
    expect(
      CueWords.step(rep, mi, capped: false),
      'Rep three of four. Zero point six two miles. '
      'Hold eight oh nine to eight twenty five.',
    );
    expect(
      CueWords.step(jog, km, capped: true),
      'Jog. Ninety seconds. Very easy.',
    );
    expect(
      CueWords.step(
        easy(StepRole.warmUp, pace: _band(360, 420)),
        km,
        capped: true,
      ),
      'Warm up. Two kilometres. No faster than six minutes.',
    );
    expect(
      CueWords.step(easy(StepRole.coolDown), km, capped: true),
      'Cool down. Two kilometres. Easy.',
    );
    expect(
      CueWords.step(easy(StepRole.work), km, capped: false),
      'Main block. Two kilometres.',
    );
  });

  test('going back to one', () {
    expect(CueWords.backTo(rep), 'Back to rep three of four.');
    expect(CueWords.backTo(jog), 'Back to the jog.');
    expect(CueWords.backTo(easy(StepRole.warmUp)), 'Back to the warm up.');
    expect(CueWords.backTo(easy(StepRole.coolDown)), 'Back to the cool down.');
    expect(CueWords.backTo(easy(StepRole.work)), 'Back to the main block.');
  });

  test('a session that is one run', () {
    expect(
      CueWords.session(
        'Easy run',
        km,
        meters: 5000,
        band: _band(350, 400),
        capped: true,
      ),
      'Easy run. Five kilometres. No faster than five fifty.',
    );
    expect(CueWords.session('parkrun', km, capped: false), 'parkrun.');
  });

  test('a kilometre or a mile', () {
    expect(
      CueWords.split(3, const Duration(minutes: 5, seconds: 20), km),
      'Three kilometres. Five twenty a kilometre.',
    );
    expect(
      CueWords.split(1, const Duration(minutes: 8), mi),
      'One mile. Eight minutes a mile.',
    );
    expect(
      CueWords.split(21, const Duration(milliseconds: 299600), km),
      'Twenty one kilometres. Five minutes a kilometre.',
    );
  });

  test('what a race is on for', () {
    expect(
      CueWords.projected(const Duration(minutes: 24, seconds: 10)),
      'On for twenty four minutes ten.',
    );
    expect(
      CueWords.projected(const Duration(minutes: 50)),
      'On for fifty minutes.',
    );
    expect(
      CueWords.projected(const Duration(hours: 1, minutes: 46, seconds: 12)),
      'On for one hour forty six.',
    );
    expect(
      CueWords.projected(const Duration(hours: 1, minutes: 59, seconds: 45)),
      'On for two hours.',
    );
    expect(
      CueWords.projected(const Duration(hours: 2, minutes: 5)),
      'On for two hours oh five.',
    );
  });

  test('distances and numbers', () {
    expect(CueWords.distance(400, km), 'four hundred metres');
    expect(CueWords.distance(1500, km), 'one point five kilometres');
    expect(CueWords.distance(3218.7, mi), 'two miles');
    expect(CueWords.distance(400, mi), 'zero point two five miles');
    expect(CueWords.number(150), 'one hundred and fifty');
    expect(CueWords.nearlyThere(km), 'One hundred metres left.');
    expect(CueWords.nearlyThere(mi), 'One hundred yards left.');
  });
}
