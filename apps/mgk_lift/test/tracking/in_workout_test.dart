import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/core/database/app_database.dart' show AppDatabase;
import 'package:mgk_lift/src/features/stats/presentation/exercise_stats_screen.dart';
import 'package:mgk_lift/src/features/tracking/data/drift_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/rest_alerts.dart';
import 'package:mgk_lift/src/features/tracking/domain/rest_lengths.dart';
import 'package:mgk_lift/src/features/tracking/presentation/active_session_screen.dart';
import 'package:mgk_lift/src/features/tracking/presentation/exercise_picker_sheet.dart';
import 'package:mgk_lift/src/features/tracking/presentation/set_number_field.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/settings/domain/unit_preferences.dart';
import 'package:mgk_lift/src/features/settings/presentation/settings_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'session_driver.dart';

/// The in-workout gaps the 2026-09-29 competitor research found, closed:
/// a rest alert that reaches a locked phone, rest remembered per movement,
/// the timer's first offer of alerts, a swap for everybody, and reordering —
/// since 29 October by holding a movement where it sits.
void main() {
  late AppDatabase db;
  late DriftSessionRecorder recorder;
  var counter = 0;
  final now = DateTime(2026, 9, 29, 18);

  setUp(() {
    counter = 0;
    db = AppDatabase.memory();
    recorder = DriftSessionRecorder(db, idFactory: () => 'id-${++counter}');
  });

  tearDown(() async => db.close());

  /// A session with one movement per name, two sets each, reps filled so they
  /// can be logged.
  Future<void> seed(List<String> names) async {
    await recorder.start();
    for (final name in names) {
      final session = await recorder.addExercise(name);
      final exercise = session.exercises.last;
      await recorder.addSet(exercise.id);
      await recorder.addSet(exercise.id);
      final sets = (await recorder.current())!.exercises.last.sets;
      for (final s in sets) {
        await recorder.updateSet(s.id, reps: 5, weightKg: 100);
      }
    }
  }

  Future<void> pump(
    WidgetTester tester, {
    RestAlerts? alerts,
    RestLengths? lengths,
  }) async {
    tester.view
      ..physicalSize = const Size(1179, 2556)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final session = (await recorder.current())!;
    await tester.pumpWidget(
      MaterialApp(
        home: ActiveSessionScreen(
          recorder: recorder,
          session: session,
          now: now,
          restAlerts: alerts,
          restLengths: lengths,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> logFirst(WidgetTester tester) async {
    await logSet(tester);
    await tester.pumpAndSettle();
  }

  /// Through the states a real app passes, in order.
  Future<void> background(WidgetTester tester) async {
    for (final state in <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump();
    }
  }

  Future<void> foreground(WidgetTester tester) async {
    for (final state in <AppLifecycleState>[
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump();
    }
  }

  group('the rest alert', () {
    testWidgets('a rest running when the phone locks becomes a system alert '
        'at its end, naming the next set', (tester) async {
      await seed(<String>['Bench press']);
      final alerts = FakeRestAlerts();
      await pump(tester, alerts: alerts);

      await logFirst(tester);
      await background(tester);

      expect(alerts.scheduledAt, now.add(const Duration(seconds: 90)));
      expect(alerts.scheduledBody, 'Next: Bench press, set 2.');
    });

    testWidgets('coming back withdraws it, so there is never a second buzz', (
      tester,
    ) async {
      await seed(<String>['Bench press']);
      final alerts = FakeRestAlerts();
      await pump(tester, alerts: alerts);

      await logFirst(tester);
      await background(tester);
      await foreground(tester);

      expect(alerts.scheduledAt, isNull);
      expect(alerts.calls.last, 'cancel');
    });

    testWidgets('no rest running, nothing scheduled', (tester) async {
      await seed(<String>['Bench press']);
      final alerts = FakeRestAlerts();
      await pump(tester, alerts: alerts);

      await background(tester);

      expect(alerts.calls, isNot(contains('schedule')));
    });

    testWidgets('it is offered once, beside the first rest, and Turn on asks', (
      tester,
    ) async {
      await seed(<String>['Bench press']);
      final alerts = FakeRestAlerts(isAllowed: false, wasAsked: false);
      await pump(tester, alerts: alerts);

      await logFirst(tester);
      expect(find.textContaining('buzz when rest is over'), findsOneWidget);
      // Offered is answered: never offered again, whatever they do next.
      expect(alerts.wasAsked, isTrue);

      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();
      expect(alerts.calls, contains('ask'));
    });

    testWidgets('it is not offered to somebody who already allowed it', (
      tester,
    ) async {
      await seed(<String>['Bench press']);
      final alerts = FakeRestAlerts(wasAsked: false);
      await pump(tester, alerts: alerts);

      await logFirst(tester);
      expect(find.textContaining('buzz when rest is over'), findsNothing);
    });
  });

  group('rest per movement', () {
    testWidgets('a movement starts the rest its lifter last settled on', (
      tester,
    ) async {
      await seed(<String>['Squat']);
      await pump(
        tester,
        lengths: InMemoryRestLengths(<String, Duration>{
          'squat': const Duration(minutes: 3),
        }),
      );

      await logFirst(tester);

      expect(find.text('3:00'), findsOneWidget);
    });

    testWidgets('an adjustment is remembered for that movement', (
      tester,
    ) async {
      await seed(<String>['Squat']);
      final lengths = InMemoryRestLengths();
      await pump(tester, lengths: lengths);

      await logFirst(tester);
      await tester.tap(find.text('+30s'));
      await tester.pumpAndSettle();

      expect((await lengths.all())['squat'], const Duration(minutes: 2));
    });
  });

  group('the way back, in Settings', () {
    Future<void> openSettings(WidgetTester tester, RestAlerts alerts) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SettingsScreen(
            initial: const UnitPreferences(),
            restAlerts: alerts,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('off, a tap asks, and the row says what happened', (
      tester,
    ) async {
      final alerts = FakeRestAlerts(isAllowed: false);
      await openSettings(tester, alerts);
      expect(find.widgetWithText(SettingsRow, 'Off'), findsOneWidget);

      alerts.isAllowed = true;
      await tester.tap(find.text('Rest timer alerts'));
      await tester.pumpAndSettle();

      expect(alerts.calls, contains('ask'));
      expect(find.widgetWithText(SettingsRow, 'On'), findsOneWidget);
      // What On means, behind the row.
      await tester.tap(find.text('Rest timer alerts'));
      await tester.pumpAndSettle();
      expect(find.textContaining('A buzz when rest is over'), findsOne);
    });

    testWidgets('refused by the phone, it says where the switch is', (
      tester,
    ) async {
      final alerts = FakeRestAlerts(isAllowed: false);
      await openSettings(tester, alerts);
      await tester.tap(find.text('Rest timer alerts'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(SettingsRow, 'Not allowed'), findsOneWidget);

      await tester.tap(find.text('Rest timer alerts'));
      await tester.pumpAndSettle();
      expect(find.textContaining("your phone's settings"), findsOneWidget);
    });
  });

  group('the movement itself', () {
    testWidgets('with no coach, swap picks a replacement by hand', (
      tester,
    ) async {
      await seed(<String>['Cable fly']);
      await pump(tester);

      await tester.tap(find.byTooltip('Swap this out'));
      await tester.pumpAndSettle();
      expect(find.text('REPLACE CABLE FLY'), findsOneWidget);

      // The picker's own search field, not a set's field on the screen behind.
      await tester.enterText(
        find.descendant(
          of: find.byType(ExercisePickerSheet),
          matching: find.byType(TextField),
        ),
        'Pec deck',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Add "Pec deck"'));
      await tester.pumpAndSettle();

      final names = (await recorder.current())!.exercises
          .map((e) => e.name)
          .toList();
      expect(names, <String>['Pec deck']);
      // The work that was left comes with it.
      expect((await recorder.current())!.exercises.single.sets, hasLength(2));
    });
  });

  /// Reordering, in place (decision 0005): a movement is held by its name on
  /// the sheet and dragged where it sits. Its row goes with it, squares and
  /// all, so nothing has to fold first.
  group('moving a movement, by holding it', () {
    Future<List<String>> storedOrder() async => <String>[
      for (final e in (await recorder.current())!.exercises) e.name,
    ];

    /// From one row of the sheet to the next, a little past the middle.
    const row = 52.0;

    /// Holds [from] past the long-press delay, drags it by [by] in small steps
    /// as a thumb would, and lets go.
    Future<void> holdAndDrag(
      WidgetTester tester,
      Finder from,
      Offset by, {
      Duration hold = const Duration(milliseconds: 600),
    }) async {
      final gesture = await tester.startGesture(tester.getCenter(from));
      await tester.pump(hold);
      const steps = 12;
      for (var i = 0; i < steps; i++) {
        await gesture.moveBy(by / steps.toDouble());
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
    }

    /// Every haptic asked of the platform, by type.
    List<String> recordHaptics(WidgetTester tester) {
      final haptics = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add('${call.arguments}');
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      return haptics;
    }

    testWidgets('held by its name and dragged up, a movement moves, sets and '
        'all, and is written', (tester) async {
      await seed(<String>['Bench press', 'Incline press']);
      await pump(tester);
      final haptics = recordHaptics(tester);

      await holdAndDrag(
        tester,
        liftName('Incline press'),
        const Offset(0, -row),
      );

      expect(await storedOrder(), <String>['Incline press', 'Bench press']);
      final stored = (await recorder.current())!.exercises;
      expect(stored.map((e) => e.orderIndex), <int>[0, 1]);
      expect(stored.first.sets, hasLength(2), reason: 'its sets go with it');
      // On disk, so a recorder opened afresh — the app after a restart —
      // reads the same order.
      expect(
        (await DriftSessionRecorder(
          db,
        ).current())!.exercises.map((e) => e.name),
        <String>['Incline press', 'Bench press'],
      );
      // And the screen agrees, without waiting to be reopened.
      expect(
        tester.getTopLeft(liftName('Incline press')).dy,
        lessThan(tester.getTopLeft(liftName('Bench press')).dy),
      );
      // One light tick, as it lifted; nothing on the drop.
      expect(haptics, <String>['HapticFeedbackType.selectionClick']);
    });

    testWidgets('the set in hand is still in hand when its lift has moved', (
      tester,
    ) async {
      await seed(<String>['Bench press', 'Incline press']);
      await pump(tester);
      expect(heading('Bench press, set 1 of 2'), findsOneWidget);

      await holdAndDrag(
        tester,
        liftName('Incline press'),
        const Offset(0, -row),
      );
      expect(heading('Bench press, set 1 of 2'), findsOneWidget);
    });

    testWidgets('held still in a sheet longer than its room, a lift stays '
        'where it is', (tester) async {
      final names = <String>[for (var i = 1; i <= 16; i++) 'Lift number $i'];
      await seed(names);
      await pump(tester);
      final sheet = find.descendant(
        of: find.byType(SetSheet),
        matching: find.byType(Scrollable),
      );
      await tester.drag(sheet.first, const Offset(0, -5000));
      await tester.pumpAndSettle();
      final thumb = tester.getCenter(liftName('Lift number 16'));

      final gesture = await tester.startGesture(thumb);
      await tester.pump(const Duration(milliseconds: 600));
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(
        tester.getCenter(find.text('Lift number 16').last).dy,
        moreOrLessEquals(thumb.dy, epsilon: 3),
      );
      await gesture.up();
      await tester.pumpAndSettle();

      expect(await storedOrder(), names);
      expect(
        tester.getCenter(liftName('Lift number 16')).dy,
        moreOrLessEquals(thumb.dy, epsilon: 1),
      );
    });

    testWidgets('carried to the edge, the sheet scrolls to take it further', (
      tester,
    ) async {
      final names = <String>[for (var i = 1; i <= 16; i++) 'Lift number $i'];
      await seed(names);
      await pump(tester);
      final foot = tester.getBottomLeft(find.byType(SetSheet)).dy;

      final from = tester.getCenter(liftName('Lift number 2'));
      final gesture = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 600));
      for (var i = 0; i < 20; i++) {
        await gesture.moveBy(Offset(0, (foot - 10 - from.dy) / 20));
        await tester.pump(const Duration(milliseconds: 16));
      }
      for (var i = 0; i < 300; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      await gesture.up();
      await tester.pumpAndSettle();

      expect((await storedOrder()).indexOf('Lift number 2'), greaterThan(10));
    });

    testWidgets('a finished movement is held like any other', (tester) async {
      await seed(<String>['Bench press', 'Incline press']);
      for (final s in (await recorder.current())!.exercises.first.sets) {
        await recorder.updateSet(s.id, isCompleted: true);
      }
      await pump(tester);

      await holdAndDrag(tester, liftName('Bench press'), const Offset(0, row));
      expect(await storedOrder(), <String>['Incline press', 'Bench press']);
    });

    testWidgets('a tap is still a tap: a number takes the keyboard, and a '
        'name takes its lift in hand', (tester) async {
      await seed(<String>['Bench press', 'Incline press']);
      await pump(tester);

      await tester.tap(find.byType(SetNumberField).first);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'weight');
      await leaveField(tester);

      await tester.tap(liftName('Incline press'));
      await tester.pumpAndSettle();
      expect(heading('Incline press, set 1 of 2'), findsOneWidget);
      expect(await storedOrder(), <String>['Bench press', 'Incline press']);
    });

    testWidgets('held on a square, nothing lifts: its menu opens', (
      tester,
    ) async {
      await seed(<String>['Bench press', 'Incline press']);
      await pump(tester);

      await holdAndDrag(
        tester,
        square('Incline press', 'set 1'),
        const Offset(0, -row),
        hold: const Duration(seconds: 1),
      );

      expect(find.text('Warm-up'), findsOneWidget);
      expect(await storedOrder(), <String>['Bench press', 'Incline press']);
    });

    testWidgets("a screen reader moves it with the list's own actions", (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await seed(<String>['Bench press', 'Incline press']);
      await pump(tester);

      // The list gives every card Move up, Move down, Move to the start and
      // Move to the end. Only the first card can move down.
      const moveDown = CustomSemanticsAction(label: 'Move down');
      final id = CustomSemanticsAction.getIdentifier(moveDown);
      tester.semantics.customAction(
        find.semantics.byPredicate(
          (node) =>
              node.getSemanticsData().customSemanticsActionIds?.contains(id) ??
              false,
        ),
        moveDown,
      );
      await tester.pumpAndSettle();

      expect(await storedOrder(), <String>['Incline press', 'Bench press']);
      semantics.dispose();
    });

    testWidgets('the button and its sheet are gone', (tester) async {
      await seed(<String>['Bench press', 'Incline press']);
      await pump(tester);
      expect(find.text('Reorder movements'), findsNothing);
      expect(find.byIcon(Icons.swap_vert), findsNothing);
    });

    testWidgets('one movement has nothing to hold', (tester) async {
      await seed(<String>['Bench press']);
      await pump(tester);
      expect(find.byType(ReorderableDelayedDragStartListener), findsNothing);

      final haptics = recordHaptics(tester);
      await holdAndDrag(tester, liftName('Bench press'), const Offset(0, 200));
      expect(haptics, isEmpty, reason: 'nothing lifted');
      expect(await storedOrder(), <String>['Bench press']);
    });
  });

  testWidgets("a movement's stats open from its menu, mid-session", (
    tester,
  ) async {
    await seed(<String>['Barbell Bench Press']);
    await pump(tester);

    await liftMenu(tester, 'How this lift is going');

    expect(find.byType(ExerciseStatsScreen), findsOneWidget);
    // Nothing from this session counts until it is finished.
    expect(find.textContaining('Nothing logged on this yet'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ActiveSessionScreen), findsOneWidget);
  });
}
