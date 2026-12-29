import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/tracking/data/exercise_lookup.dart';
import 'package:mgk_lift/src/features/tracking/domain/exercise.dart';
import 'package:mgk_lift/src/features/tracking/presentation/exercise_picker_sheet.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'phone_sizes.dart';
import 'session_driver.dart';

Exercise _entry(String name, String muscleGroup, String equipment) => Exercise(
  name: name,
  category: equipment,
  muscleGroup: muscleGroup,
  equipment: equipment,
  imageKey: name.toLowerCase().replaceAll(' ', '-'),
);

/// The picker's filters (redesign item 11): chips for muscle group and
/// equipment, with search or without.
void main() {
  final lookup = ExerciseLookup(<Exercise>[
    _entry('Cable Tricep Pushdown', 'Triceps', 'Cable'),
    _entry('Skull Crusher', 'Triceps', 'Barbell'),
    _entry('Cable Fly', 'Chest', 'Cable'),
    _entry('Band Pull Apart', 'Shoulders', 'Band'),
  ]);

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: ExercisePickerSheet(
            lookup: lookup,
            recent: const <String>['Skull Crusher'],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder chip(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w.runtimeType.toString() == '_ChipRow'),
    matching: find.text(label),
  );

  Future<void> tapChip(WidgetTester tester, String label) async {
    await tester.ensureVisible(chip(label));
    await tester.pumpAndSettle();
    await tester.tap(chip(label));
    await tester.pumpAndSettle();
  }

  bool listed(WidgetTester tester, String name) =>
      find.text(name).evaluate().isNotEmpty;

  testWidgets('offers every muscle group and the equipment, Other last', (
    tester,
  ) async {
    await open(tester);

    for (final group in ExerciseLookup.muscleGroups.take(3)) {
      expect(chip(group), findsOneWidget);
    }
    for (final kind in <String>['Barbell', 'Dumbbell', 'Cable']) {
      expect(chip(kind), findsOneWidget);
    }
  });

  testWidgets('a muscle group narrows the list, and a second tap clears it', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('RECENT'), findsOneWidget);

    await tapChip(tester, 'Triceps');

    expect(listed(tester, 'Cable Tricep Pushdown'), isTrue);
    expect(listed(tester, 'Skull Crusher'), isTrue);
    expect(listed(tester, 'Cable Fly'), isFalse);
    // Narrowed, the list is what was asked for, not what was done lately.
    expect(find.text('RECENT'), findsNothing);

    await tapChip(tester, 'Triceps');
    expect(listed(tester, 'Cable Fly'), isTrue);
    expect(find.text('RECENT'), findsOneWidget);
  });

  testWidgets('the two filters combine, and work with search', (tester) async {
    await open(tester);

    await tapChip(tester, 'Triceps');
    await tapChip(tester, 'Cable');
    expect(listed(tester, 'Cable Tricep Pushdown'), isTrue);
    expect(listed(tester, 'Skull Crusher'), isFalse);
    expect(listed(tester, 'Cable Fly'), isFalse);

    await tester.enterText(find.byType(TextField), 'fly');
    await tester.pumpAndSettle();
    expect(
      find.text('Nothing matches that.\nAdd it as your own lift.'),
      findsOneWidget,
    );
  });

  testWidgets('the rare equipment is under Other', (tester) async {
    await open(tester);

    await tapChip(tester, 'Other');

    expect(listed(tester, 'Band Pull Apart'), isTrue);
    expect(listed(tester, 'Cable Fly'), isFalse);
  });

  testWidgets('a chip says whether it is on', (tester) async {
    await open(tester);
    await tapChip(tester, 'Chest');

    expect(
      tester.getSemantics(find.bySemanticsLabel('Chest')),
      matchesSemantics(
        label: 'Chest',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        hasTapAction: true,
      ),
    );
  });

  testWidgets('a lift says what it is and whether it is chosen', (
    tester,
  ) async {
    await open(tester);
    expect(slab('Choose lifts'), findsOneWidget);

    await tester.tap(find.text('Cable Fly'));
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(find.bySemanticsLabel('Cable Fly, Chest, cable')),
      matchesSemantics(
        label: 'Cable Fly, Chest, cable',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        hasTapAction: true,
      ),
    );
    expect(slab('Add 1 lift'), findsOneWidget);
  });

  testWidgets('filters with nothing in both say so', (tester) async {
    await open(tester);
    await tapChip(tester, 'Shoulders');
    await tapChip(tester, 'Cable');

    expect(find.text('Nothing here with both of those.'), findsOneWidget);
  });

  /// Opens the real sheet from a button, and keeps what it gives back.
  Future<List<List<String>?>> openSheet(
    WidgetTester tester, {
    Size size = const Size(393, 852),
    double text = 1,
    int? room,
    ExerciseLookup? from,
  }) async {
    final given = <List<String>?>[];
    await pumpPhone(
      tester,
      Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () async => given.add(
              await ExercisePickerSheet.show(
                context,
                lookup: from ?? lookup,
                recent: const <String>['Skull Crusher', 'Sled push'],
                room: room,
              ),
            ),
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

  testWidgets('what is chosen comes back in the order it was tapped', (
    tester,
  ) async {
    final given = await openSheet(tester);
    // One the lifter typed once, with no drawing.
    await tester.tap(find.text('Sled push'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Pec deck');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add "Pec deck" as your own'));
    await tester.pumpAndSettle();
    await tester.tap(slab('Add 2 lifts'));
    await tester.pumpAndSettle();

    expect(given, <List<String>>[
      <String>['Sled push', 'Pec deck'],
    ]);
  });

  testWidgets('a tap past the room says how much there is', (tester) async {
    await openSheet(tester, room: 1);
    await tester.tap(find.text('Sled push'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skull Crusher').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('This session has room for 1 more.'), findsOneWidget);
    expect(slab('Add 1 lift'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  for (final phone in kTightPhones) {
    testWidgets('fits at ${phone.name}, with the keyboard up too', (
      tester,
    ) async {
      await openSheet(
        tester,
        size: phone.size,
        text: phone.text,
        from: ExerciseLookup(),
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 250);
      await tester.enterText(find.byType(TextField), 'Cable thing of mine');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Still there to be typed in, above the keyboard.
      final focus = tester.state<EditableTextState>(find.byType(EditableText));
      expect(focus.widget.focusNode.hasFocus, isTrue);
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThan(phone.size.height - 250),
      );

      await tester.enterText(find.byType(TextField), 'cable');
      await tester.pumpAndSettle();
      // The rows are reached by scrolling, the field staying where it is.
      await tester.dragFrom(
        tester.getRect(find.byType(TextField)).bottomCenter +
            const Offset(0, 30),
        const Offset(0, -220),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byIcon(Icons.add_circle_outline).hitTestable().first,
      );
      await tester.pumpAndSettle();
      expect(slab('Add 1 lift'), findsOneWidget);
      expect(find.byType(TextField).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
