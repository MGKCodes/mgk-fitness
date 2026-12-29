import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/recording/presentation/step_follower.dart';

/// Which step of a session the running screen says the runner is on.
void main() {
  StepFollower session() => StepFollower(const <SessionStep>[
    SingleStep.distance(
      role: StepRole.warmUp,
      meters: 1000,
      effort: SessionKind.easy,
    ),
    RepeatStep(
      count: 2,
      work: SingleStep.distance(
        role: StepRole.work,
        meters: 500,
        effort: SessionKind.threshold,
      ),
      recovery: SingleStep.time(
        role: StepRole.recovery,
        duration: Duration(seconds: 90),
        estimatedMeters: 200,
        effort: SessionKind.recovery,
      ),
    ),
    SingleStep.distance(
      role: StepRole.coolDown,
      meters: 1000,
      effort: SessionKind.easy,
    ),
  ]);

  test('it goes from the warm-up, through the reps, to the end', () {
    final StepFollower steps = session();
    expect(steps.onFirst, isTrue);
    expect(steps.current!.step.role, StepRole.warmUp);
    expect(steps.leftMeters, 1000);

    expect(steps.update(400, const Duration(minutes: 2)), isFalse);
    expect(steps.leftMeters, 600);

    expect(steps.update(1000, const Duration(minutes: 5)), isTrue);
    expect(steps.onFirst, isFalse);
    expect((steps.current!.rep, steps.current!.of), (1, 2));
    expect(steps.leftMeters, 500);
    expect(steps.inStep, Duration.zero);

    // The jog is timed, so standing still does not hold it up.
    expect(steps.update(1500, const Duration(minutes: 7)), isTrue);
    expect(steps.current!.step.role, StepRole.recovery);
    expect(steps.leftMeters, isNull);
    expect(steps.leftTime, const Duration(seconds: 90));
    steps.update(1500, const Duration(minutes: 8));
    expect(steps.leftTime, const Duration(seconds: 30));

    // The next rep is measured from where the jog ended.
    expect(steps.update(1700, const Duration(minutes: 8, seconds: 30)), isTrue);
    expect(steps.current!.rep, 2);
    expect(steps.leftMeters, 500);

    steps.update(2200, const Duration(minutes: 11));
    expect(steps.current!.step.role, StepRole.recovery);
    steps.update(2400, const Duration(minutes: 12, seconds: 30));
    expect(steps.current!.step.role, StepRole.coolDown);
    expect(steps.next, isNull);

    steps.update(9000, const Duration(hours: 1));
    expect(steps.current, isNull);
    expect(steps.leftMeters, isNull);
    expect(steps.leftTime, isNull);
  });

  test('a gap between two fixes can pass over more than one step', () {
    final StepFollower steps = StepFollower(const <SessionStep>[
      SingleStep.distance(
        role: StepRole.warmUp,
        meters: 500,
        effort: SessionKind.easy,
      ),
      SingleStep.distance(
        role: StepRole.work,
        meters: 500,
        effort: SessionKind.marathonPace,
      ),
      SingleStep.distance(
        role: StepRole.coolDown,
        meters: 500,
        effort: SessionKind.easy,
      ),
    ])..update(1100, const Duration(minutes: 6));
    expect(steps.current!.step.role, StepRole.coolDown);
    expect(steps.leftMeters, 400);
    expect(steps.progress.total, 3);
    expect(steps.progress.completed, 2);
    expect(steps.progress.current, closeTo(0.2, 0.001));
  });

  test('the bar has a part to a rep, and fills only while one is run', () {
    final StepFollower steps = session()
      ..update(500, const Duration(minutes: 2));
    expect(steps.progress, (total: 2, completed: 0, current: 0.0));
    steps.update(1250, const Duration(minutes: 6));
    expect(steps.progress, (total: 2, completed: 0, current: 0.5));
    steps.update(1500, const Duration(minutes: 7));
    expect(steps.progress, (total: 2, completed: 1, current: 0.0));
    steps.update(99999, const Duration(hours: 2));
    steps.update(199999, const Duration(hours: 3));
    expect(steps.progress.completed, 2);
  });

  test('the warm-up and the cool-down have an end of the bar each', () {
    final StepFollower steps = session();
    expect(steps.lead, 0);
    expect(steps.tail, 0);
    steps.update(500, const Duration(minutes: 2));
    expect(steps.lead, closeTo(0.5, 0.001));
    expect(steps.progress.completed, 0);
    steps.update(1250, const Duration(minutes: 6));
    expect(steps.lead, 1);
    expect(steps.tail, 0);
    // Through both reps and the jog after each, to the start of the cool-down.
    steps.update(1500, const Duration(minutes: 7));
    steps.update(1700, const Duration(minutes: 9));
    steps.update(2200, const Duration(minutes: 11));
    expect(steps.current!.step.role, StepRole.recovery);
    expect(steps.tail, 0);
    steps.update(2400, const Duration(minutes: 13));
    expect(steps.current!.step.role, StepRole.coolDown);
    expect(steps.tail, 0);
    steps.update(2900, const Duration(minutes: 16));
    expect(steps.tail, closeTo(0.5, 0.001));
    steps.update(9000, const Duration(hours: 1));
    expect(steps.current, isNull);
    expect(steps.lead, 1);
    expect(steps.tail, 1);
  });

  test('a session with no reps has no ends: every step is a part', () {
    final StepFollower steps = StepFollower(const <SessionStep>[
      SingleStep.distance(
        role: StepRole.warmUp,
        meters: 500,
        effort: SessionKind.easy,
      ),
      SingleStep.distance(
        role: StepRole.work,
        meters: 500,
        effort: SessionKind.marathonPace,
      ),
    ]);
    expect(steps.lead, isNull);
    expect(steps.tail, isNull);
  });

  group('skipping', () {
    test('the first step, and the next is measured from there', () {
      final StepFollower steps = session()
        ..update(400, const Duration(minutes: 2));
      expect(steps.skip(420, const Duration(minutes: 2, seconds: 6)), isTrue);
      expect(steps.current!.rep, 1);
      expect(steps.leftMeters, 500);
      expect(steps.inStep, Duration.zero);

      steps.update(919, const Duration(minutes: 5));
      expect(steps.current!.rep, 1);
      steps.update(920, const Duration(minutes: 5));
      expect(steps.current!.step.role, StepRole.recovery);
    });

    test('part way through a jog, which a timed step follows from too', () {
      final StepFollower steps = session()
        ..update(1000, const Duration(minutes: 5))
        ..update(1500, const Duration(minutes: 7))
        ..update(1550, const Duration(minutes: 7, seconds: 20));
      expect(steps.current!.step.role, StepRole.recovery);
      steps.skip(1550, const Duration(minutes: 7, seconds: 20));
      expect(steps.current!.rep, 2);
      expect(steps.leftMeters, 500);
      steps.skip(1600, const Duration(minutes: 7, seconds: 40));
      expect(steps.leftTime, const Duration(seconds: 90));
    });

    test('there is nothing after the last step to skip to', () {
      final StepFollower steps = session();
      for (int i = 0; i < 5; i++) {
        expect(steps.canSkip, isTrue);
        expect(steps.skip(100.0 * i, Duration(minutes: i)), isTrue);
      }
      expect(steps.current!.step.role, StepRole.coolDown);
      expect(steps.canSkip, isFalse);
      expect(steps.skip(600, const Duration(minutes: 6)), isFalse);
      expect(steps.current!.step.role, StepRole.coolDown);

      steps.update(99999, const Duration(hours: 3));
      expect(steps.current, isNull);
      expect(steps.canSkip, isFalse);
    });

    test('as a step ends by itself, it goes on by one and not two', () {
      final StepFollower steps = session()
        ..update(990, const Duration(minutes: 5));
      steps.skip(1003, const Duration(minutes: 5, seconds: 4));
      expect(steps.current!.rep, 1);
      expect(steps.leftMeters, 500);
    });

    test('taken back, it is as though it had never been pressed', () {
      final StepFollower steps = session();
      final StepFollower untouched = session();
      for (final StepFollower s in <StepFollower>[steps, untouched]) {
        s.update(400, const Duration(minutes: 2));
      }
      expect(steps.unskip(), isFalse);
      steps.skip(400, const Duration(minutes: 2));
      for (final StepFollower s in <StepFollower>[steps, untouched]) {
        s.update(415, const Duration(minutes: 2, seconds: 5));
      }
      expect(steps.unskip(), isTrue);
      expect(steps.current, untouched.current);
      expect(steps.leftMeters, untouched.leftMeters);
      expect(steps.inStep, untouched.inStep);
      expect(steps.unskip(), isFalse);
    });

    test('taken back after the step would have ended, it has ended', () {
      final StepFollower steps = session()
        ..update(995, const Duration(minutes: 5))
        ..skip(995, const Duration(minutes: 5))
        ..update(1010, const Duration(minutes: 5, seconds: 5));
      steps.unskip();
      expect(steps.current!.rep, 1);
      expect(steps.leftMeters, 490);
    });
  });
}
