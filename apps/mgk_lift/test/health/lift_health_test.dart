import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:mgk_lift/src/features/health/data/health_types.dart';
import 'package:mgk_lift/src/features/health/data/lift_health.dart';
import 'package:mgk_lift/src/features/health/data/local_health_answer.dart';
import 'package:mgk_lift/src/features/health/domain/health_access.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_workout_phone.dart';

class _Plugin extends Fake implements Health {
  List<HealthDataType>? types;
  List<HealthDataAccess>? permissions;

  @override
  Future<void> configure() async {}

  @override
  Future<bool> requestAuthorization(
    List<HealthDataType> types, {
    List<HealthDataAccess>? permissions,
  }) async {
    this.types = types;
    this.permissions = permissions;
    return true;
  }
}

/// **What Lift hands `mgk_health` is Lift's.** Passing the wrong thing has no
/// symptom: a wrong name is a phone with no heart rate, and a missing type is
/// a reading that never comes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test("the channel is the one Lift's iPhone half registers", () {
    // Against the Swift itself, so neither side can be renamed alone. The
    // Swift is the package's, shared with Run.
    final swift = File(
      '../../packages/mgk_health/ios/mgk_health/Sources/mgk_health/'
      'WorkoutChannel.swift',
    ).readAsStringSync();
    expect(liftWorkoutChannel.methodName, 'com.mgkcodes.fitness.lift/workout');
    expect(swift, contains('"${liftWorkoutChannel.methodName}"'));
    expect(swift, contains('"${liftWorkoutChannel.eventName}"'));

    // The app registers the package's, as Lift, and has no copy of its own: a
    // copy in the Runner would hide the package's with no warning.
    final delegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    expect(delegate, contains('import mgk_health'));
    expect(delegate, contains('configuration: .lift'));
    expect(File('ios/Runner/WorkoutChannel.swift').existsSync(), isFalse);
    expect(
      File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync(),
      isNot(contains('WorkoutChannel.swift')),
    );
  });

  test('the source that wins is the app as it is built', () {
    final project = File(
      'ios/Runner.xcodeproj/project.pbxproj',
    ).readAsStringSync();
    expect(
      project,
      contains('PRODUCT_BUNDLE_IDENTIFIER = $ownSourceBundleId;'),
    );
    expect(liftHealthWorkouts().ownSourceBundleId, ownSourceBundleId);
  });

  test("the request is for Lift's whole list, and writes the workout "
      'alone', () async {
    FakeWorkoutPhone();
    final plugin = _Plugin();
    expect(await liftHealthWorkouts(health: plugin).requestAccess(), isTrue);
    expect(plugin.types, <HealthDataType>[
      HealthDataType.HEART_RATE,
      HealthDataType.ACTIVE_ENERGY_BURNED,
      HealthDataType.WORKOUT,
    ]);
    expect(plugin.permissions, <HealthDataAccess>[
      HealthDataAccess.READ,
      HealthDataAccess.READ,
      HealthDataAccess.READ_WRITE,
    ]);
  });

  test('nothing is asked for that no screen shows', () {
    // The sheet iOS shows is a product surface. Steps are Run's.
    expect(kHealthReadTypes, hasLength(3));
    expect(kHealthReadTypes, isNot(contains(HealthDataType.STEPS)));
    expect(kHealthWriteTypes, <HealthDataType>{HealthDataType.WORKOUT});
    expect(kLiveWorkoutTypes, kHealthReadTypes.toSet());
  });

  group('the question, over the real channel', () {
    test('goes on to iOS on a phone that can run a workout', () async {
      FakeWorkoutPhone();
      final plugin = _Plugin();
      final access = liftHealthAccess(
        health: plugin,
        store: InMemoryHealthAnswer(),
      );
      expect(await access.available(), isTrue);
      await access.connect();
      expect(plugin.types, kHealthReadTypes);
      expect(await access.asked(), isTrue);
    });

    for (final (String what, Object? Function() answer)
        in <(String, Object? Function())>[
          (
            'Android, with no iPhone half',
            () => throw MissingPluginException(),
          ),
          ('below iOS 26', () => false),
          ('an answer of nothing', () => null),
        ]) {
      test('is never put: $what', () async {
        FakeWorkoutPhone().answers['isAvailable'] = answer;
        final plugin = _Plugin();
        final access = liftHealthAccess(
          health: plugin,
          store: InMemoryHealthAnswer(),
        );
        var shown = 0;
        expect(await access.available(), isFalse);
        expect(
          await access.askFirst(() async {
            shown++;
            return true;
          }),
          isTrue,
          reason: 'the session starts all the same',
        );
        expect(shown, 0);
        await access.connect();
        expect(plugin.types, isNull);
      });
    }
  });

  test('the answer is kept between launches, and is all that is', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    for (final answer in HealthAnswer.values) {
      await LocalHealthAnswer(prefs: prefs).save(answer);
      expect(await LocalHealthAnswer(prefs: prefs).load(), answer);
    }
    expect(prefs.getKeys(), <String>{'health.answer'});
    expect(prefs.getString('health.answer'), 'asked');
  });
}
