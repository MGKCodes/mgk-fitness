import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/presentation/session_menus.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import 'phone_sizes.dart';

SessionExercise _lift(int sets) => SessionExercise(
  id: 'e',
  name: 'Dumbbell Shoulder Press',
  orderIndex: 0,
  sets: <SessionSet>[
    for (var n = 1; n <= sets; n++)
      SessionSet(id: 's$n', setNumber: n, reps: 8, weightKg: 20),
  ],
);

Session _session(List<SessionExercise> lifts) => Session(
  id: 's',
  name: 'Push',
  startedAt: DateTime(2027, 1, 14, 18),
  exercises: lifts,
);

typedef _Ask = Future<Object?> Function(BuildContext);

_Ask _liftMenu(SessionExercise lift, {bool canAsk = true}) =>
    (context) => showLiftMenu(
      context,
      spot: (lift: lift, set: lift.sets.isEmpty ? null : lift.sets.first),
      about: 'Shoulders, dumbbell',
      lastTime: 'Last time 20 kg for 8, 7, 6',
      canAsk: canAsk,
    );

_Ask _sessionMenu(List<SessionExercise> lifts, {bool editing = false}) =>
    (context) => showSessionMenu(
      context,
      session: _session(lifts),
      unit: MassUnit.kilograms,
      editing: editing,
    );

void main() {
  Future<List<Object?>> open(
    WidgetTester tester,
    _Ask ask, {
    Size size = const Size(393, 852),
    double text = 1,
  }) async {
    final given = <Object?>[];
    await pumpPhone(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => given.add(await ask(context)),
            child: const Text('open'),
          ),
        ),
      ),
      size: size,
      text: text,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return given;
  }

  /// The rows, top to bottom.
  List<String> rows(WidgetTester tester) => <String>[
    for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
      (tile.title! as Text).data!,
  ];

  testWidgets("a lift's menu: every row, in order, on plain ground", (
    tester,
  ) async {
    await open(tester, _liftMenu(_lift(3)));
    expect(rows(tester), <String>[
      'Add a set',
      'Remove set 1',
      'Swap with the coach',
      'Replace with another lift',
      'How this lift is going',
      'Remove Dumbbell Shoulder Press',
    ]);
    expect(find.byType(GlassSurface), findsNothing);
  });

  testWidgets('what takes something away is red', (tester) async {
    await open(tester, _liftMenu(_lift(3)));
    Color? ink(String row) => tester.widget<Text>(find.text(row)).style?.color;
    expect(ink('Remove set 1'), AppColors.danger);
    expect(ink('Remove Dumbbell Shoulder Press'), AppColors.danger);
    expect(ink('Add a set'), AppColors.textPrimary);
  });

  testWidgets('a lift with no sets, and no coach to ask', (tester) async {
    await open(tester, _liftMenu(_lift(0), canAsk: false));
    expect(rows(tester), <String>[
      'Add first set',
      'Replace with another lift',
      'How this lift is going',
      'Remove Dumbbell Shoulder Press',
    ]);
    expect(find.byType(ChoiceTag), findsNothing);
  });

  testWidgets('the kind the set is now is the one filled', (tester) async {
    final given = await open(tester, _liftMenu(_lift(3)));
    final tags = tester.widgetList<ChoiceTag>(find.byType(ChoiceTag));
    expect(
      <(String, bool)>[for (final t in tags) (t.label, t.selected)],
      const <(String, bool)>[
        ('Working', true),
        ('Warm-up', false),
        ('Drop set', false),
        ('To failure', false),
      ],
    );
    await tester.tap(find.text('Drop set'));
    await tester.pumpAndSettle();
    expect((given.single! as ChooseType).type, SetType.dropSet);
  });

  testWidgets('dismissed, nothing was chosen', (tester) async {
    final given = await open(tester, _liftMenu(_lift(3)));
    await tester.tapAt(const Offset(200, 30));
    await tester.pumpAndSettle();
    expect(given, <Object?>[null]);
  });

  testWidgets("a past session's menu does not discard", (tester) async {
    await open(
      tester,
      _sessionMenu(<SessionExercise>[_lift(3)], editing: true),
    );
    expect(find.text('To delete it, go back to its page.'), findsOneWidget);
    expect(find.text('Discard session'), findsNothing);
  });

  for (final phone in kTightPhones) {
    for (final (name, ask, last) in <(String, _Ask, String)>[
      ('a lift', _liftMenu(_lift(3)), 'Remove Dumbbell Shoulder Press'),
      (
        'a lift with all the sets it holds',
        _liftMenu(_lift(SessionLimits.setsPerMovement)),
        'Remove Dumbbell Shoulder Press',
      ),
      (
        'a set',
        (context) =>
            showSetMenu(context, lift: _lift(3), set: _lift(3).sets.first),
        'Remove set 1',
      ),
      (
        'the session',
        _sessionMenu(<SessionExercise>[_lift(3)]),
        'Discard session',
      ),
      (
        'a session with nothing in it',
        _sessionMenu(const <SessionExercise>[]),
        'Discard session',
      ),
    ]) {
      testWidgets('the menu of $name fits at ${phone.name}', (tester) async {
        final given = await open(
          tester,
          ask,
          size: phone.size,
          text: phone.text,
        );
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text(last));
        await tester.pumpAndSettle();
        await tester.tap(find.text(last));
        await tester.pumpAndSettle();
        expect(given.single, isNotNull);
      });
    }
  }
}
