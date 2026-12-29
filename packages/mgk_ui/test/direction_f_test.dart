import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// The pieces of design direction F: what each one says, does and measures.
///
/// How they look together is `apps/mgk_run/test/plates/direction_f_pieces.dart`.

/// Real Inter, so a fit at 320 wide is a fit in the letters that ship. The
/// test font is a square to a character and overflows where Inter does not.
Future<void> _loadInter() async {
  final FontLoader loader = FontLoader(AppTheme.fontFamily);
  for (final String cut in <String>[
    'Thin',
    'Light',
    'Regular',
    'Medium',
    'SemiBold',
    'Bold',
    'ExtraBold',
  ]) {
    final ByteData data = ByteData.view(
      File('assets/fonts/Inter-$cut.ttf').readAsBytesSync().buffer,
    );
    loader.addFont(Future<ByteData>.value(data));
  }
  await loader.load();
}

Widget _host(
  Widget child, {
  double width = 345,
  double textScale = 1,
  EdgeInsets padding = EdgeInsets.zero,
}) => MaterialApp(
  theme: AppTheme.dark,
  home: MediaQuery(
    data: MediaQueryData(
      size: Size(width, 700),
      textScaler: TextScaler.linear(textScale),
      padding: padding,
    ),
    child: Scaffold(
      body: Center(
        child: SizedBox(width: width, child: child),
      ),
    ),
  ),
);

void _nothing() {}

const List<NavPillDestination> _tabs = <NavPillDestination>[
  NavPillDestination(
    icon: Icons.home_outlined,
    selectedIcon: Icons.home,
    label: 'Today',
  ),
  NavPillDestination(
    icon: Icons.calendar_month_outlined,
    selectedIcon: Icons.calendar_month,
    label: 'Plan',
  ),
  NavPillDestination(
    icon: Icons.forum_outlined,
    selectedIcon: Icons.forum,
    label: 'Coach',
  ),
  NavPillDestination(
    icon: Icons.person_outline,
    selectedIcon: Icons.person,
    label: 'You',
  ),
];

RuledTable _week({VoidCallback? onTap, double inset = 24}) => RuledTable(
  inset: inset,
  header: RuledHeader(
    cells: <RuledCell>[
      RuledCell(Text('11 to 17 January', style: AppType.text(13))),
      RuledCell.end(44, Text('Plan', style: AppType.text(13))),
      RuledCell.end(52, Text('Ran', style: AppType.text(13))),
    ],
  ),
  rows: <RuledRow>[
    for (final (String, String, String, String, bool) day
        in const <(String, String, String, String, bool)>[
          ('Tue 12', 'Easy', '6', '6.1', false),
          ('Wed 13', 'Threshold', '8', '', true),
          ('Thu 14', 'Rest', '', '', false),
        ])
      RuledRow(
        height: 40,
        highlighted: day.$5,
        onTap: onTap,
        cells: <RuledCell>[
          RuledCell.label(66, Text(day.$1, style: AppType.text(15))),
          RuledCell(Text(day.$2, style: AppType.text(17))),
          RuledCell.end(44, Text(day.$3, style: AppType.text(16))),
          RuledCell.end(52, Text(day.$4, style: AppType.text(16))),
        ],
      ),
  ],
);

/// The box a row draws its rules or its fill on.
Container _rowBox(WidgetTester tester, String text) => tester.widget<Container>(
  find.ancestor(of: find.text(text), matching: find.byType(Container)).first,
);

/// How large [text] is drawn, against the size it was laid out at. Under 1
/// when its cell or its pill had to shrink it.
double _drawnScale(WidgetTester tester, String text) {
  final RenderBox box = tester.renderObject<RenderBox>(find.text(text));
  return box.getTransformTo(null).entry(0, 0);
}

/// Whether every word of [text] had the room it needs. A paragraph narrower
/// than its widest word has broken that word over two lines.
bool _wordsWhole(WidgetTester tester, String text) {
  final RenderBox box = tester.renderObject<RenderBox>(find.text(text));
  return box.getMinIntrinsicWidth(double.infinity) <= box.size.width + 0.01;
}

/// Where the first line of [text] sits, on the screen.
double _baseline(WidgetTester tester, String text) {
  final RenderBox box = tester.renderObject<RenderBox>(find.text(text));
  final double own = box.getDryBaseline(
    box.constraints,
    TextBaseline.alphabetic,
  )!;
  return box.localToGlobal(Offset(0, own)).dy;
}

