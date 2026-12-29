import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:mgk_run/src/features/health/data/health_read_types.dart';
import 'package:mgk_run/src/features/health/data/run_health.dart';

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

/// **What Run hands `mgk_health` is Run's.** The names and the lists are
/// passed in now, so passing the wrong ones is possible, and neither mistake
/// has a symptom: a wrong name is a phone with no heart rate, and a missing type
/// is a reading that never comes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test("the channel is the one Run's iPhone half registers", () {
    expect(runWorkoutChannel.methodName, 'com.mgkcodes.fitness.run/workout');
    expect(
      runWorkoutChannel.eventName,
      'com.mgkcodes.fitness.run/workout/events',
    );
    // Against the Swift itself, so neither side can be renamed alone.
    final swift = File(
      '../../packages/mgk_health/ios/mgk_health/Sources/mgk_health/'
      'WorkoutChannel.swift',
    ).readAsStringSync();
    final run = RegExp(
      r'static let run = WorkoutChannelConfiguration\(([^)]*)\)',
    ).firstMatch(swift)!.group(1)!;
    expect(run, contains('methodName: "${runWorkoutChannel.methodName}"'));
    expect(run, contains('eventName: "${runWorkoutChannel.eventName}"'));
  });

  test('Run registers the shared Swift as Run, and has no copy of it', () {
    final delegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    expect(delegate, contains('import mgk_health'));
    expect(
      delegate,
      contains(
        'WorkoutChannel.register(with: registrar.messenger(), '
        'configuration: .run)',
      ),
    );
    // A copy in the Runner would be the one that is used, with nothing to say
    // so: a module's own type hides an imported one of the same name.
    for (final file in Directory(
      'ios/Runner',
    ).listSync().whereType<File>().where((f) => f.path.endsWith('.swift'))) {
      expect(
        file.readAsStringSync(),
        isNot(matches(RegExp(r'\b(enum|class|struct) WorkoutChannel\b'))),
        reason: file.path,
      );
    }
    expect(
      File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync(),
      isNot(contains('WorkoutChannel.swift')),
    );
  });

  test('the source that wins is the app as it is built', () {
    // `HKSource` reports the bundle identifier, so any other string is no
    // preference at all, and nothing would say so.
    final project = File(
      'ios/Runner.xcodeproj/project.pbxproj',
    ).readAsStringSync();
    expect(
      project,
      contains('PRODUCT_BUNDLE_IDENTIFIER = $ownSourceBundleId;'),
    );
    expect(runHealthWorkouts().ownSourceBundleId, ownSourceBundleId);
  });

  test("the request is for Run's whole list, and writes the workout", () async {
    FakeWorkoutPhone();
    final plugin = _Plugin();
    expect(await runHealthWorkouts(health: plugin).requestAccess(), isTrue);
    expect(plugin.types, kHealthReadTypes);
    expect(plugin.permissions, <HealthDataAccess>[
      HealthDataAccess.READ,
      HealthDataAccess.READ,
      HealthDataAccess.READ,
      HealthDataAccess.READ_WRITE,
    ]);
  });

  test('and for steps alone where no live workout can run', () async {
    final phone = FakeWorkoutPhone();
    phone.answers['isAvailable'] = () => throw MissingPluginException();
    final plugin = _Plugin();
    expect(await runHealthWorkouts(health: plugin).requestAccess(), isTrue);
    expect(plugin.types, <HealthDataType>[HealthDataType.STEPS]);
    expect(plugin.permissions, <HealthDataAccess>[HealthDataAccess.READ]);
  });
}
