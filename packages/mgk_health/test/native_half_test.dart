import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _sources = 'ios/mgk_health/Sources/mgk_health';

/// The configuration called [name] in the shared Swift, from its opening
/// bracket to its closing one.
String _configuration(String swift, String name) {
  final match = RegExp(
    'public static let $name = WorkoutChannelConfiguration\\(([^)]*)\\)',
  ).firstMatch(swift);
  expect(match, isNotNull, reason: 'no public configuration called $name');
  return match!.group(1)!;
}

/// **The Swift both apps build, read as text**, because nothing on the machine
/// it was written on can compile it. This cannot say that it builds. It can say
/// that the names agree, and that an `AppDelegate`, which is another module, is
/// allowed to see what it calls.
void main() {
  final swift = File('$_sources/WorkoutChannel.swift').readAsStringSync();
  final plugin = File('$_sources/MgkHealthPlugin.swift').readAsStringSync();

  // Each app's own tests compare its Dart with the same file.
  test("Run's configuration has Run's names and an outdoor run", () {
    final run = _configuration(swift, 'run');
    expect(run, contains('methodName: "com.mgkcodes.fitness.run/workout"'));
    expect(
      run,
      contains('eventName: "com.mgkcodes.fitness.run/workout/events"'),
    );
    expect(run, contains('activityType: .running'));
    expect(run, contains('locationType: .outdoor'));
  });

  test("Lift's has Lift's names and indoor strength training", () {
    final lift = _configuration(swift, 'lift');
    expect(lift, contains('methodName: "com.mgkcodes.fitness.lift/workout"'));
    expect(
      lift,
      contains('eventName: "com.mgkcodes.fitness.lift/workout/events"'),
    );
    expect(lift, contains('activityType: .traditionalStrengthTraining'));
    expect(lift, contains('locationType: .indoor'));
  });

  test('the session is the kind its app asked for', () {
    expect(
      swift,
      contains(
        'configuration.activityType = WorkoutChannel.configuration.activityType',
      ),
    );
    expect(
      swift,
      contains(
        'configuration.locationType = WorkoutChannel.configuration.locationType',
      ),
    );
  });

  test('what an AppDelegate calls is public', () {
    for (final declaration in <String>[
      'public struct WorkoutChannelConfiguration {',
      'public init(',
      'public let methodName: String',
      'public let eventName: String',
      'public let activityType: HKWorkoutActivityType',
      'public let locationType: HKWorkoutSessionLocationType',
      'public enum WorkoutChannel {',
      'public static func register(\n'
          '    with messenger: FlutterBinaryMessenger,\n'
          '    configuration: WorkoutChannelConfiguration\n',
    ]) {
      expect(swift.replaceAll('\r\n', '\n'), contains(declaration));
    }
  });

  test(
    'the plugin class is the one the pubspec names, and opens no channel',
    () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('pluginClass: MgkHealthPlugin'));
      expect(
        plugin,
        contains('public class MgkHealthPlugin: NSObject, FlutterPlugin {'),
      );
      expect(plugin, contains('public static func register('));
      expect(plugin, isNot(contains('FlutterMethodChannel')));
      expect(plugin, isNot(contains('FlutterEventChannel')));
    },
  );

  test('CocoaPods and Swift Package Manager build the same files, from iOS 15, '
      'with HealthKit', () {
    final podspec = File('ios/mgk_health.podspec').readAsStringSync();
    final package = File('ios/mgk_health/Package.swift').readAsStringSync();
    expect(podspec, contains("'mgk_health/Sources/mgk_health/**/*.swift'"));
    expect(podspec, contains("s.platform         = :ios, '15.0'"));
    expect(podspec, contains("s.frameworks       = 'HealthKit'"));
    // Flutter's generated package asks for these two names exactly.
    expect(package, contains('name: "mgk_health",'));
    expect(
      package,
      contains('.library(name: "mgk-health", targets: ["mgk_health"])'),
    );
    expect(package, contains('.iOS("15.0")'));
    expect(package, contains('.linkedFramework("HealthKit")'));
  });

  test('the Swift has nothing to send, store or print a reading with', () {
    for (final file in <String>[swift, plugin]) {
      final imports = RegExp(
        r'^import (\w+)',
        multiLine: true,
      ).allMatches(file).map((m) => m.group(1)!).toSet();
      expect(
        <String>{'Flutter', 'Foundation', 'HealthKit'}.containsAll(imports),
        isTrue,
        reason: '$imports',
      );
      expect(
        file,
        isNot(
          matches(
            RegExp(
              r'\b(print|debugPrint|dump|NSLog|os_log|Logger)\(|\b(URLSession|'
              r'FileManager|UserDefaults)\b',
            ),
          ),
        ),
      );
    }
  });
}
