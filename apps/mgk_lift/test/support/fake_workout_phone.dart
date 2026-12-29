import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/health/data/lift_health.dart';

/// The iPhone half of the workout channel, over the real channel names.
class FakeWorkoutPhone {
  FakeWorkoutPhone() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(liftWorkoutChannel.methods, (
      call,
    ) async {
      calls.add(call.method);
      onCall?.call(call.method);
      return answers[call.method]?.call();
    });
    messenger.setMockStreamHandler(
      liftWorkoutChannel.eventChannel,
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
      messenger.setMockMethodCallHandler(liftWorkoutChannel.methods, null);
      messenger.setMockStreamHandler(liftWorkoutChannel.eventChannel, null);
    });
  }

  final List<String> calls = <String>[];
  void Function(String method)? onCall;
  MockStreamHandlerEventSink? _sink;

  bool get listenedTo => _sink != null;

  /// What each call answers. One that is missing answers null, as a call that
  /// went well does.
  final Map<String, FutureOr<Object?> Function()> answers =
      <String, FutureOr<Object?> Function()>{
        'isAvailable': () => true,
        'end': () => <String, Object>{
          'readings': 31,
          'averageBpm': 1.6,
          'maximumBpm': 3.2,
          'activeKilocalories': 4.5,
        },
      };

  void reading(num bpm, DateTime at) => send(<String, Object>{
    'type': 'heartRate',
    'bpm': bpm,
    'measuredAtMs': at.millisecondsSinceEpoch,
  });

  void energy(num total) =>
      send(<String, Object>{'type': 'energy', 'activeKilocalories': total});

  void send(Object event) => _sink?.success(event);
}
