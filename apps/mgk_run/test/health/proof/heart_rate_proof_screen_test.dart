import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/health/proof/channel_workout_proof.dart';
import 'package:mgk_run/src/features/health/proof/heart_rate_proof_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// The proof screen against a fake of the iPhone half, over the real channel
/// names, so the parsing is covered as well as the screen.
void main() {
  const methods = ChannelWorkoutProof.methods;
  const events = ChannelWorkoutProof.eventChannel;

  late MockStreamHandlerEventSink sink;
  late List<String> calls;

  void answerWith(FutureOr<Object?> Function(MethodCall call) handler) {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call.method);
      return handler(call);
    });
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(
        onListen: (_, s) {
          sink = s;
        },
      ),
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(methods, null);
      messenger.setMockStreamHandler(events, null);
    });
  }

  Object? working(MethodCall call) => switch (call.method) {
    'isAvailable' => true,
    'requestAuthorization' => <String, Object>{
      'asked': true,
      'canSaveWorkouts': 'yes',
    },
    'start' => <String, Object>{
      'startedAtMs': DateTime.now().millisecondsSinceEpoch,
    },
    'end' => <String, Object>{
      'saved': 'yes',
      'averageBpm': 141.6,
      'maximumBpm': 163.0,
      'activeKilocalories': 98.2,
      'durationSeconds': 605.0,
    },
    'discard' => true,
    _ => null,
  };

  Future<void> pump(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.dark, home: const HeartRateProofScreen()),
    );
    await tester.pumpAndSettle();
  }

  setUp(() => calls = <String>[]);

  testWidgets('shows a run from permission to summary', (tester) async {
    answerWith(working);
    await pump(tester);

    await tester.tap(find.text('Ask for Health permission'));
    await tester.pumpAndSettle();
    expect(find.textContaining('may save workouts: yes'), findsOneWidget);

    await tester.tap(find.text('Start'));
    await tester.pump();
    await tester.pump();

    final now = DateTime.now().millisecondsSinceEpoch;
    sink.success(<String, Object>{
      'type': 'state',
      'from': 'not started',
      'to': 'running',
    });
    sink.success(<String, Object>{
      'type': 'heartRate',
      'bpm': 128.0,
      'measuredAtMs': now,
      'receivedAtMs': now + 1000,
    });
    sink.success(<String, Object>{
      'type': 'heartRate',
      'bpm': 131.0,
      'measuredAtMs': now + 30000,
      'receivedAtMs': now + 31000,
    });
    sink.success(<String, Object>{'type': 'source', 'device': 'A sensor'});
    sink.success(<String, Object>{'type': 'energy', 'activeKilocalories': 12});
    await tester.pump();
    await tester.pump();

    expect(tester.widget<Text>(find.byKey(const Key('proof-bpm'))).data, '131');
    expect(find.text('2'), findsOneWidget);
    expect(find.text('30 s'), findsOneWidget);
    expect(find.text('device A sensor'), findsOneWidget);
    expect(find.text('12 kcal'), findsOneWidget);
    expect(find.textContaining('No heart rate for 30 s'), findsOneWidget);

    await tester.tap(find.text('End and save'));
    await tester.pumpAndSettle();
    expect(find.text('142 bpm'), findsOneWidget);
    expect(find.text('163 bpm'), findsOneWidget);
    expect(find.text('98 kcal'), findsOneWidget);
    expect(find.text('10:05'), findsOneWidget);
    expect(find.textContaining('Workout saved: yes'), findsOneWidget);
    expect(calls, <String>[
      'isAvailable',
      'requestAuthorization',
      'start',
      'end',
    ]);
  });

  testWidgets('a figure Health had nothing for reads none, never 0', (
    tester,
  ) async {
    answerWith(
      (call) => call.method == 'end'
          ? <String, Object>{'saved': 'unknown'}
          : working(call),
    );
    await pump(tester);
    await tester.tap(find.text('Start'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('End and save'));
    await tester.pumpAndSettle();

    expect(find.text('0 bpm'), findsNothing);
    expect(find.text('0 kcal'), findsNothing);
    expect(find.text('unknown'), findsOneWidget);
  });

  testWidgets('errors are listed, and a lost session can be started again', (
    tester,
  ) async {
    answerWith(working);
    await pump(tester);
    await tester.tap(find.text('Start'));
    await tester.pump();
    await tester.pump();
    expect(find.text('End and save'), findsOneWidget);

    sink.success(<String, Object>{
      'type': 'error',
      'step': 'session',
      'domain': 'com.apple.healthkit',
      'code': 8,
      'message': 'Another session started',
    });
    sink.success(<String, Object>{'type': 'lost', 'message': 'It failed.'});
    await tester.pumpAndSettle();

    expect(
      find.textContaining('com.apple.healthkit 8, Another session started'),
      findsOneWidget,
    );
    expect(find.text('Start'), findsOneWidget);
  });

  testWidgets('a refused start is shown and nothing throws', (tester) async {
    answerWith(
      (call) => call.method == 'start'
          ? throw PlatformException(code: 'create_failed', message: 'Refused')
          : working(call),
    );
    await pump(tester);
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    expect(find.textContaining('create_failed, Refused'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
  });

  testWidgets('with no iPhone half the screen says so', (tester) async {
    answerWith((call) => throw MissingPluginException());
    await pump(tester);

    expect(find.textContaining('this build has no iPhone half'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
