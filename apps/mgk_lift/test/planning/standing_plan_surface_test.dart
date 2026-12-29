import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/planning/domain/moved_day.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan.dart';
import 'package:mgk_lift/src/features/planning/presentation/standing_plan_surface.dart';

MovementSlot slot(String id, String movement) =>
    MovementSlot(id: id, role: id, movement: movement, sets: 3, reps: 8);

/// Push on Monday, Pull on Wednesday, Legs on Friday.
StandingPlan ppl() => StandingPlan(
  id: 'p',
  name: 'Push / Pull / Legs',
  dayOrder: const <String>['Push', 'Pull', 'Legs'],
  weekdays: const <int>[1, 3, 5],
  slots: <String, List<MovementSlot>>{
    'Push': <MovementSlot>[slot('a', 'Barbell Bench Press')],
    'Pull': <MovementSlot>[slot('b', 'Barbell Row')],
    'Legs': <MovementSlot>[slot('c', 'Barbell Squat')],
  },
);

/// A Monday.
final DateTime monday = DateTime(2026, 8, 17, 9);

Future<void> pump(
  WidgetTester tester, {
  VoidCallback? onGoToTrack,
  ValueChanged<String>? onDoToday,
  String? movedDay,
  DateTime? checkedAt,
  bool offline = false,
}) async {
  tester.view
    ..physicalSize = const Size(1179, 3600)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: StandingPlanSurface(
          plan: ppl(),
          today: monday,
          checkedAt: checkedAt,
          offline: offline,
          onGoToTrack: onGoToTrack,
          onDoToday: onDoToday,
          movedDay: movedDay,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('the sync line (#2)', () {
    testWidgets('says when the server last gave the plan', (tester) async {
      await pump(tester, checkedAt: monday.subtract(const Duration(hours: 2)));
      expect(find.text('Synced 2h ago'), findsOneWidget);
    });

    testWidgets('says when the plan is the copy on the phone', (tester) async {
      // The gym with no signal: the week is still here, and it says which
      // week it is.
      await pump(
        tester,
        checkedAt: monday.subtract(const Duration(hours: 2)),
        offline: true,
      );
      expect(
        find.text('Offline. Showing the plan saved on this phone 2h ago.'),
        findsOneWidget,
      );
      expect(find.textContaining('Synced'), findsNothing);
    });

    testWidgets('says nothing about a plan no server gave', (tester) async {
      await pump(tester);
      expect(find.textContaining('Synced'), findsNothing);
      expect(find.textContaining('Offline'), findsNothing);
    });
  });

  testWidgets('a movement says how much of it the plan asks for', (
    tester,
  ) async {
    // Sets and reps were on the session and not on the plan, so nobody could
    // see what a plan prescribed, or that every coach-built one prescribed the
    // same thing, without starting a session from it.
    await pump(tester);
    expect(find.text('Barbell Bench Press'), findsOneWidget);
    final bench = tester.widget<SetSheet>(find.byType(SetSheet)).lines.single;
    expect(bench.squares.map((s) => s.text), <String>['8', '8', '8']);
  });

  testWidgets('nothing starts here (R8)', (tester) async {
    // Today's session starts from Today, like every session. Two front doors
    // to the same session could disagree.
    await pump(tester, onGoToTrack: () {}, onDoToday: (_) {});
    expect(
      find.textContaining(RegExp('start ', caseSensitive: false)),
      findsNothing,
    );
  });

  testWidgets("today says what today is, and goes to Today", (tester) async {
    var went = 0;
    await pump(tester, onGoToTrack: () => went++, onDoToday: (_) {});

    expect(find.text('Push is on Today, ready to start.'), findsOneWidget);
    await tester.tap(find.text('GO TO TODAY'));
    await tester.pumpAndSettle();
    expect(went, 1);
  });

  testWidgets('another day offers Do it today, for that day', (tester) async {
    final chosen = <String>[];
    await pump(tester, onGoToTrack: () {}, onDoToday: chosen.add);

    await tester.tap(find.text('Wed 19'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DO IT TODAY'));
    await tester.pumpAndSettle();

    expect(chosen, <String>['Pull']);
  });

  testWidgets('a day already brought forward says so, on both days', (
    tester,
  ) async {
    await pump(tester, onGoToTrack: () {}, onDoToday: (_) {}, movedDay: 'Pull');
    expect(find.text('Pull is on Today, brought forward.'), findsOneWidget);

    await tester.tap(find.text('Wed 19'));
    await tester.pumpAndSettle();
    expect(find.text('On Today.'), findsOneWidget);
    expect(find.text('DO IT TODAY'), findsNothing);
  });

  group('a day brought forward (O4)', () {
    test('lasts the day it was chosen for, and no longer', () async {
      final store = InMemoryMovedDay();
      await store.write('Pull', monday);

      expect(await store.read(monday.add(const Duration(hours: 10))), 'Pull');
      expect(await store.read(monday.add(const Duration(days: 1))), isNull);
    });

    test('goes once cleared', () async {
      final store = InMemoryMovedDay();
      await store.write('Pull', monday);
      await store.clear();
      expect(await store.read(monday), isNull);
    });
  });
}
