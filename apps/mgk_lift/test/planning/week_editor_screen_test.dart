import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/planning/domain/week_of_workouts.dart';
import 'package:mgk_lift/src/features/planning/presentation/week_editor_screen.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';

import '../tracking/phone_sizes.dart';

SavedWorkout _workout(String id, String name, List<String> lifts) =>
    SavedWorkout(
      id: id,
      name: name,
      movements: <TemplateMovement>[for (final l in lifts) TemplateMovement(l)],
      savedAt: DateTime(2026, 12),
    );

final _push = _workout('push', 'Push', <String>['Bench Press', 'Dips']);
final _pull = _workout('pull', 'Pull', <String>['Barbell Row']);
final _long = _workout('long', 'Upper body, heavy, the long version', <String>[
  'Single-Arm Cable Lateral Raise (Behind The Back)',
  'Incline Dumbbell Press',
  'Barbell Bench Press',
]);

/// Opens the editor over a page, and keeps what it came back with.
class _Host {
  Map<int, DayChoice>? week;
  bool returned = false;

  Widget page({
    required List<SavedWorkout> saved,
    Map<int, DayChoice> initial = const <int, DayChoice>{},
  }) => Builder(
    builder: (context) => TextButton(
      onPressed: () async {
        week = await WeekEditorScreen.open(
          context,
          saved: saved,
          initial: initial,
        );
        returned = true;
      },
      child: const Text('open'),
    ),
  );
}

Finder _tag(String weekday, String choice) => find.descendant(
  of: find.byKey(ValueKey<String>('week-$weekday')),
  matching: find.widgetWithText(ChoiceTag, choice),
);

