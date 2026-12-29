import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:mgk_health/mgk_health.dart';

import 'support/fake_workout_phone.dart';

/// Another app's lists: no steps, and more than one thing written.
const List<HealthDataType> _types = <HealthDataType>[
  HealthDataType.WORKOUT,
  HealthDataType.HEART_RATE,
  HealthDataType.WEIGHT,
];
const Set<HealthDataType> _written = <HealthDataType>{
  HealthDataType.WORKOUT,
  HealthDataType.WEIGHT,
};
const Set<HealthDataType> _live = <HealthDataType>{
  HealthDataType.WORKOUT,
  HealthDataType.HEART_RATE,
};

/// Records what the plugin was asked for.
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

HealthKitWorkouts _source(Health plugin) => HealthKitWorkouts(
  channel: testChannel,
  types: _types,
  writeTypes: _written,
  liveWorkoutTypes: _live,
  ownSourceBundleId: 'test.app',
  health: plugin,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test("the types are the app's own, in its order, and no others", () {
    expect(
      healthTypesToAsk(_types, liveWorkoutTypes: _live, liveWorkouts: true),
      _types,
    );
    expect(
      healthTypesToAsk(_types, liveWorkoutTypes: _live, liveWorkouts: false),
      <HealthDataType>[HealthDataType.WEIGHT],
    );
    expect(
      healthTypesToAsk(
        const <HealthDataType>[],
        liveWorkoutTypes: _live,
        liveWorkouts: true,
      ),
      isEmpty,
    );
  });

  test('the access is one for one, and writes only what the app writes', () {
    expect(healthAccessFor(_types, writeTypes: _written), <HealthDataAccess>[
      HealthDataAccess.READ_WRITE,
      HealthDataAccess.READ,
      HealthDataAccess.READ_WRITE,
    ]);
    expect(
      healthAccessFor(_types, writeTypes: const <HealthDataType>{}),
      everyElement(HealthDataAccess.READ),
    );
  });

  test('the request carries them', () async {
    FakeWorkoutPhone();
    final plugin = _Plugin();
    expect(await _source(plugin).requestAccess(), isTrue);
    expect(plugin.types, _types);
    expect(plugin.permissions, <HealthDataAccess>[
      HealthDataAccess.READ_WRITE,
      HealthDataAccess.READ,
      HealthDataAccess.READ_WRITE,
    ]);
  });

  test("and leaves out a live workout's where none can run", () async {
    final phone = FakeWorkoutPhone();
    final plugin = _Plugin();
    phone.answers['isAvailable'] = () => throw MissingPluginException();
    expect(await _source(plugin).requestAccess(), isTrue);
    expect(plugin.types, <HealthDataType>[HealthDataType.WEIGHT]);
    expect(plugin.permissions, <HealthDataAccess>[HealthDataAccess.READ_WRITE]);
  });

  test('a type to write that is never asked for is caught', () {
    // It has no symptom on a phone: the write is refused, and nothing says so.
    expect(
      () => HealthKitWorkouts(
        channel: testChannel,
        types: const <HealthDataType>[HealthDataType.HEART_RATE],
        writeTypes: _written,
        liveWorkoutTypes: _live,
        ownSourceBundleId: 'test.app',
      ),
      throwsAssertionError,
    );
  });
}
