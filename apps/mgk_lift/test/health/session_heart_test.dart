import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_health/mgk_health.dart';
import 'package:mgk_lift/src/features/health/domain/session_figures.dart';
import 'package:mgk_lift/src/features/health/domain/session_heart.dart';

import '../support/fake_health.dart';

/// When the workout beside a session runs, against a clock that is moved by
/// hand. `testWidgets` is for its timers alone.
void main() {
  late DateTime clock;
  late List<FakeWorkout> made;
  late SessionHeart heart;

  setUp(() {
    clock = DateTime(2027, 1, 14, 18);
    made = <FakeWorkout>[];
  });

  SessionHeart build({Future<bool> Function()? allowed}) =>
      heart = SessionHeart(
        workout: () {
          final workout = FakeWorkout(
            figures: const WorkoutFigures(
              averageBpm: 2,
              maximumBpm: 3,
              activeKilocalories: 4.5,
            ),
          );
          made.add(workout);
          return workout;
        },
        allowed: allowed,
        now: () => clock,
      );

  /// The time passes on the clock and in the timers together.
  Future<void> pass(WidgetTester tester, Duration by) async {
    clock = clock.add(by);
    await tester.pump(by);
  }

  /// The clock moves and no timer runs: iOS had the app away.
  void away(Duration by) => clock = clock.add(by);

  const minute = Duration(minutes: 1);

  testWidgets('it starts with the session and ends with it', (tester) async {
    build().begin('s1');
    await tester.pump();
    expect(made.single.calls, <String>['start']);
    expect(heart.heart, isA<HeartWaiting>());
    made.single.show(const HeartReading(2));
    expect(heart.heart, const HeartReading(2));

    final figures = await heart.finish('s1');
    expect(made.single.calls, <String>['start', 'finish']);
    expect(figures.averageBpm, 2);
    expect(figures.maximumBpm, 3);
    expect(figures.activeKilocalories, 4.5);
    expect(heart.heart, isA<HeartOff>());
    // Asked twice, it has nothing more to give.
    expect((await heart.finish('s1')).isEmpty, isTrue);
  });

  testWidgets('somebody who has not been through the question gets no '
      'workout', (tester) async {
    build(allowed: () async => false).begin('s1');
    await tester.pump();
    heart.setLogged();
    expect(made, isEmpty);
    expect((await heart.finish('s1')).isEmpty, isTrue);
  });

  testWidgets('a session discarded while the question is being looked up '
      'starts nothing', (tester) async {
    build(allowed: () => Future<bool>.delayed(minute, () => true)).begin('s1');
    heart.discard();
    await tester.pump(minute);
    expect(made, isEmpty);
  });

  testWidgets('a session it was not started with has no figures, and starts '
      'no second workout', (tester) async {
    build();
    // Reopened after the app was closed: sets go in, and it is finished.
    heart.setLogged();
    await tester.pump();
    expect(made, isEmpty);
    expect(heart.heart, isA<HeartOff>());
    expect((await heart.finish('s1')).isEmpty, isTrue);
    expect(made, isEmpty);
  });

  testWidgets('two sessions are two workouts', (tester) async {
    build().begin('s1');
    await tester.pump();
    await heart.finish('s1');
    heart.begin('s2');
    await tester.pump();
    expect(made, hasLength(2));
    expect((await heart.finish('s1')).isEmpty, isTrue);
    expect((await heart.finish('s2')).averageBpm, 2);
  });

  testWidgets('one left open by a session that vanished is discarded', (
    tester,
  ) async {
    build().begin('s1');
    await tester.pump();
    heart.begin('s2');
    await tester.pump();
    expect(made.first.calls, <String>['start', 'discard']);
    heart.discard();
    await tester.pump();
    expect(made.last.calls, <String>['start', 'discard']);
  });

  group('sixty minutes with no set', () {
    testWidgets('ends the workout, keeps its figures for Finish, and shows '
        'no heart', (tester) async {
      build().begin('s1');
      await tester.pump();
      final seen = <LiveHeart>[];
      heart.changes.listen(seen.add);
      await pass(tester, minute * 59);
      expect(made.single.calls, <String>['start']);
      await pass(tester, minute);
      expect(made.single.calls, <String>['start', 'finish']);
      expect(heart.heart, isA<HeartOff>());
      expect(seen.last, isA<HeartOff>());

      // The session goes on. Nothing starts again.
      heart.setLogged();
      await pass(tester, minute * 90);
      expect(heart.heart, isA<HeartOff>());
      expect(made, hasLength(1));
      expect(made.single.calls, <String>['start', 'finish']);

      final figures = await heart.finish('s1');
      expect(figures.averageBpm, 2);
      expect(figures.activeKilocalories, 4.5);
      expect(made.single.calls, <String>['start', 'finish']);
    });

    testWidgets('is counted from the last set', (tester) async {
      build().begin('s1');
      await tester.pump();
      for (var i = 0; i < 4; i++) {
        await pass(tester, minute * 45);
        heart.setLogged();
      }
      expect(made.single.calls, <String>['start']);
      await pass(tester, minute * 59);
      expect(made.single.calls, <String>['start']);
      await pass(tester, minute);
      expect(made.single.calls, <String>['start', 'finish']);
    });

    testWidgets('is noticed by the next reading when iOS held the timer', (
      tester,
    ) async {
      build().begin('s1');
      await tester.pump();
      away(const Duration(hours: 7));
      expect(made.single.calls, <String>['start']);
      made.single.show(const HeartReading(2));
      await tester.pump();
      expect(made.single.calls, <String>['start', 'finish']);
      expect(heart.heart, isA<HeartOff>());
    });

    testWidgets('and by a set logged the next morning, which does not carry '
        'it on', (tester) async {
      build().begin('s1');
      await tester.pump();
      away(const Duration(hours: 12));
      heart.setLogged();
      expect(made.single.calls, <String>['start', 'finish']);
      expect((await heart.finish('s1')).maximumBpm, 3);
    });

    testWidgets('a session then discarded has nothing left to discard', (
      tester,
    ) async {
      build().begin('s1');
      await tester.pump();
      await pass(tester, minute * 60);
      heart.discard();
      await tester.pump();
      expect(made.single.calls, <String>['start', 'finish']);
    });
  });

  test('no figure is printed', () {
    const figures = SessionFigures(
      averageBpm: 98765,
      maximumBpm: 98766,
      activeKilocalories: 98767,
    );
    expect('$figures', isNot(contains('9876')));
  });
}
