import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/coaching/presentation/plan_surface.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_shape.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_week.dart';
import 'package:mgk_lift/src/features/planning/domain/slot_history.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan.dart';
import 'package:mgk_lift/src/features/planning/presentation/plan_week_sheet.dart';
import 'package:mgk_lift/src/features/planning/presentation/standing_plan_surface.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/template_movement.dart';
import 'package:mgk_lift/src/features/tracking/presentation/track_surface.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// The Plan tab in Lift's own look (piece L5 of docs/lift-3.0.0.md).

const String _bench = 'Barbell Bench Press';
const String _row = 'Barbell Row';
const String _squat = 'Barbell Back Squat';

/// Thursday 14 January.
final DateTime _now = DateTime(2027, 1, 14, 18);

MovementSlot _slot(
  String movement, {
  int sets = 3,
  int reps = 8,
  bool isMain = true,
}) => MovementSlot(
  id: movement,
  role: 'press',
  movement: movement,
  isMain: isMain,
  sets: sets,
  reps: reps,
);

/// Legs on Monday and Saturday, Pull on Tuesday, Push on Thursday.
StandingPlan _plan({int benchSets = 3, bool benchIsMain = true}) =>
    StandingPlan(
      id: 'p',
      name: 'Legs / Pull / Push',
      dayOrder: const <String>['Legs', 'Pull', 'Push', 'Legs'],
      weekdays: const <int>[1, 2, 4, 6],
      workoutIds: const <String?>['w-legs', 'w-pull', 'w-push', 'w-legs'],
      slots: <String, List<MovementSlot>>{
        'Push': <MovementSlot>[
          _slot(_bench, sets: benchSets, isMain: benchIsMain),
          _slot('Dips'),
        ],
        'Pull': <MovementSlot>[_slot(_row, sets: 4)],
        'Legs': <MovementSlot>[_slot(_squat, sets: 4, reps: 5)],
      },
    );

Session _did(
  String name,
  DateTime at, {
  String? workout,
  String lift = _bench,
  int reps = 8,
  double kg = 60,
}) => Session(
  id: '$name-$at',
  name: name,
  templateId: workout,
  startedAt: at,
  endedAt: at.add(const Duration(hours: 1)),
  exercises: <SessionExercise>[
    SessionExercise(
      id: 'e-$at',
      name: lift,
      orderIndex: 0,
      sets: <SessionSet>[
        for (var i = 0; i < 3; i++)
          SessionSet(
            id: 's-$at-$i',
            setNumber: i + 1,
            reps: reps,
            weightKg: kg,
            isCompleted: true,
          ),
      ],
    ),
  ],
);

final Session _legsMonday = _did('Legs', DateTime(2027, 1, 11, 18));
final Session _pullTuesday = _did('Pull', DateTime(2027, 1, 12, 18));

Finder _dayRow(int weekday) =>
    find.byKey(ValueKey<String>('plan-day-$weekday'));

PlanWeekDay _day(WidgetTester tester, int weekday) =>
    tester.widget<PlanWeekSheet>(find.byType(PlanWeekSheet)).days[weekday - 1];

int _chosen(WidgetTester tester) =>
    tester.widget<PlanWeekSheet>(find.byType(PlanWeekSheet)).chosen;

/// The squares of a day's row that are filled in.
int _filled(WidgetTester tester, int weekday) => tester
    .widgetList<Container>(
      find.descendant(of: _dayRow(weekday), matching: find.byType(Container)),
    )
    .where(
      (c) => switch (c.decoration) {
        BoxDecoration(:final color) => color == AppColors.textPrimary,
        _ => false,
      },
    )
    .length;

String _figure(WidgetTester tester) =>
    tester.widget<HeroFigure>(find.byType(HeroFigure)).figure;

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(393, 2400),
  double textScale = 1,
}) async {
  tester.view
    ..physicalSize = size * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(body: child),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
}

/// What the shell hands the tab: the openings of the plan's own days.
List<OpeningLift> Function(String) _opens(
  StandingPlan plan,
  List<Session> log,
) =>
    (day) => openingLifts(
      <TemplateMovement>[
        for (final s in plan.slots[day]!)
          TemplateMovement(s.movement, sets: s.sets, repTarget: s.reps),
      ],
      log,
      now: _now,
    );

