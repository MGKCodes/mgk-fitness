import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// Everything that can be pressed can be reached and pressed from a keyboard.
///
/// F18 in Run's 2.0.0 plan: the pieces built on [PressScale] took no focus, so
/// Tab passed over every button on a screen.
void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(body: Center(child: child)),
    ),
  );

  Future<void> tab(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }

  /// Whether the keyboard's focus is on [target].
  bool on(Finder target) {
    final Element wanted = target.evaluate().single;
    final BuildContext? at = FocusManager.instance.primaryFocus?.context;
    if (at == null) return false;
    bool found = identical(at, wanted);
    at.visitAncestorElements((Element e) {
      found = found || identical(e, wanted);
      return !found;
    });
    return found;
  }

  /// Tab lands on each of [stops] in turn, once, and Enter and Space both
  /// press it. [presses] counts what each has been told.
  Future<void> walk(
    WidgetTester tester,
    List<Finder> stops,
    List<int> presses,
  ) async {
    for (int i = 0; i < stops.length; i++) {
      await tab(tester);
      expect(on(stops[i]), isTrue, reason: 'Tab ${i + 1} missed ${stops[i]}');
      final List<int> before = List<int>.of(presses);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(presses[i], before[i] + 1, reason: 'Enter on ${stops[i]}');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(presses[i], before[i] + 2, reason: 'Space on ${stops[i]}');
      for (int j = 0; j < presses.length; j++) {
        if (j != i) expect(presses[j], before[j], reason: 'also pressed $j');
      }
      await tester.pump();
    }
  }

  testWidgets('Tab reaches a button and a row in order, Enter and Space press '
      'them', (tester) async {
    final List<int> presses = <int>[0, 0, 0];
    await pump(
      tester,
      Column(
        children: <Widget>[
          PillButton(label: 'Start', onPressed: () => presses[0]++),
          RuledTable(
            rows: <RuledRow>[
              RuledRow(
                onTap: () => presses[1]++,
                cells: const <RuledCell>[RuledCell(Text('Easy'))],
              ),
              const RuledRow(cells: <RuledCell>[RuledCell(Text('Rest'))]),
              RuledRow(
                onTap: () => presses[2]++,
                cells: const <RuledCell>[RuledCell(Text('Long'))],
              ),
            ],
          ),
        ],
      ),
    );
    await walk(tester, <Finder>[
      find.byType(PillButton),
      find.ancestor(of: find.text('Easy'), matching: find.byType(PressScale)),
      find.ancestor(of: find.text('Long'), matching: find.byType(PressScale)),
    ], presses);
  });

  // One stop each, whichever way the piece is built: its own focus, or that of
  // the Material button inside it.
  final Map<String, Widget Function(VoidCallback press)> pieces =
      <String, Widget Function(VoidCallback)>{
        'PillButton': (p) => PillButton(label: 'a', onPressed: p),
        'ActionPill': (p) => ActionPill(label: 'a', onPressed: p),
        'SmallPill': (p) => SmallPill(label: 'a', onPressed: p),
        'CoachBar': (p) => CoachBar(line: 'a', onTap: p),
        'ChoicePills': (p) => ChoicePills(
          labels: const <String>['a'],
          selectedIndex: null,
          onSelected: (_) => p(),
        ),
        'IconTabBar': (p) => IconTabBar(
          selectedIndex: 0,
          onSelected: (_) => p(),
          destinations: const <NavPillDestination>[
            NavPillDestination(
              icon: Icons.home,
              selectedIcon: Icons.home,
              label: 'a',
            ),
          ],
        ),
        'Apple': (p) => ProviderSignInButton.apple(onPressed: p),
        'Google': (p) => ProviderSignInButton.google(onPressed: p),
        'PrimaryButton': (p) => PrimaryButton(label: 'a', onPressed: p),
        'DestructiveButton': (p) => DestructiveButton(label: 'a', onPressed: p),
        'AppTextButton': (p) => AppTextButton(label: 'a', onPressed: p),
        'AppFilledButton': (p) => AppFilledButton(label: 'a', onPressed: p),
        'AppOutlinedButton': (p) => AppOutlinedButton(label: 'a', onPressed: p),
        'AppIconButton': (p) =>
            AppIconButton(icon: Icons.close, tooltip: 'a', onPressed: p),
        'AppCard': (p) => AppCard(onTap: p, child: const Text('a')),
      };
  pieces.forEach((String name, Widget Function(VoidCallback) piece) {
    testWidgets('$name is one stop', (tester) async {
      final List<int> presses = <int>[0, 0];
      final Key first = UniqueKey();
      final Key after = UniqueKey();
      await pump(
        tester,
        Column(
          children: <Widget>[
            KeyedSubtree(key: first, child: piece(() => presses[0]++)),
            KeyedSubtree(
              key: after,
              child: PillButton(label: 'after', onPressed: () => presses[1]++),
            ),
          ],
        ),
      );
      await walk(tester, <Finder>[
        find.byKey(first),
        find.byKey(after),
      ], presses);
    });
  });

  testWidgets('the composer is two stops: the field, then Send', (
    tester,
  ) async {
    final TextEditingController text = TextEditingController();
    addTearDown(text.dispose);
    int sent = 0;
    await pump(tester, MessageComposer(controller: text, onSend: () => sent++));
    await tab(tester);
    expect(on(find.byType(TextField)), isTrue);
    await tab(tester);
    expect(on(find.byType(TextField)), isFalse);
    expect(on(find.byType(MessageComposer)), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(sent, 1);
  });

  testWidgets('the tabs are walked left to right', (tester) async {
    int chosen = -1;
    await pump(
      tester,
      IconTabBar(
        selectedIndex: 0,
        onSelected: (int i) => chosen = i,
        destinations: const <NavPillDestination>[
          NavPillDestination(
            icon: Icons.home,
            selectedIcon: Icons.home,
            label: 'Today',
          ),
          NavPillDestination(
            icon: Icons.event,
            selectedIcon: Icons.event,
            label: 'Plan',
          ),
          NavPillDestination(
            icon: Icons.forum,
            selectedIcon: Icons.forum,
            label: 'Coach',
          ),
        ],
      ),
    );
    for (int i = 0; i < 3; i++) {
      await tab(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(chosen, i);
    }
  });

  testWidgets('what is disabled or busy is passed over', (tester) async {
    int pressed = 0;
    await pump(
      tester,
      Column(
        children: <Widget>[
          const PillButton(label: 'off', onPressed: null),
          PillButton(label: 'busy', busy: true, onPressed: () => pressed += 10),
          PressScale(
            enabled: false,
            onTap: () => pressed += 100,
            child: const Text('not enabled'),
          ),
          const PressScale(child: Text('only the feel')),
          PillButton(label: 'on', onPressed: () => pressed++),
        ],
      ),
    );
    await tab(tester);
    expect(on(find.widgetWithText(PillButton, 'on')), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(pressed, 1);
  });

  testWidgets('a button that goes busy under the focus stops answering', (
    tester,
  ) async {
    int pressed = 0;
    Widget button({required bool busy}) =>
        PillButton(label: 'Save', busy: busy, onPressed: () => pressed++);
    await pump(tester, button(busy: false));
    await tab(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(pressed, 1);
    await pump(tester, button(busy: true));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(pressed, 1);
  });

  testWidgets('a dialog keeps the focus and gives it back', (tester) async {
    await pump(
      tester,
      Builder(
        builder: (BuildContext context) => Column(
          children: <Widget>[
            PillButton(label: 'behind', onPressed: () {}),
            PillButton(
              label: 'open',
              onPressed: () => showDialog<void>(
                context: context,
                builder: (BuildContext context) => Dialog(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      PillButton(label: 'yes', onPressed: () {}),
                      PillButton(
                        label: 'no',
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    await tab(tester);
    await tab(tester);
    expect(on(find.widgetWithText(PillButton, 'open')), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    for (final String stop in <String>['yes', 'no', 'yes', 'no']) {
      await tab(tester);
      expect(on(find.widgetWithText(PillButton, stop)), isTrue, reason: stop);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('no'), findsNothing);
    expect(on(find.widgetWithText(PillButton, 'open')), isTrue);
  });

  testWidgets('a tab that is not showing is not in the way', (tester) async {
    Widget at(int index) => TabStack(
      index: index,
      children: <Widget>[
        PillButton(label: 'one', onPressed: () {}),
        PillButton(label: 'two', onPressed: () {}),
      ],
    );
    bool onTab(String label) =>
        on(find.widgetWithText(PillButton, label, skipOffstage: false));
    await pump(tester, at(1));
    for (int i = 0; i < 3; i++) {
      await tab(tester);
      expect(onTab('two'), isTrue);
    }
    await pump(tester, at(0));
    await tester.pumpAndSettle();
    expect(onTab('two'), isFalse, reason: 'left with its tab');
    await tab(tester);
    expect(onTab('one'), isTrue);
  });

  testWidgets('a walkthrough keeps the keyboard on its card', (tester) async {
    int under = 0;
    int next = 0;
    final ValueNotifier<WalkthroughFrame?> frame =
        ValueNotifier<WalkthroughFrame?>(const WalkthroughFrame(line: 'Hello'));
    addTearDown(frame.dispose);
    await pump(tester, PillButton(label: 'under', onPressed: () => under++));
    await tab(tester);
    final OverlayEntry entry = OverlayEntry(
      builder: (_) => WalkthroughOverlay(
        targets: WalkthroughTargets(),
        frame: frame,
        onNext: () => next++,
        onSkip: () {},
      ),
    );
    addTearDown(entry.dispose);
    tester.state<NavigatorState>(find.byType(Navigator)).overlay!.insert(entry);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(under, 0);
    for (final String stop in <String>['Skip', 'Next', 'Skip', 'Next']) {
      await tab(tester);
      final Finder button = find.ancestor(
        of: find.text(stop),
        matching: find.byType(PressScale),
      );
      expect(on(button), isTrue, reason: stop);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(next, 1);

    entry.remove();
    await tester.pumpAndSettle();
    expect(on(find.byType(PillButton)), isTrue, reason: 'given back');
  });

  group('the ring', () {
    Finder ring() => find.byWidgetPredicate(
      (Widget w) => w is CustomPaint && w.foregroundPainter is FocusRingPainter,
    );

    testWidgets('shows for the keyboard, goes at a touch, moves nothing', (
      tester,
    ) async {
      await pump(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            PillButton(label: 'a', onPressed: () {}),
            PillButton(label: 'b', onPressed: () {}),
          ],
        ),
      );
      final Rect before = tester.getRect(find.text('b'));
      expect(ring(), findsNothing);
      await tab(tester);
      expect(ring(), findsOneWidget);
      expect(tester.getRect(find.text('b')), before);

      await tester.tap(find.text('b'));
      await tester.pumpAndSettle();
      expect(ring(), findsNothing);
      expect(
        on(find.widgetWithText(PillButton, 'b')),
        isFalse,
        reason: 'a touch does not take the focus',
      );
    });

    testWidgets('follows the shape of what it is round', (tester) async {
      Future<FocusRingPainter> of(Widget child) async {
        await pump(tester, child);
        await tab(tester);
        return tester.widget<CustomPaint>(ring()).foregroundPainter!
            as FocusRingPainter;
      }

      expect(
        (await of(PillButton(label: 'a', onPressed: () {}))).radius,
        AppRadius.pillAll,
      );
      final FocusRingPainter row = await of(
        RuledTable(
          inset: AppSpacing.screen,
          rows: <RuledRow>[
            RuledRow(
              onTap: () {},
              cells: const <RuledCell>[RuledCell(Text('a'))],
            ),
          ],
        ),
      );
      expect(row.radius, AppRadius.controlAll);
      expect(row.inset, const EdgeInsets.symmetric(horizontal: 10));
    });

    testWidgets('adds nothing a screen reader hears', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await pump(tester, PressScale(onTap: () {}, child: const Text('a')));
      final Matcher heard = matchesSemantics(label: 'a', hasTapAction: true);
      expect(tester.getSemantics(find.text('a')), heard);
      await tab(tester);
      expect(ring(), findsOneWidget);
      expect(tester.getSemantics(find.text('a')), heard);
      handle.dispose();
    });

    test('stands out by 3 to 1 or better wherever it is drawn', () {
      double contrast(Color a, Color b) {
        final double x = a.computeLuminance();
        final double y = b.computeLuminance();
        return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
      }

      for (final Color ground in <Color>[
        AppColors.bg,
        AppColors.ground,
        AppColors.groundPhoto,
        AppColors.groundLive,
        AppColors.surface,
        AppColors.elevated,
      ]) {
        expect(
          contrast(FocusRingPainter.color, ground),
          greaterThanOrEqualTo(3),
        );
      }
      // On a filled button the dark line is what shows.
      for (final Color fill in <Color>[
        AppColors.textPrimary,
        AppColors.primary,
      ]) {
        expect(contrast(FocusRingPainter.inner, fill), greaterThanOrEqualTo(3));
      }
    });
  });
}
