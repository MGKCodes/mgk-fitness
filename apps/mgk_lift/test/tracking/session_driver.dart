import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/tracking/presentation/finish_sheet.dart';

/// The session's screen as a lifter works it, for every test that drives one:
/// the sheet's squares, the button under the dials, and the lift's menu.

/// The square of a set, by its lift and by what the set is called: `set 2`,
/// `warm-up`, `drop set`, `set to failure`.
Finder square(String lift, String set) => find.byWidgetPredicate(
  (w) =>
      w is Semantics &&
      w.properties.selected != null &&
      '${w.properties.label}, '.startsWith('$lift, $set,'),
  description: 'the square of $lift, $set',
);

/// A lift's name on the sheet.
Finder liftName(String lift) =>
    find.descendant(of: find.byType(SetSheet), matching: find.text(lift));

/// The sheet as it is drawn: every line, with its squares.
List<SheetLine> sheetLines(WidgetTester tester) =>
    tester.widget<SetSheet>(find.byType(SetSheet)).lines;

/// The heading over the dials or the rest, whatever case it is drawn in.
Finder heading(String text) => find.byWidgetPredicate(
  (w) => w is Text && w.data?.replaceAll('\u00A0', ' ') == text.toUpperCase(),
  description: 'the heading $text',
);

Finder slab(String label) =>
    find.widgetWithText(SlabButton, label.toUpperCase());

final Finder weightField = find.byType(TextField).first;
final Finder repsField = find.byType(TextField).at(1);

/// Presses *Log set*, and waits out the moment in which a second press would
/// be the same one.
Future<void> logSet(WidgetTester tester) async {
  await tester.tap(slab('Log set'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> take(WidgetTester tester, String lift, String set) async {
  await tester.tap(square(lift, set));
  await tester.pumpAndSettle();
}

/// Opens the menu of the lift in hand and, given [choice], presses it.
Future<void> liftMenu(WidgetTester tester, [String? choice]) async {
  await tester.tap(find.byTooltip('More for this lift'));
  await tester.pumpAndSettle();
  if (choice == null) return;
  await tester.ensureVisible(find.text(choice));
  await tester.tap(find.text(choice));
  await tester.pumpAndSettle();
}

/// Opens what the session adds up to, by pressing its name.
Future<void> sessionMenu(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.expand_more));
  await tester.pumpAndSettle();
}

/// Takes a lift out of the session, by its menu.
Future<void> removeLift(WidgetTester tester, String lift) async {
  await tester.tap(liftName(lift));
  await tester.pumpAndSettle();
  await liftMenu(tester, 'Remove $lift');
}

/// Finish, or Done when an old session is being corrected, in the header.
Finder headerButton(String label) =>
    find.widgetWithText(TextButton, label).first;

/// Finishes the session on screen: Finish in the header, then Finish on the
/// sheet that asks first.
Future<void> finishSession(WidgetTester tester) async {
  await tester.tap(headerButton('Finish'));
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(
      of: find.byType(FinishSheet),
      matching: find.widgetWithText(FilledButton, 'Finish'),
    ),
  );
  await tester.pumpAndSettle();
}

/// Leaves the focused field, which is when its value is saved.
Future<void> leaveField(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}
