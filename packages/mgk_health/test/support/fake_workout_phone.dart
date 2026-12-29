import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_health/mgk_health.dart';

/// The channel of an app that does not exist, so nothing in this package's
/// tests can pass by knowing a real one's names.
const WorkoutChannel testChannel = WorkoutChannel(
  methodName: 'test.app/workout',
  eventName: 'test.app/workout/events',
);

/// The iPhone half of [channel], over the real messenger.
///
/// Run's tests have one like it, over Run's names: test code cannot be shared
/// without putting `flutter_test` in `lib/`.
class FakeWorkoutPhone {
  FakeWorkoutPhone([WorkoutChannel channel = testChannel]) {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel.methods, (call) async {
      calls.add(call.method);
      return answers[call.method]?.call();
    });
    messenger.setMockStreamHandler(
      channel.eventChannel,
      MockStreamHandler.inline(
        onListen: (_, sink) {
          _sink = sink;
        },
        onCancel: (_) {
          _sink = null;
        },
      ),
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel.methods, null);
      messenger.setMockStreamHandler(channel.eventChannel, null);
    });
  }

  final List<String> calls = <String>[];
  MockStreamHandlerEventSink? _sink;

  bool get listenedTo => _sink != null;

  /// What each call answers. One that is missing answers null, as a call that
  /// went well does.
  final Map<String, FutureOr<Object?> Function()> answers =
      <String, FutureOr<Object?> Function()>{'isAvailable': () => true};

  void reading(num bpm, DateTime at) => send(<String, Object>{
    'type': 'heartRate',
    'bpm': bpm,
    'measuredAtMs': at.millisecondsSinceEpoch,
  });

  void energy(num total) =>
      send(<String, Object>{'type': 'energy', 'activeKilocalories': total});

  void send(Object event) => _sink?.success(event);
}
