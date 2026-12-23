import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/date_sheet.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../plates/plate.dart' show loadInter;

/// The one way the app asks for a day.
void main() {
  setUpAll(loadInter);

  final today = DateTime(2026, 10, 20);

  DateTime? picked;

  Future<void> open(
    WidgetTester tester, {
    DateTime? initial,
    DateTime? first,
    DateTime? last,
    Locale locale = const Locale('en', 'GB'),
    Size size = const Size(393, 852),
    double text = 1,
  }) async {
    picked = null;
    tester.platformDispatcher.localeTestValue = locale;
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await pickDate(
              context,
              title: 'Race day',
              initial: initial ?? DateTime(2026, 11, 15),
              first: first ?? DateTime(2026, 10, 21),
              last: last ?? DateTime(2028, 10, 20),
              today: today,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder day(String said) => find.bySemanticsLabel(said);

  testWidgets('picks a day, and says which before it is chosen', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Race day'), findsOneWidget);
    expect(find.text('November 2026'), findsOneWidget);
    expect(find.text('Choose Sun 15 Nov 2026'), findsOneWidget);

    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('6'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose Sun 6 Dec 2026'));
    await tester.pumpAndSettle();
    expect(picked, DateTime(2026, 12, 6));
  });

  testWidgets('closed without a day, it answers nothing', (tester) async {
    await open(tester);
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(find.byType(DateSheet), findsNothing);
    expect(picked, isNull);
  });

  testWidgets('the days either end can be picked, and none past them', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester, initial: today);
    // Opened on a day before the first, it stands on the first.
    expect(find.text('Choose Wed 21 Oct 2026'), findsOneWidget);
    expect(
      tester.getSemantics(day('Tuesday 20 October 2026, today')),
      isSemantics(isButton: true, isEnabled: false, hasEnabledState: true),
    );
    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    expect(find.text('Choose Wed 21 Oct 2026'), findsOneWidget);
    // There is no month with a day in it before this one.
    expect(
      tester
          .widget<AppIconButton>(
            find.widgetWithIcon(AppIconButton, Icons.chevron_left),
          )
          .onPressed,
      isNull,
    );

    await tester.tap(find.text('October 2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2028'));
    await tester.pumpAndSettle();
    expect(find.text('October 2028'), findsOneWidget);
    await tester.tap(find.text('21'));
    await tester.pumpAndSettle();
    expect(find.text('Choose Wed 21 Oct 2026'), findsOneWidget);
    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose Fri 20 Oct 2028'));
    await tester.pumpAndSettle();
    expect(picked, DateTime(2028, 10, 20));
    semantics.dispose();
  });

  testWidgets('every day is read as its full date', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(
      tester.getSemantics(day('Sunday 15 November 2026')),
      isSemantics(isButton: true, isSelected: true, hasTapAction: true),
    );
    expect(day('Monday 16 November 2026'), findsOneWidget);
    semantics.dispose();
  });

  for (final (String region, String first, String last)
      in const <(String, String, String)>[
        ('GB', 'Mon', 'Sun'),
        ('US', 'Sun', 'Sat'),
        ('AE', 'Sat', 'Fri'),
      ]) {
    testWidgets('a week starts on $first in $region, and the days sit under '
        'their names', (tester) async {
      await open(tester, locale: Locale('en', region));
      expect(
        tester.getCenter(find.text(first)).dx,
        lessThan(tester.getCenter(find.text('Wed')).dx),
      );
      expect(
        tester.getCenter(find.text(last)).dx,
        greaterThan(tester.getCenter(find.text('Wed')).dx),
      );
      // 15 November 2026 is a Sunday.
      expect(
        tester.getCenter(find.text('15')).dx,
        moreOrLessEquals(tester.getCenter(find.text('Sun')).dx, epsilon: 1),
      );
    });
  }

  testWidgets('the keyboard gets to a day and picks it', (tester) async {
    await open(tester);
    final Finder target = find.text('17');
    bool there() {
      final BuildContext? at = FocusManager.instance.primaryFocus?.context;
      if (at == null) return false;
      return find
          .descendant(
            of: find.byElementPredicate((e) => e == at),
            matching: target,
          )
          .evaluate()
          .isNotEmpty;
    }

    // Past the first stop, which can be the route and holds everything.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    for (int i = 0; i < 40 && !there(); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Choose Tue 17 Nov 2026'), findsOneWidget);
  });

  for (final (Size size, double text) in const <(Size, double)>[
    (Size(320, 568), 1),
    (Size(320, 568), 2),
    (Size(430, 932), 1),
    (Size(852, 393), 1),
  ]) {
    testWidgets('fits ${size.width.round()} by ${size.height.round()} at '
        '$text times the text, with a day big enough to press', (tester) async {
      await open(tester, size: size, text: text);
      expect(tester.takeException(), isNull);
      final Size cell = tester.getSize(
        find
            .ancestor(of: find.text('17'), matching: find.byType(PressScale))
            .first,
      );
      expect(cell.width, greaterThanOrEqualTo(44));
      expect(cell.height, greaterThanOrEqualTo(44));
      final Finder choose = find.byType(PillButton);
      await tester.ensureVisible(choose);
      await tester.pumpAndSettle();
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(picked, DateTime(2026, 11, 15));
    });
  }
}
