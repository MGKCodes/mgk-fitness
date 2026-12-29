import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/template_movement.dart';
import 'package:mgk_lift/src/features/tracking/presentation/finish_sheet.dart';
import 'package:mgk_lift/src/features/tracking/presentation/resume_or_discard.dart';
import 'package:mgk_units/mgk_units.dart';

import 'phone_sizes.dart';
import 'session_driver.dart';

SessionExercise _lift(String name, List<(double, int, bool)> sets) =>
    SessionExercise(
      id: name,
      name: name,
      orderIndex: 0,
      sets: <SessionSet>[
        for (final (n, (kg, reps, done)) in sets.indexed)
          SessionSet(
            id: '$name-$n',
            setNumber: n + 1,
            reps: reps,
            weightKg: kg,
            isCompleted: done,
          ),
      ],
    );

Session _session(List<SessionExercise> lifts) => Session(
  id: 's',
  name: 'Push',
  startedAt: DateTime(2027, 1, 14, 18),
  exercises: lifts,
);

/// A bench done, dips done in the flyes' place, and one lift never touched.
final Session _push = _session(<SessionExercise>[
  _lift('Bench', <(double, int, bool)>[(100, 5, true), (100, 5, false)]),
  _lift('Dips', <(double, int, bool)>[(0, 10, true)]),
  _lift('Curl', <(double, int, bool)>[(20, 10, false)]),
]);

final MovementChange _change = MovementChange.between(const <TemplateMovement>[
  TemplateMovement('Bench', sets: 2),
  TemplateMovement('Fly', sets: 3),
  TemplateMovement('Curl', sets: 3),
], _push);

void main() {
  /// Opens [ask] from a button and keeps what each opening gives back.
  Future<List<Object?>> open(
    WidgetTester tester,
    Future<Object?> Function(BuildContext) ask, {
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

  Future<Object?> Function(BuildContext) finish(
    Session session, {
    SaveOffer? offer,
    MassUnit unit = MassUnit.kilograms,
  }) =>
      (context) => FinishSheet.show(
        context,
        session: session,
        massUnit: unit,
        offer: offer,
      );

  group('finishing', () {
    testWidgets('says what is kept, and what is not', (tester) async {
      await open(tester, finish(_push));

      expect(find.text('Finish Push?'), findsOneWidget);
      expect(find.text('2 sets, 500 kg, 2 lifts'), findsOneWidget);
      expect(
        find.text("2 sets aren't logged, so they won't be saved."),
        findsOneWidget,
      );
      expect(
        find.text("1 lift has nothing logged, so it won't be kept."),
        findsOneWidget,
      );
      expect(find.byType(Switch), findsNothing);
    });

    testWidgets('in pounds', (tester) async {
      await open(tester, finish(_push, unit: MassUnit.pounds));
      expect(find.textContaining(' lb, 2 lifts'), findsOneWidget);
    });

    testWidgets('with nothing logged, no weight is claimed', (tester) async {
      await open(tester, finish(_session(const <SessionExercise>[])));
      expect(find.text('0 sets, 0 lifts'), findsOneWidget);
    });

    testWidgets('the change is spoken in words, not signs', (tester) async {
      await open(
        tester,
        finish(
          _push,
          offer: UpdateWorkout(workoutName: 'Push', change: _change),
        ),
      );
      expect(find.text('+ Dips, − Fly'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Adds Dips. Takes out Fly')),
        findsOneWidget,
      );
    });

    testWidgets('Keep going gives nothing back, Finish the decision', (
      tester,
    ) async {
      final given = await open(
        tester,
        finish(_push, offer: const SaveAsWorkout(suggestedName: 'Push')),
      );
      await tester.tap(slab('Keep going'));
      await tester.pumpAndSettle();
      expect(given.single, isNull);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Chest day');
      await tester.tap(slab('Finish'));
      await tester.pumpAndSettle();
      final decision = given.last! as FinishDecision;
      expect(decision.save, isTrue);
      expect(decision.name, 'Chest day');
    });

    for (final phone in kTightPhones) {
      testWidgets('fits at ${phone.name}, naming a workout too', (
        tester,
      ) async {
        final given = await open(
          tester,
          finish(
            _push,
            offer: SaveAsNewWorkout(workoutName: 'Push', change: _change),
          ),
          size: phone.size,
          text: phone.text,
        );
        await tester.ensureVisible(find.byType(Switch));
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 250);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byType(TextField));
        await tester.enterText(find.byType(TextField), 'Monday');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(slab('Finish'));
        await tester.pumpAndSettle();
        await tester.tap(slab('Finish'));
        await tester.pumpAndSettle();
        expect((given.single! as FinishDecision).name, 'Monday');
      });
    }
  });

  group('another session already open', () {
    Future<Object?> Function(BuildContext) ask(String openName) =>
        (context) =>
            askResumeOrDiscard(context, openName: openName, wantedName: 'Push');

    testWidgets('a long name is left to the title', (tester) async {
      final given = await open(tester, ask('Wednesday upper body'));
      expect(find.text('Wednesday upper body is still open'), findsOneWidget);
      await tester.tap(slab('Resume it'));
      await tester.pumpAndSettle();
      expect(given.single, OpenSessionChoice.resume);
    });

    for (final phone in kTightPhones) {
      testWidgets('fits at ${phone.name}, every answer in reach', (
        tester,
      ) async {
        final given = await open(
          tester,
          ask('Legs'),
          size: phone.size,
          text: phone.text,
        );
        expect(tester.takeException(), isNull);
        // Pinned: no scrolling to reach any of them.
        for (final answer in <String>['Resume Legs', 'Discard it', 'Cancel']) {
          expect(slab(answer).hitTestable(), findsOneWidget);
        }
        await tester.tap(slab('Cancel'));
        await tester.pumpAndSettle();
        expect(given.single, isNull);
      });
    }
  });
}