void main() {
  final pushPull = <int, DayChoice>{
    DateTime.monday: DayChoice.workout(_push),
    DateTime.wednesday: DayChoice.workout(_pull),
  };
  const tall = Size(393, 1600);

  testWidgets('with nothing saved, it says where a workout comes from', (
    tester,
  ) async {
    await pumpPhone(tester, const WeekEditorScreen(saved: <SavedWorkout>[]));
    expect(find.textContaining('no saved workouts yet'), findsOneWidget);
    final save = tester.widget<SlabButton>(find.byType(SlabButton));
    expect(save.label, 'Pick at least one day');
    expect(save.onPressed, isNull);
  });

  testWidgets('a day shows its workout and what is in it', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPhone(
      tester,
      WeekEditorScreen(saved: <SavedWorkout>[_push, _pull], initial: pushPull),
    );
    expect(find.text('Bench Press, Dips'), findsOneWidget);
    expect(find.text('2 LIFTS'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Monday, Push, 2 lifts, Bench Press, Dips'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Pull on Monday'), findsOneWidget);
    semantics.dispose();
  });

  Future<_Host> opened(WidgetTester tester, {Size size = tall}) async {
    final host = _Host();
    await pumpPhone(
      tester,
      host.page(saved: <SavedWorkout>[_push, _pull], initial: pushPull),
      size: size,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return host;
  }

  testWidgets('leaving a week nobody changed asks nothing', (tester) async {
    final host = await opened(tester);
    // Changed and put back is not changed.
    await tester.tap(_tag('Monday', 'Rest'));
    await tester.pumpAndSettle();
    await tester.tap(_tag('Monday', 'Push'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsNothing);
    expect(host.returned, isTrue);
    expect(host.week, isNull);
  });

  testWidgets('leaving a changed week asks, and Keep editing keeps it', (
    tester,
  ) async {
    final host = await opened(tester);
    await tester.tap(_tag('Monday', 'Rest'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    expect(
      find.text('What you changed here will not be saved.'),
      findsOneWidget,
    );

    await tester.tap(find.text('KEEP EDITING'));
    await tester.pumpAndSettle();
    expect(host.returned, isFalse);
    expect(find.text('SAVE 1 DAY A WEEK'), findsOneWidget);

    // The phone's own back asks the same.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('DISCARD'));
    await tester.pumpAndSettle();
    expect(host.returned, isTrue);
    expect(host.week, isNull);
  });

  testWidgets('saving a changed week asks nothing', (tester) async {
    final host = await opened(tester);
    await tester.tap(_tag('Monday', 'Rest'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SAVE 1 DAY A WEEK'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsNothing);
    expect(host.week, <int, DayChoice>{
      DateTime.wednesday: DayChoice.workout(_pull),
    });
  });

  /// Where a day stands on the screen.
  Rect day(WidgetTester tester, String weekday) =>
      tester.getRect(find.byKey(ValueKey<String>('week-$weekday')));

  /// Moves a finger that is down by [by], a little at a time.
  Future<void> carry(WidgetTester tester, TestGesture hold, double by) async {
    for (var i = 0; i < 10; i++) {
      await hold.moveBy(Offset(0, by / 10));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('two days change places, and the ones between stay', (
    tester,
  ) async {
    final host = await opened(tester);
    final tuesday = day(tester, 'Tuesday');
    final wednesday = day(tester, 'Wednesday');

    // Monday's, by its handle, down over Wednesday.
    final hold = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.drag_handle).first),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await carry(tester, hold, wednesday.top - day(tester, 'Monday').top);
    // While it is held, nothing makes room for it.
    expect(day(tester, 'Tuesday'), tuesday);
    expect(day(tester, 'Wednesday'), wednesday);
    await hold.up();
    await tester.pumpAndSettle();

    await tester.tap(find.text('SAVE 2 DAYS A WEEK'));
    await tester.pumpAndSettle();
    expect(host.week, <int, DayChoice>{
      DateTime.monday: DayChoice.workout(_pull),
      DateTime.wednesday: DayChoice.workout(_push),
    });
  });

  testWidgets('dropped where it was, or off the week, nothing changes', (
    tester,
  ) async {
    await opened(tester);
    for (final by in <double>[30, -200]) {
      final hold = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.drag_handle).first),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await carry(tester, hold, by);
      await hold.up();
      await tester.pumpAndSettle();
      expect(
        tester.widget<SlabButton>(find.byType(SlabButton)).onPressed,
        isNull,
        reason: 'moved $by',
      );
    }
  });

  testWidgets('held by its name, and carried past the foot of the screen', (
    tester,
  ) async {
    final host = await opened(tester, size: const Size(393, 600));
    final hold = await tester.startGesture(
      tester.getCenter(find.text('Push').first),
    );
    await tester.pump(const Duration(milliseconds: 600));
    // To just above the button, and kept there while the week scrolls.
    final foot = tester.getTopLeft(find.byType(SlabButton)).dy - 20;
    await carry(
      tester,
      hold,
      foot - tester.getCenter(find.text('Push').first).dy,
    );
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await hold.up();
    await tester.pumpAndSettle();
    await tester.tap(find.text('SAVE 2 DAYS A WEEK'));
    await tester.pumpAndSettle();
    expect(host.week, <int, DayChoice>{
      DateTime.wednesday: DayChoice.workout(_pull),
      DateTime.sunday: DayChoice.workout(_push),
    });
  });

  testWidgets('a screen reader can change places without a drag', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final host = await opened(tester);
    tester.semantics.customAction(
      find.semantics.byLabel(RegExp('^Monday, Push')),
      const CustomSemanticsAction(label: 'Move down'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('SAVE 2 DAYS A WEEK'));
    await tester.pumpAndSettle();
    expect(host.week, <int, DayChoice>{
      DateTime.tuesday: DayChoice.workout(_push),
      DateTime.wednesday: DayChoice.workout(_pull),
    });
    semantics.dispose();
  });

  for (final phone in kTightPhones) {
    testWidgets('fits, ${phone.name}', (tester) async {
      await pumpPhone(
        tester,
        WeekEditorScreen(
          saved: <SavedWorkout>[_push, _pull, _long],
          initial: <int, DayChoice>{
            ...pushPull,
            DateTime.sunday: DayChoice.workout(_long),
          },
        ),
        size: phone.size,
        text: phone.text,
      );
      expect(tester.takeException(), isNull);
      await scrollThrough(tester);
      expect(tester.takeException(), isNull);
      expect(_tag('Sunday', 'Rest'), findsOneWidget);
    });
  }
}