Widget _tab({
  StandingPlan? plan,
  List<Session> log = const <Session>[],
  String? moved,
  bool coachIsOff = false,
  bool isBuilding = false,
  void Function(MovementSlot)? onSwap,
  VoidCallback? onOpenCoach,
}) {
  final shown = planWithHistory(plan ?? _plan(), log);
  return StandingPlanSurface(
    plan: shown,
    today: _now,
    log: log,
    opensWith: _opens(shown, log),
    movedDay: moved,
    coachIsOff: coachIsOff,
    isBuilding: isBuilding,
    onSwap: onSwap,
    onOpenCoach: onOpenCoach,
    onGoToTrack: () {},
    onDoToday: (_) {},
    onEditDay: (_) {},
    onEditWeek: () {},
    onChangeSplit: isBuilding ? null : () {},
    checkedAt: _now.subtract(const Duration(hours: 5)),
    offline: true,
  );
}

void main() {
  group('the count', () {
    final elsewhere = _did('Arms at home', DateTime(2027, 1, 13, 18));
    final lastWeek = _did('Push', DateTime(2027, 1, 7, 18));

    testWidgets("is one behind Today's session, which is the next", (
      tester,
    ) async {
      for (final (log, done) in <(List<Session>, int)>[
        (const <Session>[], 0),
        (<Session>[_legsMonday], 1),
        // Neither a session outside the plan nor last week's is counted.
        (<Session>[lastWeek, _legsMonday, elsewhere, _pullTuesday], 2),
      ]) {
        await _pump(tester, _tab(log: log));
        expect(_figure(tester), '$done OF 4');

        await _pump(tester, TrackSurface(plan: _plan(), log: log, today: _now));
        expect(find.text('SESSION ${done + 1} OF 4'), findsOneWidget);
      }
    });

    testWidgets("is Today's own number once today is done", (tester) async {
      final log = <Session>[
        _legsMonday,
        _pullTuesday,
        _did('Push', DateTime(2027, 1, 14, 9)),
      ];
      await _pump(tester, _tab(log: log));
      expect(_figure(tester), '3 OF 4');
      expect(find.text('Push is done for today.'), findsOneWidget);

      await _pump(tester, TrackSurface(plan: _plan(), log: log, today: _now));
      expect(find.text('SESSION 3 OF 4'), findsOneWidget);
    });

    test('never passes what was planned', () {
      final week = PlanWeek(_plan(), <Session>[
        for (var h = 6; h < 12; h++) _did('Legs', DateTime(2027, 1, 11, h)),
      ], _now);
      expect(week.done, 4);
      expect(week.lifted, <int>{1, 6}, reason: 'there are two leg days');
    });
  });

  group("a day's squares", () {
    testWidgets('are filled only when it was lifted this week', (tester) async {
      await _pump(
        tester,
        _tab(
          log: <Session>[_did('Pull', DateTime(2027, 1, 5, 18)), _legsMonday],
        ),
      );
      expect(_filled(tester, DateTime.monday), 1);
      expect(_filled(tester, DateTime.tuesday), 0);
      expect(_filled(tester, DateTime.thursday), 0);
      expect(
        _filled(tester, DateTime.saturday),
        0,
        reason: 'one session of legs is one of the two leg days',
      );
    });

    test('are filled by the day it was, whenever it was done', () {
      // Monday's legs done on Wednesday, and Pull under another name.
      final week = PlanWeek(_plan(), <Session>[
        _did('Legs', DateTime(2027, 1, 13, 18)),
        _did('Back', DateTime(2027, 1, 14, 9), workout: 'w-pull'),
      ], _now);
      expect(week.lifted, <int>{DateTime.monday, DateTime.tuesday});
      expect(week.isDoneToday('Pull'), isTrue);
      expect(week.isDoneToday('Legs'), isFalse);
    });

    test('Saturday done on Saturday is Saturday', () {
      final week = PlanWeek(_plan(), <Session>[
        _did('Legs', DateTime(2027, 1, 16, 9)),
      ], DateTime(2027, 1, 16, 18));
      expect(week.lifted, <int>{DateTime.saturday});
    });
  });

  group('choosing a day', () {
    testWidgets('opens on today, and a press opens another', (tester) async {
      await _pump(tester, _tab());
      expect(_chosen(tester), DateTime.thursday);
      expect(find.text('THURSDAY, TODAY'), findsOneWidget);
      expect(find.text(_bench), findsOneWidget);

      await tester.tap(_dayRow(DateTime.tuesday));
      await tester.pumpAndSettle();
      expect(_chosen(tester), DateTime.tuesday);
      expect(find.text('TUESDAY'), findsOneWidget);
      expect(find.text(_row), findsOneWidget);
      expect(find.text(_bench), findsNothing);
      expect(find.text('DO IT TODAY'), findsOneWidget);
      expect(find.text('GO TO TODAY'), findsNothing);
      expect(find.text('Edit Pull'), findsOneWidget);
    });

    testWidgets('a rest day can be chosen, and asks for nothing', (
      tester,
    ) async {
      await _pump(tester, _tab());
      await tester.tap(_dayRow(DateTime.friday));
      await tester.pumpAndSettle();
      expect(find.text('No session on this day.'), findsOneWidget);
      expect(find.byType(SetSheet), findsNothing);
      expect(find.text('DO IT TODAY'), findsNothing);
      expect(find.textContaining('Edit '), findsNothing);
    });

    testWidgets('on a small phone the day is brought into view', (
      tester,
    ) async {
      await _pump(tester, _tab(), size: const Size(320, 568));
      await tester.tap(_dayRow(DateTime.monday));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('MONDAY')).bottom, lessThan(568));
    });

    testWidgets('a row is said whole, and says it is chosen', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, _tab(log: <Session>[_legsMonday]));
      expect(
        tester.getSemantics(_dayRow(DateTime.monday)),
        isSemantics(
          label: 'Monday 11, Legs, done, 1 lift, 4 sets',
          isButton: true,
          isSelected: false,
        ),
      );
      semantics.dispose();
    });
  });

  testWidgets('a day brought forward is marked where it was and today', (
    tester,
  ) async {
    await _pump(tester, _tab(moved: 'Pull'));
    expect(_day(tester, DateTime.tuesday).under, <String>['On Today']);
    expect(_day(tester, DateTime.thursday).under, <String>[
      'Pull brought forward',
    ]);
    expect(find.text('Pull is on Today, brought forward.'), findsOneWidget);
  });

  testWidgets('one from another plan is not', (tester) async {
    await _pump(tester, _tab(moved: 'Upper'));
    expect(find.textContaining('brought forward'), findsNothing);
    expect(find.text('Push is on Today, ready to start.'), findsOneWidget);
  });

  group("today's line", () {
    testWidgets('is the lift that goes up, at the weight it opens on', (
      tester,
    ) async {
      final log = <Session>[_did('Push', DateTime(2027, 1, 7, 18))];
      await _pump(tester, _tab(log: log));
      expect(_day(tester, DateTime.thursday).under, <String>[
        '$_bench to 62.5 kg',
      ]);
      final line = tester.widget<SetSheet>(find.byType(SetSheet)).lines.first;
      expect((line.end, line.mark), ('62.5', '+2.5'));
    });

    testWidgets('is not there when nothing goes up', (tester) async {
      final log = <Session>[_did('Push', DateTime(2027, 1, 7, 18), reps: 6)];
      await _pump(tester, _tab(log: log));
      expect(_day(tester, DateTime.thursday).under, isEmpty);
    });

    testWidgets('nor once today is done', (tester) async {
      final log = <Session>[_did('Push', DateTime(2027, 1, 14, 9))];
      await _pump(tester, _tab(log: log));
      expect(_day(tester, DateTime.thursday).under, isEmpty);
    });
  });

  testWidgets('a stale lift is said on its day, and can be swapped', (
    tester,
  ) async {
    MovementSlot? swapped;
    await _pump(
      tester,
      _tab(
        plan: _plan(benchIsMain: false),
        log: <Session>[
          for (var week = 7; week > 0; week--)
            _did('Push', _now.subtract(Duration(days: 7 * week)), reps: 6),
        ],
        onSwap: (slot) => swapped = slot,
      ),
    );
    expect(_day(tester, DateTime.thursday).under, <String>[
      '1 lift gone stale',
    ]);
    expect(find.text('gone stale'), findsOneWidget);
    expect(
      find.text('$_bench has not moved in 6 sessions. Its role here: press.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Swap $_bench'));
    expect(swapped?.movement, _bench);
  });

  group('the plan as a whole', () {
    test('times a week counts days, not names', () {
      final times = PlanShape.timesAWeek(_plan());
      expect(times['Legs'], 2);
      expect(times['Chest'], 1);
      expect(times['Back'], 1);
    });

    testWidgets('says how often each part is trained', (tester) async {
      await _pump(tester, _tab());
      expect(find.text('Legs 2'), findsOneWidget);
      expect(find.text('Chest 1'), findsOneWidget);
      expect(find.text('Legs / Pull / Push'), findsOneWidget);
      expect(find.text('5 lifts and 18 sets a week.'), findsOneWidget);
    });

    testWidgets("a note is the coach's to say, until it is off", (
      tester,
    ) async {
      final plan = _plan(benchSets: 12);
      final note = PlanShape.notes(plan).first;
      await _pump(tester, _tab(plan: plan));
      expect(find.widgetWithText(CoachFrame, note), findsOneWidget);
      // With nowhere to go, it is something said and not something to press.
      expect(
        tester.widget<CoachFrame>(find.widgetWithText(CoachFrame, note)).onTap,
        isNull,
      );

      var opened = 0;
      await _pump(tester, _tab(plan: plan, onOpenCoach: () => opened++));
      await tester.ensureVisible(find.widgetWithText(CoachFrame, note));
      await tester.tap(find.widgetWithText(CoachFrame, note));
      expect(opened, 1);

      await _pump(tester, _tab(plan: plan, coachIsOff: true));
      expect(find.byType(CoachFrame), findsNothing);
      expect(find.text(note), findsOneWidget);
    });

    testWidgets('a plan being replaced says so, and is not edited', (
      tester,
    ) async {
      await _pump(tester, _tab(isBuilding: true));
      expect(find.text('Building your new plan…'), findsOneWidget);
      final edit = tester.widget<SlabButton>(
        find.widgetWithText(SlabButton, 'EDIT THE WEEK'),
      );
      expect(edit.onPressed, isNull);
      expect(find.text('Ask the coach for a new plan'), findsNothing);
    });
  });

  group('before there is a plan', () {
    testWidgets('the offer sells and restores', (tester) async {
      var sold = 0;
      var restored = 0;
      await _pump(
        tester,
        PlanSurface(
          onSubscribe: () => sold++,
          onRestore: () async => restored++,
        ),
      );
      await tester.tap(find.text('START COACHING'));
      await tester.tap(find.text('Restore purchases'));
      await tester.pump();
      expect((sold, restored), (1, 1));
    });

    testWidgets('a subscriber builds one, or uses their own', (tester) async {
      var built = 0;
      var own = 0;
      await _pump(
        tester,
        PlanSurface(
          isEntitled: true,
          onBuildPlan: () => built++,
          onEditWeek: () => own++,
        ),
      );
      await tester.tap(find.text('BUILD A PLAN'));
      await tester.tap(find.text('Use my own workouts'));
      expect((built, own), (1, 1));
    });

    testWidgets('building takes the buttons away', (tester) async {
      await _pump(
        tester,
        PlanSurface(isEntitled: true, isBuilding: true, onEditWeek: () {}),
      );
      expect(find.text('Building your plan…'), findsOneWidget);
      expect(find.byType(SlabButton), findsNothing);
      expect(find.text('Use my own workouts'), findsNothing);
    });

    testWidgets('the coach switched off is why, and not the signal', (
      tester,
    ) async {
      await _pump(
        tester,
        const PlanSurface(isEntitled: true, coachIsOff: true),
      );
      expect(find.textContaining('The AI coach is off'), findsOneWidget);
      expect(find.textContaining('needs a connection'), findsNothing);
    });
  });

  group('fits', () {
    final states = <String, Widget Function()>{
      'a plan': () => _tab(
        plan: _plan(benchSets: 12, benchIsMain: false),
        moved: 'Pull',
        log: <Session>[
          for (var week = 7; week > 0; week--)
            _did('Push', _now.subtract(Duration(days: 7 * week)), reps: 6),
          _legsMonday,
        ],
        onSwap: (_) {},
      ),
      'the offer': () =>
          PlanSurface(onSubscribe: () {}, onRestore: () async {}),
      'no plan': () => PlanSurface(isEntitled: true, onEditWeek: () {}),
      'building': () => const PlanSurface(isEntitled: true, isBuilding: true),
    };
    for (final (size, scale) in const <(Size, double)>[
      (Size(320, 568), 1),
      (Size(393, 852), 2),
      (Size(320, 568), 2),
    ]) {
      for (final MapEntry(key: name, value: build) in states.entries) {
        testWidgets('$name at ${size.width.round()} wide, text x$scale', (
          tester,
        ) async {
          await _pump(tester, build(), size: size, textScale: scale);
          expect(tester.takeException(), isNull);
          if (name != 'a plan') return;
          for (var weekday = 1; weekday <= 7; weekday++) {
            await tester.ensureVisible(_dayRow(weekday));
            await tester.tap(_dayRow(weekday));
            await tester.pumpAndSettle();
            expect(_chosen(tester), weekday);
            expect(tester.takeException(), isNull);
          }
        });
      }
    }
  });
}