double _contrast(Color ink, Color ground) {
  final double a = ink.computeLuminance();
  final double b = ground.computeLuminance();
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

void main() {
  setUpAll(_loadInter);

  group('AppType', () {
    test('refuses text under 13 points', () {
      expect(() => AppType.text(12), throwsAssertionError);
    });

    test('names the family and inherits nothing', () {
      final TextStyle style = AppType.text(15, line: 22);
      expect(style.fontFamily, AppTheme.fontFamily);
      expect(style.inherit, isFalse);
      expect(style.height, closeTo(22 / 15, 0.0001));
    });

    test('every numeral is the Thin cut, and the live one is 120 or more', () {
      for (final NumeralScale scale in NumeralScale.values) {
        expect(scale.style.fontWeight, FontWeight.w100);
      }
      expect(NumeralScale.live.size, greaterThanOrEqualTo(120));
    });
  });

  group('contrast', () {
    const Map<String, Color> grounds = <String, Color>{
      'groundPhoto': AppColors.groundPhoto,
      'ground': AppColors.ground,
      'groundLive': AppColors.groundLive,
    };
    const Map<String, Color> inks = <String, Color>{
      'textPrimary': AppColors.textPrimary,
      'textSoft': AppColors.textSoft,
      'textBody': AppColors.textBody,
      'textQuiet': AppColors.textQuiet,
      'textLabel': AppColors.textLabel,
    };
    for (final MapEntry<String, Color> ground in grounds.entries) {
      for (final MapEntry<String, Color> ink in inks.entries) {
        test('${ink.key} on ${ground.key}', () {
          expect(_contrast(ink.value, ground.value), greaterThan(4.5));
        });
      }
      test('the highlighted row and the veils on ${ground.key}', () {
        final Color row = Color.alphaBlend(
          AppColors.rowHighlight,
          ground.value,
        );
        final Color field = Color.alphaBlend(AppColors.fieldVeil, ground.value);
        final Color bar = Color.alphaBlend(AppColors.veil, ground.value);
        expect(_contrast(AppColors.textLabel, row), greaterThan(4.5));
        expect(_contrast(AppColors.textLabel, field), greaterThan(4.5));
        expect(_contrast(AppColors.textPrimary, bar), greaterThan(4.5));
      });
    }
    test('every button kind', () {
      for (final PillButtonKind kind in PillButtonKind.values) {
        expect(_contrast(kind.ink, kind.fill), greaterThan(4.5));
      }
    });
  });

  group('ThinNumeral', () {
    testWidgets('draws the figure and its unit', (tester) async {
      await tester.pumpWidget(
        _host(
          const ThinNumeral('8.02', scale: NumeralScale.result, unit: 'km'),
        ),
      );
      expect(find.text('8.02'), findsOneWidget);
      expect(find.text('km'), findsOneWidget);
    });

    testWidgets('says its label in place of the figure', (tester) async {
      await tester.pumpWidget(
        _host(const ThinNumeral('4:52', semanticsLabel: 'Pace, 4 minutes 52')),
      );
      expect(find.bySemanticsLabel('Pace, 4 minutes 52'), findsOneWidget);
      expect(find.bySemanticsLabel('4:52'), findsNothing);
    });

    testWidgets('a pace is drawn at full size on the narrowest phone', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const ThinNumeral('4:52', scale: NumeralScale.live),
          width: 272,
          textScale: 1.3,
        ),
      );
      expect(_drawnScale(tester, '4:52'), 1);
      expect(tester.getSize(find.text('4:52')).height, 136);
    });

    testWidgets('a value too long for the room shrinks into it', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const ThinNumeral('1:14:52', scale: NumeralScale.live, unit: '/km'),
          width: 272,
          textScale: 1.3,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(_drawnScale(tester, '1:14:52'), inExclusiveRange(0.3, 1));
      expect(
        tester.getRect(find.text('/km')).right,
        lessThanOrEqualTo(tester.getRect(find.byType(ThinNumeral)).right),
      );
    });

    testWidgets('the unit keeps its place by the baseline at every scale', (
      tester,
    ) async {
      for (final NumeralScale scale in NumeralScale.values) {
        // The second value is long enough to shrink.
        for (final String value in <String>['8.02', '1234567.89']) {
          await tester.pumpWidget(
            _host(ThinNumeral(value, scale: scale, unit: 'km')),
          );
          expect(
            _baseline(tester, value) - _baseline(tester, 'km'),
            moreOrLessEquals(scale.unitRise, epsilon: 0.5),
            reason: '$value at ${scale.name}',
          );
        }
      }
    });

    testWidgets('its label stands for the unit too', (tester) async {
      await tester.pumpWidget(
        _host(
          const ThinNumeral(
            '8.02',
            unit: 'km',
            semanticsLabel: '8.02 kilometres',
          ),
        ),
      );
      expect(find.bySemanticsLabel('8.02 kilometres'), findsOneWidget);
      expect(find.bySemanticsLabel('km'), findsNothing);
    });
  });

  group('RuledTable', () {
    testWidgets('rules every row above, and only the last below', (
      tester,
    ) async {
      await tester.pumpWidget(_host(_week()));
      final Border first =
          (_rowBox(tester, 'Easy').decoration! as BoxDecoration).border!
              as Border;
      final Border last =
          (_rowBox(tester, 'Rest').decoration! as BoxDecoration).border!
              as Border;
      expect(first.top.color, AppColors.hairline);
      expect(first.bottom, BorderSide.none);
      // Its top is the highlighted row's foot here, which has a test of its
      // own below.
      expect(last.bottom.color, AppColors.hairline);
    });

    testWidgets(
      'the highlighted row is wider, unruled, and keeps its columns',
      (tester) async {
        await tester.pumpWidget(_host(_week()));
        final BoxDecoration box =
            _rowBox(tester, 'Threshold').decoration! as BoxDecoration;
        expect(box.color, AppColors.rowHighlight);
        expect(box.border, isNull);
        expect(
          tester.getTopLeft(find.text('Threshold')).dx,
          tester.getTopLeft(find.text('Easy')).dx,
        );
        expect(
          tester.getTopRight(find.text('8')).dx,
          moreOrLessEquals(tester.getTopRight(find.text('6')).dx),
        );
      },
    );

    // Its rule stood against the foot of the fill and showed past the rounded
    // corners. Seen on the Plan tab's board, 29 December.
    testWidgets('the row under the highlighted one draws no rule over it', (
      tester,
    ) async {
      await tester.pumpWidget(_host(_week()));
      final Border under =
          (_rowBox(tester, 'Thu 14').decoration! as BoxDecoration).border!
              as Border;
      expect(under.top.color, Colors.transparent);
      // And keeps the room, so the rows under it do not move up.
      expect(under.top.width, 1);
      expect(under.bottom.color, AppColors.hairline);
    });

    testWidgets('a highlighted row with no margin to bleed into stays inside', (
      tester,
    ) async {
      await tester.pumpWidget(_host(_week(inset: 0)));
      expect(tester.takeException(), isNull);
      expect(
        tester.getTopLeft(find.text('Wed 13')).dx,
        tester.getTopLeft(find.text('Tue 12')).dx,
      );
    });

    testWidgets('reads a row as one line', (tester) async {
      await tester.pumpWidget(_host(_week()));
      expect(find.bySemanticsLabel('Tue 12\nEasy\n6\n6.1'), findsOneWidget);
    });

    testWidgets(
      'a row that opens something is a button 44 tall, gaps and all',
      (tester) async {
        int taps = 0;
        await tester.pumpWidget(_host(_week(onTap: () => taps++)));
        final SemanticsNode row = tester.getSemantics(find.text('Easy'));
        expect(row.flagsCollection.isButton, isTrue);
        expect(row.rect.height, greaterThanOrEqualTo(44));
        // Between the session's name and its distance there is nothing drawn.
        await tester.tapAt(
          tester.getTopRight(find.text('Easy')) + const Offset(40, 8),
        );
        await tester.pumpAndSettle();
        expect(taps, 1);
      },
    );

    testWidgets('the header is one heading with its text in it', (
      tester,
    ) async {
      await tester.pumpWidget(_host(_week()));
      final SemanticsNode header = tester.getSemantics(
        find.text('11 to 17 January'),
      );
      expect(header.label, '11 to 17 January\nPlan\nRan');
      expect(header.flagsCollection.isHeader, isTrue);
      expect(header.childrenCount, 0);
    });

    testWidgets('the highlighted row is announced as selected, no other is', (
      tester,
    ) async {
      await tester.pumpWidget(_host(_week()));
      expect(
        tester.getSemantics(find.text('Threshold')).flagsCollection.isSelected,
        ui.Tristate.isTrue,
      );
      expect(
        tester.getSemantics(find.text('Easy')).flagsCollection.isSelected,
        ui.Tristate.none,
      );
    });

    testWidgets('a row says its sentence in place of its cells', (
      tester,
    ) async {
      int taps = 0;
      const String sentence = 'Tuesday 12, easy, planned 6 kilometres, ran 6.1';
      await tester.pumpWidget(
        _host(
          RuledTable(
            rows: <RuledRow>[
              RuledRow(
                semanticsLabel: sentence,
                highlighted: true,
                onTap: () => taps++,
                cells: <RuledCell>[
                  RuledCell(Text('Easy', style: AppType.text(17))),
                  RuledCell.end(44, Text('6', style: AppType.text(16))),
                ],
              ),
            ],
          ),
        ),
      );
      expect(
        tester.getSemantics(find.byType(PressScale)),
        matchesSemantics(
          label: sentence,
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasSelectedState: true,
          isSelected: true,
          hasTapAction: true,
        ),
      );
      await tester.tap(find.text('Easy'));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('breaks no word at 320 wide, up to twice the text size', (
      tester,
    ) async {
      for (final double textScale in <double>[1, 1.3, 2]) {
        await tester.pumpWidget(
          _host(_week(), width: 320, textScale: textScale),
        );
        expect(tester.takeException(), isNull);
        for (final (String, double) word in const <(String, double)>[
          ('Threshold', 17),
          ('Easy', 17),
          ('Wed 13', 15),
          ('6.1', 16),
          ('Plan', 13),
          ('Ran', 13),
        ]) {
          final String at = '${word.$1} at $textScale';
          expect(_wordsWhole(tester, word.$1), isTrue, reason: at);
          // Whole, and never drawn smaller than it is at a text size of 1.
          expect(
            _drawnScale(tester, word.$1) * textScale,
            greaterThanOrEqualTo(1),
            reason: at,
          );
        }
      }
    });

    testWidgets('at 1.3 on 320 wide the day stays on one line', (tester) async {
      await tester.pumpWidget(_host(_week(), width: 320));
      final double line = tester.getSize(find.text('Wed 13')).height;
      await tester.pumpWidget(_host(_week(), width: 320, textScale: 1.3));
      expect(tester.getSize(find.text('Wed 13')).height, lessThan(line * 1.5));
    });

    testWidgets('text that fits is not scaled, and still wraps', (
      tester,
    ) async {
      const String long = 'Easy running with eight short strides at the end';
      await tester.pumpWidget(
        _host(
          RuledTable(
            rows: <RuledRow>[
              RuledRow(
                cells: <RuledCell>[
                  RuledCell(Text(long, style: AppType.text(17))),
                  RuledCell.end(44, Text('6', style: AppType.text(16))),
                ],
              ),
            ],
          ),
          width: 272,
        ),
      );
      expect(_drawnScale(tester, long), 1);
      expect(tester.getSize(find.text(long)).height, greaterThan(40));
    });

    testWidgets('a drawing can measure the room it is given', (tester) async {
      double? room;
      await tester.pumpWidget(
        _host(
          RuledTable(
            rows: <RuledRow>[
              RuledRow(
                cells: <RuledCell>[
                  RuledCell.drawing(
                    LayoutBuilder(
                      builder: (_, BoxConstraints box) {
                        room = box.maxWidth;
                        return const SizedBox(height: 14);
                      },
                    ),
                  ),
                  RuledCell.end(45, Text('4:51', style: AppType.text(16))),
                ],
              ),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(room, 300);
    });
  });

  group('PillButton', () {
    testWidgets('presses once per tap and is announced as a button', (
      tester,
    ) async {
      int taps = 0;
      await tester.pumpWidget(
        _host(PillButton(label: 'Start', onPressed: () => taps++)),
      );
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(
        tester.getSemantics(find.byType(PillButton)),
        matchesSemantics(
          label: 'Start',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
    });

    testWidgets('is announced as disabled without an action', (tester) async {
      await tester.pumpWidget(
        _host(const PillButton(label: 'Start', onPressed: null)),
      );
      expect(
        tester.getSemantics(find.byType(PillButton)),
        matchesSemantics(label: 'Start', isButton: true, hasEnabledState: true),
      );
    });

    testWidgets('busy shows a spinner and ignores presses', (tester) async {
      int taps = 0;
      await tester.pumpWidget(
        _host(PillButton(label: 'Start', busy: true, onPressed: () => taps++)),
      );
      expect(find.text('Start'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(PillButton));
      await tester.pump(const Duration(milliseconds: 300));
      expect(taps, 0);
      expect(tester.getSize(find.byType(PillButton)).height, 56);
      expect(
        tester.getSemantics(find.byType(PillButton)),
        matchesSemantics(
          label: 'Start',
          value: 'Working',
          isButton: true,
          hasEnabledState: true,
          isLiveRegion: true,
        ),
      );
    });

    testWidgets('each size is its height, and the running one is 64', (
      tester,
    ) async {
      for (final (PillButtonSize, double) size
          in const <(PillButtonSize, double)>[
            (PillButtonSize.compact, 52),
            (PillButtonSize.standard, 56),
            (PillButtonSize.live, 64),
          ]) {
        await tester.pumpWidget(
          _host(PillButton(label: 'Pause', size: size.$1, onPressed: _nothing)),
        );
        expect(tester.getSize(find.byType(PillButton)).height, size.$2);
      }
    });

    testWidgets('a pair fits 320 wide at a text size of 1.3', (tester) async {
      await tester.pumpWidget(
        _host(
          const Row(
            children: <Widget>[
              Expanded(
                child: PillButton(
                  label: 'Pause',
                  size: PillButtonSize.live,
                  onPressed: _nothing,
                ),
              ),
              SizedBox(width: 12),
              Expanded(
                child: PillButton(
                  label: 'Skip rep',
                  size: PillButtonSize.live,
                  kind: PillButtonKind.quiet,
                  onPressed: _nothing,
                ),
              ),
            ],
          ),
          width: 272,
          textScale: 1.3,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(PillButton).last).height, 64);
    });

    /// How many lines [label] is drawn on, and how large its letters are.
    (int, double) drawn(WidgetTester tester, String label) {
      final RenderParagraph text = tester.renderObject(
        find.descendant(of: find.text(label), matching: find.byType(RichText)),
      );
      final int lines = text
          .getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: label.length),
          )
          .map((box) => box.top)
          .toSet()
          .length;
      final double scale = text.getTransformTo(null).storage[0];
      return (lines, text.textScaler.scale(text.text.style!.fontSize!) * scale);
    }

    testWidgets('never breaks a word: it draws the label smaller', (
      tester,
    ) async {
      for (final IconData? icon in <IconData?>[null, Icons.play_arrow]) {
        for (final double textScale in <double>[1, 1.5, 2, 3]) {
          // Half of a 320 point phone, less the margins and the gap.
          await tester.pumpWidget(
            _host(
              PillButton(
                label: 'Resume',
                icon: icon,
                size: PillButtonSize.live,
                onPressed: _nothing,
              ),
              width: 130,
              textScale: textScale,
            ),
          );
          expect(tester.takeException(), isNull);
          expect(drawn(tester, 'Resume').$1, 1, reason: '$icon at $textScale');
        }
      }
    });

    testWidgets('a long label takes one line down to 13 points, then two', (
      tester,
    ) async {
      Future<(int, double)> at(double width) async {
        await tester.pumpWidget(
          _host(
            const PillButton(label: 'Change the race', onPressed: _nothing),
            width: width,
          ),
        );
        return drawn(tester, 'Change the race');
      }

      expect(await at(400), (1, 17.0));
      final double whole = tester.getSize(find.text('Change the race')).width;
      final (int lines, double size) = await at(32 + whole * 0.9);
      expect(lines, 1);
      expect(size, inExclusiveRange(13, 17));
      final (int wrapped, double least) = await at(32 + whole * 0.7);
      expect(wrapped, 2);
      expect(least, moreOrLessEquals(13, epsilon: 0.01));
    });

    testWidgets('an icon stands before the word and is not read out', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const PillButton(
            label: 'Pause',
            icon: Icons.pause,
            size: PillButtonSize.live,
            onPressed: _nothing,
          ),
        ),
      );
      expect(
        tester.getRect(find.byIcon(Icons.pause)).right,
        lessThan(tester.getRect(find.text('Pause')).left),
      );
      expect(tester.getSize(find.byType(PillButton)).height, 64);
      expect(
        tester.getSemantics(find.byType(PillButton)),
        matchesSemantics(
          label: 'Pause',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
    });
  });

  group('CoachBar', () {
    const String line = 'You kept Tuesday easy, so this is on.';

    testWidgets('says who is speaking and opens on a tap', (tester) async {
      int taps = 0;
      await tester.pumpWidget(_host(CoachBar(line: line, onTap: () => taps++)));
      expect(
        tester.getSemantics(find.byType(CoachBar)),
        matchesSemantics(
          label: 'Coach: $line',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      expect(tester.getSize(find.byType(CoachBar)).height, 52);
      await tester.tap(find.text(line));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('is announced as disabled without an action', (tester) async {
      await tester.pumpWidget(_host(const CoachBar(line: line, onTap: null)));
      expect(
        tester.getSemantics(find.byType(CoachBar)),
        matchesSemantics(
          label: 'Coach: $line',
          isButton: true,
          hasEnabledState: true,
        ),
      );
    });

    testWidgets('grows for a line that wraps', (tester) async {
      await tester.pumpWidget(
        _host(
          const CoachBar(line: '$line $line', onTap: _nothing),
          width: 272,
          textScale: 1.3,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(CoachBar)).height, greaterThan(52));
    });

    testWidgets('the badge is not read out and does not grow', (tester) async {
      await tester.pumpWidget(
        _host(const Center(child: CoachBadge(size: 30)), textScale: 2),
      );
      expect(find.bySemanticsLabel('C'), findsNothing);
      expect(tester.getSize(find.byType(CoachBadge)), const Size(30, 30));
      expect(tester.getSize(find.text('C')).height, lessThan(30));
    });
  });

  group('IconTabBar', () {
    Widget bar(ValueChanged<int> onSelected) => IconTabBar(
      selectedIndex: 1,
      onSelected: onSelected,
      destinations: _tabs,
    );

    testWidgets('names each tab and marks the chosen one', (tester) async {
      await tester.pumpWidget(_host(bar((_) {})));
      expect(
        tester.getSemantics(find.text('Plan')),
        matchesSemantics(
          label: 'Plan',
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.text('Today')),
        matchesSemantics(
          label: 'Today',
          isButton: true,
          hasSelectedState: true,
          hasTapAction: true,
        ),
      );
      expect(find.byIcon(Icons.calendar_month), findsOneWidget);
      expect(find.byIcon(Icons.home_outlined), findsOneWidget);
    });

    testWidgets('a tap anywhere in a tab picks it', (tester) async {
      final List<int> picked = <int>[];
      await tester.pumpWidget(_host(bar(picked.add)));
      await tester.tap(find.text('Coach'));
      // The corner of the last tab, away from its icon and its name.
      await tester.tapAt(
        tester.getTopRight(find.byType(IconTabBar)) + const Offset(-16, 10),
      );
      await tester.pumpAndSettle();
      expect(picked, <int>[2, 3]);
    });

    testWidgets('clears the home indicator, or 20 without one', (tester) async {
      await tester.pumpWidget(_host(bar((_) {})));
      expect(tester.getSize(find.byType(IconTabBar)).height, 6 + 52 + 20);
      await tester.pumpWidget(
        _host(bar((_) {}), padding: const EdgeInsets.only(bottom: 34)),
      );
      final Element element = tester.element(find.byType(IconTabBar));
      expect(tester.getSize(find.byType(IconTabBar)).height, 6 + 52 + 34);
      expect(IconTabBar.heightOf(element), 6 + 52 + 34);
      expect(screenFoot(element, least: 40), 40);
    });

    testWidgets('every name is whole at 320 wide and any text size', (
      tester,
    ) async {
      for (final double scale in <double>[1, 1.3, 2.5]) {
        await tester.pumpWidget(
          _host(bar((_) {}), width: 320, textScale: scale),
        );
        expect(tester.takeException(), isNull);
        for (final NavPillDestination tab in _tabs) {
          final RenderBox name = tester.renderObject(find.text(tab.label));
          expect(
            name.getMaxIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(name.size.width),
            reason: '${tab.label} at $scale is cut off',
          );
          final Rect drawn = tester.getRect(find.text(tab.label));
          final Rect room = tester.getRect(
            find.ancestor(
              of: find.text(tab.label),
              matching: find.byType(PressScale),
            ),
          );
          expect(drawn.bottom, lessThanOrEqualTo(room.bottom));
        }
      }
    });

    testWidgets('a tab with something new is marked and said so', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          IconTabBar(
            selectedIndex: 1,
            onSelected: (_) {},
            destinations: _tabs,
            unread: const <int>{0},
          ),
        ),
      );
      expect(
        tester.getSemantics(find.text('Today')),
        matchesSemantics(
          label: 'Today',
          value: 'New',
          isButton: true,
          hasSelectedState: true,
          hasTapAction: true,
        ),
      );
      // The chosen tab has nothing new behind it, so it says nothing more.
      expect(
        tester.getSemantics(find.text('Plan')),
        matchesSemantics(
          label: 'Plan',
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          hasTapAction: true,
        ),
      );
      final Finder dots = find.descendant(
        of: find.byType(IconTabBar),
        matching: find.byWidgetPredicate(
          (Widget w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).shape == BoxShape.circle,
        ),
      );
      expect(dots, findsOneWidget);
      // The dot does not move the icon or make the bar taller.
      expect(tester.getSize(find.byType(IconTabBar)).height, 6 + 52 + 20);
    });

    testWidgets('no tab is marked unless asked', (tester) async {
      await tester.pumpWidget(_host(bar((_) {})));
      expect(
        find.descendant(
          of: find.byType(IconTabBar),
          matching: find.byType(DecoratedBox),
        ),
        findsNothing,
      );
    });

    testWidgets('a walkthrough finds each tab by its id', (tester) async {
      final WalkthroughTargets targets = WalkthroughTargets();
      await tester.pumpWidget(
        _host(
          WalkthroughScope(
            targets: targets,
            child: IconTabBar(
              selectedIndex: 0,
              onSelected: (_) {},
              destinations: <NavPillDestination>[
                for (final NavPillDestination tab in _tabs)
                  NavPillDestination(
                    icon: tab.icon,
                    selectedIcon: tab.selectedIcon,
                    label: tab.label,
                    walkthroughId: 'tab-${tab.label}',
                  ),
              ],
            ),
          ),
        ),
      );
      for (final NavPillDestination tab in _tabs) {
        final Rect lit = targets.rectOf('tab-${tab.label}')!;
        expect(lit.size, const Size((345 - 24) / 4, 52));
        expect(lit.contains(tester.getCenter(find.text(tab.label))), isTrue);
      }
    });
  });

  group('PhotoGround', () {
    const List<ScrimStop> scrim = <ScrimStop>[(0, 0.6), (1, 1)];

    testWidgets('lays the photograph from the top and fades past its foot', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const SizedBox(
            height: 600,
            child: PhotoGround(
              image: AssetImage('missing.jpg'),
              height: 400,
              alignment: Alignment.bottomCenter,
              scrim: scrim,
              child: Text('Half marathon'),
            ),
          ),
        ),
      );
      final Image image = tester.widget<Image>(find.byType(Image));
      expect(image.fit, BoxFit.cover);
      expect(image.alignment, Alignment.bottomCenter);
      expect(tester.getSize(find.byType(ClipRect).last), const Size(345, 400));

      final Finder fade = find.descendant(
        of: find.byType(PhotoGround),
        matching: find.byType(DecoratedBox),
      );
      expect(tester.getSize(fade).height, 401);
      final LinearGradient gradient =
          (tester.widget<DecoratedBox>(fade).decoration as BoxDecoration)
                  .gradient!
              as LinearGradient;
      expect(gradient.stops, <double>[0, 1]);
      expect(gradient.colors.last, AppColors.ground);
    });

    testWidgets('draws the part of a real photograph it was asked for', (
      tester,
    ) async {
      // White above, mid grey below: which half shows is the crop.
      late final MemoryImage photo;
      await tester.runAsync(() async {
        final ui.PictureRecorder recorder = ui.PictureRecorder();
        Canvas(recorder)
          ..drawRect(
            const Rect.fromLTWH(0, 0, 100, 200),
            Paint()..color = const Color(0xFFFFFFFF),
          )
          ..drawRect(
            const Rect.fromLTWH(0, 200, 100, 200),
            Paint()..color = const Color(0xFF808080),
          );
        final ui.Image drawn = await recorder.endRecording().toImage(100, 400);
        final ByteData? png = await drawn.toByteData(
          format: ui.ImageByteFormat.png,
        );
        photo = MemoryImage(png!.buffer.asUint8List());
      });

      Future<List<int>> column(Alignment alignment) async {
        final GlobalKey key = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: RepaintBoundary(
                key: key,
                child: SizedBox(
                  width: 100,
                  height: 200,
                  child: PhotoGround(
                    image: photo,
                    height: 100,
                    alignment: alignment,
                    scrim: const <ScrimStop>[(0, 0), (0.5, 0), (1, 1)],
                  ),
                ),
              ),
            ),
          ),
        );
        late final ByteData pixels;
        await tester.runAsync(
          () => precacheImage(photo, tester.element(find.byType(Image))),
        );
        await tester.pump();
        await tester.runAsync(() async {
          final ui.Image shot =
              await (key.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage();
          pixels = (await shot.toByteData())!;
        });
        return <int>[
          for (final int y in <int>[10, 150])
            pixels.getUint8((y * 100 + 50) * 4),
        ];
      }

      const int ground = 0x0E;
      expect(await column(Alignment.topCenter), <int>[0xFF, ground]);
      expect(await column(Alignment.bottomCenter), <int>[0x80, ground]);
    });

    testWidgets('a missing photograph leaves the content on the ground', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const SizedBox(
            height: 600,
            child: PhotoGround(
              image: AssetImage('missing.jpg'),
              scrim: scrim,
              child: Text('Half marathon'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Half marathon'), findsOneWidget);
    });

    testWidgets('zoom enlarges the photograph inside the same box', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const SizedBox(
            height: 600,
            child: PhotoGround(
              image: AssetImage('missing.jpg'),
              zoom: 2,
              scrim: scrim,
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byType(Opacity)), const Size(690, 1200));
      expect(tester.getSize(find.byType(PhotoGround)), const Size(345, 600));
    });

    testWidgets('only the content is read out', (tester) async {
      await tester.pumpWidget(
        _host(
          const SizedBox(
            height: 600,
            child: PhotoGround(
              image: AssetImage('missing.jpg'),
              scrim: scrim,
              child: Text('Half marathon'),
            ),
          ),
        ),
      );
      expect(
        tester.widget<Image>(find.byType(Image)).excludeFromSemantics,
        isTrue,
      );
      expect(find.bySemanticsLabel('Half marathon'), findsOneWidget);
    });
  });

  group('ChoicePills', () {
    const List<String> feelings = <String>['Easy', 'Fine', 'Hard', 'All out'];

    testWidgets('marks the chosen one and reports a new one', (tester) async {
      final List<int> picked = <int>[];
      await tester.pumpWidget(
        _host(
          ChoicePills(
            labels: feelings,
            selectedIndex: 2,
            onSelected: picked.add,
          ),
        ),
      );
      expect(
        tester.getSemantics(find.text('Hard')),
        matchesSemantics(
          label: 'Hard',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasSelectedState: true,
          isSelected: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ),
      );
      await tester.tap(find.text('Easy'));
      await tester.pumpAndSettle();
      expect(picked, <int>[0]);
    });

    testWidgets('nothing is chosen until something is', (tester) async {
      await tester.pumpWidget(
        _host(
          ChoicePills(
            labels: feelings,
            selectedIndex: null,
            onSelected: (_) {},
          ),
        ),
      );
      for (final String feeling in feelings) {
        final SemanticsNode node = tester.getSemantics(find.text(feeling));
        expect(node.flagsCollection.isSelected, ui.Tristate.isFalse);
      }
    });

    testWidgets('is announced as disabled without an action', (tester) async {
      await tester.pumpWidget(
        _host(
          const ChoicePills(
            labels: feelings,
            selectedIndex: null,
            onSelected: null,
          ),
        ),
      );
      expect(
        tester.getSemantics(find.text('Easy')),
        matchesSemantics(
          label: 'Easy',
          isButton: true,
          hasEnabledState: true,
          hasSelectedState: true,
          isInMutuallyExclusiveGroup: true,
        ),
      );
    });

    testWidgets('fits 320 wide at a text size of 1.3, 44 tall', (tester) async {
      await tester.pumpWidget(
        _host(
          ChoicePills(labels: feelings, selectedIndex: 2, onSelected: (_) {}),
          width: 272,
          textScale: 1.3,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(ChoicePills)).height, 44);
      final Size target = tester.getSemantics(find.text('All out')).rect.size;
      expect(target.height, greaterThanOrEqualTo(44));
      expect(target.width, greaterThanOrEqualTo(44));
    });

    testWidgets('a long answer wraps before it goes under 13 points', (
      tester,
    ) async {
      const String long = 'Harder than it should have been';
      for (final double textScale in <double>[1, 1.3, 2]) {
        await tester.pumpWidget(
          _host(
            ChoicePills(
              labels: const <String>['Easy', long, 'Hard'],
              selectedIndex: null,
              onSelected: (_) {},
            ),
            width: 272,
            textScale: textScale,
          ),
        );
        expect(tester.takeException(), isNull);
        expect(
          14 * textScale * _drawnScale(tester, long),
          greaterThanOrEqualTo(12.999),
        );
        expect(
          tester.getSize(find.byType(ChoicePills)).height,
          greaterThan(44),
        );
      }
    });
  });

  group('SegmentProgress', () {
    List<BoxDecoration> bars(WidgetTester tester) => tester
        .widgetList<Container>(
          find.descendant(
            of: find.byType(SegmentProgress),
            matching: find.byType(Container),
          ),
        )
        .map((Container bar) => bar.decoration! as BoxDecoration)
        .toList();

    testWidgets('fills what is done and part of what is under way', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(const SegmentProgress(total: 4, completed: 2, current: 0.62)),
      );
      final List<BoxDecoration> drawn = bars(tester);
      expect(drawn, hasLength(4));
      expect(drawn[0].color, AppColors.textPrimary);
      expect(drawn[1].color, AppColors.textPrimary);
      expect(drawn[2].gradient!.stops, <double>[0, 0.62, 0.62, 1]);
      expect(drawn[3].color, AppColors.elevated);
      expect(drawn[3].gradient, isNull);
    });

    testWidgets('a warm-up and a cool-down are a short bar at each end', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const SegmentProgress(total: 4, completed: 0, lead: 0.5, tail: 0),
        ),
      );
      final List<BoxDecoration> drawn = bars(tester);
      expect(drawn, hasLength(6));
      expect(drawn.first.gradient!.stops, <double>[0, 0.5, 0.5, 1]);
      expect(drawn[1].color, AppColors.elevated);
      expect(drawn.last.color, AppColors.elevated);

      final Finder all = find.descendant(
        of: find.byType(SegmentProgress),
        matching: find.byType(Container),
      );
      final double end = tester.getSize(all.first).width;
      final double part = tester.getSize(all.at(1)).width;
      expect(end, tester.getSize(all.last).width);
      expect(end, lessThan(part / 2));
      expect(end, greaterThan(12));
    });

    testWidgets('a set that has run past its end draws full', (tester) async {
      await tester.pumpWidget(
        _host(const SegmentProgress(total: 4, completed: 5, current: 3)),
      );
      for (final BoxDecoration bar in bars(tester)) {
        expect(bar.color, AppColors.textPrimary);
      }
    });

    testWidgets('says its label, and is skipped without one', (tester) async {
      await tester.pumpWidget(
        _host(
          const SegmentProgress(
            total: 4,
            completed: 2,
            semanticsLabel: 'Rep 3 of 4',
          ),
        ),
      );
      expect(find.bySemanticsLabel('Rep 3 of 4'), findsOneWidget);
      await tester.pumpWidget(
        _host(const SegmentProgress(total: 4, completed: 2)),
      );
      expect(find.bySemanticsLabel('Rep 3 of 4'), findsNothing);
    });

    testWidgets('forty reps are forty bars that can still be told apart', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(const SegmentProgress(total: 40, completed: 12), width: 272),
      );
      expect(tester.takeException(), isNull);
      final Finder all = find.descendant(
        of: find.byType(SegmentProgress),
        matching: find.byType(Container),
      );
      expect(all, findsNWidgets(40));
      final Rect whole = tester.getRect(find.byType(SegmentProgress));
      double right = whole.left - 2;
      for (int i = 0; i < 40; i++) {
        final Rect bar = tester.getRect(all.at(i));
        expect(bar.width, greaterThanOrEqualTo(4));
        expect(bar.left - right, moreOrLessEquals(2));
        right = bar.right;
      }
      expect(right, moreOrLessEquals(whole.right));
    });
  });

  group('MessageComposer', () {
    late TextEditingController message;
    setUp(() => message = TextEditingController());
    tearDown(() => message.dispose());

    testWidgets('sends from the button and from the keyboard', (tester) async {
      int sent = 0;
      await tester.pumpWidget(
        _host(MessageComposer(controller: message, onSend: () => sent++)),
      );
      await tester.enterText(find.byType(TextField), 'Should I run today?');
      await tester.tap(find.byIcon(Icons.arrow_upward));
      await tester.pumpAndSettle();
      expect(sent, 1);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      expect(sent, 2);
      expect(message.text, 'Should I run today?');
    });

    testWidgets('the button is named, and both parts are 52 tall', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(MessageComposer(controller: message, onSend: _nothing)),
      );
      expect(
        tester.getSemantics(find.byIcon(Icons.arrow_upward)),
        matchesSemantics(
          label: 'Send',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      expect(find.text('Ask your coach'), findsOneWidget);
      expect(tester.getSize(find.byType(TextField)).height, 52);
      expect(tester.getSize(find.byType(MessageComposer)).height, 52);
    });

    testWidgets('disabled, neither part does anything', (tester) async {
      int sent = 0;
      await tester.pumpWidget(
        _host(
          MessageComposer(
            controller: message,
            enabled: false,
            onSend: () => sent++,
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.arrow_upward), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(sent, 0);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      expect(
        tester.getSemantics(find.byIcon(Icons.arrow_upward)),
        matchesSemantics(label: 'Send', isButton: true, hasEnabledState: true),
      );
    });

    testWidgets('asked to, the button looks off until something is typed', (
      tester,
    ) async {
      int sent = 0;
      await tester.pumpWidget(
        _host(
          MessageComposer(
            controller: message,
            needsText: true,
            onSend: () => sent++,
          ),
        ),
      );
      final Finder button = find.byIcon(Icons.arrow_upward);
      double dimming() => tester
          .widget<Opacity>(
            find.ancestor(of: button, matching: find.byType(Opacity)).first,
          )
          .opacity;

      expect(dimming(), AppOpacity.disabled);
      expect(
        tester.getSemantics(button),
        matchesSemantics(label: 'Send', isButton: true, hasEnabledState: true),
      );

      // Spaces are not a message.
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(dimming(), AppOpacity.disabled);

      await tester.enterText(find.byType(TextField), 'Should I run today?');
      await tester.pump();
      expect(dimming(), 1);
      expect(
        tester.getSemantics(button),
        matchesSemantics(
          label: 'Send',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      await tester.tap(button);
      expect(sent, 1);
    });

    testWidgets('not asked, the button is bright with nothing typed', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(MessageComposer(controller: message, onSend: _nothing)),
      );
      expect(
        tester
            .widget<Opacity>(
              find
                  .ancestor(
                    of: find.byIcon(Icons.arrow_upward),
                    matching: find.byType(Opacity),
                  )
                  .first,
            )
            .opacity,
        1,
      );
    });

    testWidgets('grows with a long message at 320 wide, to four lines', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          MessageComposer(controller: message, onSend: _nothing),
          width: 272,
          textScale: 1.3,
        ),
      );
      await tester.enterText(find.byType(TextField), 'My calf is tight. ' * 20);
      await tester.pump();
      expect(tester.takeException(), isNull);
      final double height = tester.getSize(find.byType(TextField)).height;
      expect(height, greaterThan(52 * 2));
      expect(height, lessThan(26 * 4 + 32 + 2));
    });
  });

  group('QuestionBubble', () {
    testWidgets('shows all of a message, at the right, and says who spoke', (
      tester,
    ) async {
      final String message = 'Should I still do Sunday? ' * 6;
      await tester.pumpWidget(_host(QuestionBubble(message), textScale: 1.3));
      expect(tester.takeException(), isNull);
      final Rect bubble = tester.getRect(
        find.descendant(
          of: find.byType(QuestionBubble),
          matching: find.byType(DecoratedBox),
        ),
      );
      final Rect row = tester.getRect(find.byType(QuestionBubble));
      final Rect words = tester.getRect(find.text(message));
      expect(bubble.right, row.right);
      expect(bubble.width, lessThanOrEqualTo(QuestionBubble.maxWidth));
      expect(bubble.contains(words.topLeft), isTrue);
      expect(bubble.contains(words.bottomRight), isTrue);
      // Several lines of it, each 23 points at a text size of 1.
      expect(words.height, greaterThan(23 * 1.3 * 3));
      expect(tester.getSemantics(find.text(message)).label, 'You: $message');
    });
  });
}
