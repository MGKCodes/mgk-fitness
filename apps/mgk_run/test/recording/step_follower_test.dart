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
}
