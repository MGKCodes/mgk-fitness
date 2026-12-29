import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// The narrowest phone, the largest text, and the two together: what every
/// screen behind the tabs is held to. An overflow fails the test drawing it.
const List<({String name, Size size, double text})> kTightPhones =
    <({String name, Size size, double text})>[
      (name: '320 by 568', size: Size(320, 568), text: 1),
      (name: 'text at 2x', size: Size(393, 852), text: 2),
      (name: '320 by 568, text at 2x', size: Size(320, 568), text: 2),
    ];

/// Draws [child] on a phone of [size] with its text at [text].
Future<void> pumpPhone(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(393, 852),
  double text = 1,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size
    ..padding = const FakeViewPadding(top: 20, bottom: 20)
    ..viewPadding = const FakeViewPadding(top: 20, bottom: 20);
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: child));
  await tester.pumpAndSettle();
}

/// Scrolls the first list to its end, so what is below the fold is laid out
/// too.
Future<void> scrollThrough(WidgetTester tester) async {
  final list = find
      .byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      )
      .first;
  for (var i = 0; i < 12; i++) {
    await tester.drag(list, const Offset(0, -300), warnIfMissed: false);
    await tester.pumpAndSettle();
  }
}

/// Scrolls the page until [target] is built and can be pressed: a list builds
/// only what is near the screen.
Future<void> bringIntoView(WidgetTester tester, Finder target) async {
  final list = find
      .byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      )
      .first;
  await tester.scrollUntilVisible(target, 120, scrollable: list);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}
