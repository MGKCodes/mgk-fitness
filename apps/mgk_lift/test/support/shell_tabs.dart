import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_door.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// The shell's tabs, by the name on the bar. A surface can hold the same word.
Finder shellTab(String name) =>
    find.descendant(of: find.byType(IconTabBar), matching: find.text(name));

Future<void> openTab(WidgetTester tester, String name) async {
  await tester.tap(shellTab(name));
  await tester.pumpAndSettle();
}

/// The one button on the Coach tab's door.
Finder coachDoorButton() => find.descendant(
  of: find.byType(CoachDoor),
  matching: find.byType(SlabButton),
);

/// The Coach tab, and its door's button when it is still a door: what asking
/// for the coach takes, whichever face the tab is showing.
Future<void> askForTheCoach(WidgetTester tester) async {
  await openTab(tester, 'Coach');
  if (coachDoorButton().evaluate().isEmpty) return;
  await tester.tap(coachDoorButton());
  await tester.pumpAndSettle();
}
