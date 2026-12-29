import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/tracking/domain/bar_load.dart';
import 'package:mgk_units/mgk_units.dart';

Future<void> _show(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(393, 852),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, page) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: page!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: child,
        ),
      ),
    ),
  );
}

List<SheetSquare> _sets(int count, int reps, SquareState state) =>
    <SheetSquare>[for (var i = 0; i < count; i++) SheetSquare('$reps', state)];

void main() {
  group('SetSheet', () {
    testWidgets('a row says its lift, its sets and its weight', (tester) async {
      await _show(
        tester,
        SetSheet(
          lines: <SheetLine>[
            SheetLine(
              name: 'Bench press',
              squares: _sets(3, 8, SquareState.planned),
              end: '62.5',
              mark: '+2.5',
              strong: true,
            ),
            SheetLine(
              name: 'Cable fly',
              squares: _sets(3, 12, SquareState.planned),
              end: '15',
            ),
          ],
        ),
      );
      expect(
        find.textContaining('Bench press', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('+2.5'), findsOneWidget);
      expect(find.text('62.5'), findsOneWidget);
      expect(find.text('8'), findsNWidgets(3));
      expect(find.text('12'), findsNWidgets(3));
      expect(find.text('KG'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('pressing a square says which lift and which set', (
      tester,
    ) async {
      final pressed = <(int, int)>[];
      await _show(
        tester,
        SetSheet(
          rowHeight: 48,
          onSquare: (line, set) => pressed.add((line, set)),
          lines: <SheetLine>[
            SheetLine(
              name: 'Bench press',
              squares: _sets(3, 8, SquareState.planned),
              end: '62.5',
            ),
            SheetLine(
              name: 'Cable fly',
              squares: const <SheetSquare>[
                SheetSquare('12', SquareState.done),
                SheetSquare('11', SquareState.now),
                SheetSquare('10', SquareState.planned),
              ],
              end: '15',
            ),
          ],
        ),
      );
      await tester.tap(find.text('11'));
      await tester.pumpAndSettle();
      expect(pressed, <(int, int)>[(1, 1)]);
      expect(
        find.bySemanticsLabel('Set 2, 11'),
        findsOneWidget,
        reason: 'a pressed square is said for itself',
      );
    });

    testWidgets('a square that is pressed is as tall as a finger needs', (
      tester,
    ) async {
      await _show(
        tester,
        SetSheet(
          rowHeight: 48,
          onSquare: (_, _) {},
          lines: <SheetLine>[
            SheetLine(
              name: 'Bench press',
              squares: _sets(3, 8, SquareState.planned),
              end: '62.5',
            ),
          ],
        ),
      );
      final slot = tester.getSize(find.bySemanticsLabel('Set 1, 8'));
      expect(slot.height, greaterThanOrEqualTo(48));
      expect(slot.width, greaterThanOrEqualTo(44));
    });

    group('whose lifts can be moved', () {
      List<SheetLine> lines(int count, {int strong = 0}) => <SheetLine>[
        for (var i = 0; i < count; i++)
          SheetLine(
            id: i,
            name: 'Lift $i',
            squares: _sets(3, 8, SquareState.planned),
            end: '60',
            strong: i == strong,
          ),
      ];

      testWidgets('held by its name, a lift is dragged to where it lands', (
        tester,
      ) async {
        final moves = <(int, int)>[];
        final taken = <int>[];
        await _show(
          tester,
          SizedBox(
            height: 400,
            child: SetSheet(
              rowHeight: 48,
              onSquare: (_, _) {},
              onLine: taken.add,
              onMove: (from, to) => moves.add((from, to)),
              lines: lines(3),
            ),
          ),
        );
        await tester.tap(find.text('Lift 1'));
        await tester.pumpAndSettle();
        expect(taken, <int>[1], reason: 'pressed, it is not held');
        expect(moves, isEmpty);

        final gesture = await tester.startGesture(
          tester.getCenter(find.text('Lift 0')),
        );
        await tester.pump(const Duration(milliseconds: 600));
        for (var i = 0; i < 10; i++) {
          await gesture.moveBy(const Offset(0, 11));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await gesture.up();
        await tester.pumpAndSettle();
        // The row it lands on, not the gap it was let go over.
        expect(moves, <(int, int)>[(0, 2)]);
      });

      testWidgets('it scrolls in the room it has, with the strong lift in '
          'view', (tester) async {
        Widget sheet(int strong) => SizedBox(
          height: 220,
          child: SetSheet(
            rowHeight: 48,
            onSquare: (_, _) {},
            onLine: (_) {},
            onMove: (_, _) {},
            lines: lines(12, strong: strong),
          ),
        );
        for (final strong in <int>[10, 0, 6]) {
          await _show(tester, sheet(strong));
          await tester.pumpAndSettle();
          final room = tester.getRect(find.byType(SetSheet));
          final row = tester.getRect(find.text('Lift $strong'));
          expect(room.height, 220);
          expect(row.top, greaterThanOrEqualTo(room.top + 22));
          expect(row.bottom, lessThanOrEqualTo(room.bottom));
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('a square can be held for its own menu', (tester) async {
        final held = <(int, int)>[];
        final pressed = <(int, int)>[];
        await _show(
          tester,
          SizedBox(
            height: 300,
            child: SetSheet(
              rowHeight: 48,
              onSquare: (line, set) => pressed.add((line, set)),
              onSquareHold: (line, set) => held.add((line, set)),
              onMove: (_, _) {},
              lines: lines(2),
            ),
          ),
        );
        await tester.longPress(find.text('8').at(4));
        await tester.pumpAndSettle();
        expect(held, <(int, int)>[(1, 1)]);
        expect(pressed, isEmpty);
      });
    });

    testWidgets('a lift with fewer sets keeps its weight in the column', (
      tester,
    ) async {
      await _show(
        tester,
        SetSheet(
          lines: <SheetLine>[
            SheetLine(
              name: 'Squat',
              squares: _sets(4, 5, SquareState.planned),
              end: '100',
            ),
            SheetLine(
              name: 'Leg curl',
              squares: _sets(2, 12, SquareState.planned),
              end: '35',
            ),
          ],
        ),
      );
      expect(
        tester.getTopRight(find.text('100')).dx,
        tester.getTopRight(find.text('35')).dx,
      );
      // The first squares of both lifts stand in the same column too.
      expect(
        tester.getCenter(find.text('5').first).dx,
        closeTo(tester.getCenter(find.text('12').first).dx, 0.5),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('read as a row when its squares are not pressed', (
      tester,
    ) async {
      await _show(
        tester,
        SetSheet(
          lines: <SheetLine>[
            SheetLine(
              name: 'Bench press',
              squares: _sets(3, 8, SquareState.planned),
              end: '62.5',
              semanticsLabel: 'Bench press, 3 sets of 8 at 62.5 kg',
            ),
          ],
        ),
      );
      expect(
        find.bySemanticsLabel('Bench press, 3 sets of 8 at 62.5 kg'),
        findsOneWidget,
      );
    });

    for (final (String what, Size size, double scale, int sets)
        in <(String, Size, double, int)>[
          ('six sets', const Size(393, 852), 1, 6),
          ('a narrow phone', const Size(320, 568), 1, 4),
          ('large text', const Size(393, 852), 2, 3),
          ('large text on a narrow phone', const Size(320, 568), 2, 5),
        ]) {
      testWidgets('$what: the squares take a row of their own', (tester) async {
        await _show(
          tester,
          size: size,
          textScale: scale,
          SetSheet(
            lines: <SheetLine>[
              SheetLine(
                name: 'Incline dumbbell press',
                squares: _sets(sets, 10, SquareState.planned),
                end: '22',
                mark: '+2',
              ),
              SheetLine(
                name: 'Triceps pushdown',
                squares: _sets(3, 12, SquareState.done),
                end: '25',
              ),
            ],
          ),
        );
        expect(tester.takeException(), isNull);
        final name = tester.getRect(
          find.textContaining('Incline dumbbell press', findRichText: true),
        );
        final square = tester.getRect(find.text('10').first);
        expect(
          square.top,
          greaterThanOrEqualTo(name.bottom - 1),
          reason: 'the squares stand under the name',
        );
        expect(find.text('10'), findsNWidgets(sets));
        // Side by side while there is room, not one to a line.
        expect(
          tester.getRect(find.text('10').at(1)).left,
          greaterThan(square.right),
        );
      });
    }
  });

  group('SlabButton', () {
    testWidgets('is pressed, and says its words not its capitals', (
      tester,
    ) async {
      var pressed = 0;
      await _show(
        tester,
        SlabButton(label: 'Start session', onPressed: () => pressed++),
      );
      expect(find.text('START SESSION'), findsOneWidget);
      expect(find.bySemanticsLabel('Start session'), findsOneWidget);
      await tester.tap(find.text('START SESSION'));
      await tester.pumpAndSettle();
      expect(pressed, 1);
    });

    testWidgets('with nothing to do it is drawn and cannot be pressed', (
      tester,
    ) async {
      await _show(tester, const SlabButton(label: 'Log set', onPressed: null));
      final semantics = tester.getSemantics(find.bySemanticsLabel('Log set'));
      expect(semantics.flagsCollection.isEnabled.toBoolOrNull(), isFalse);
    });

    testWidgets('busy, it shows it is working and ignores a press', (
      tester,
    ) async {
      var pressed = 0;
      await _show(
        tester,
        SlabButton(label: 'Change it', busy: true, onPressed: () => pressed++),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(SlabButton), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 300));
      expect(pressed, 0);
    });

    testWidgets('a long word is drawn smaller, not cut', (tester) async {
      await _show(
        tester,
        size: const Size(320, 568),
        textScale: 2,
        Row(
          children: <Widget>[
            Expanded(
              child: SlabButton(label: 'Start session', onPressed: () {}),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SlabButton(
                label: 'Rest 2:00',
                filled: false,
                onPressed: () {},
              ),
            ),
          ],
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('the figures', () {
    testWidgets('a tile says its label with its figure', (tester) async {
      await _show(
        tester,
        const Row(
          children: <Widget>[
            Expanded(
              child: FigureTile(label: 'Heart', figure: '141', unit: 'bpm'),
            ),
            SizedBox(width: 8),
            Expanded(
              child: FigureTile(label: 'Set peak', figure: '156'),
            ),
          ],
        ),
      );
      expect(find.text('HEART'), findsOneWidget);
      expect(find.bySemanticsLabel('Heart, 141 bpm'), findsOneWidget);
      expect(find.bySemanticsLabel('Set peak, 156'), findsOneWidget);
    });

    testWidgets('four tiles fit a narrow phone at large text', (tester) async {
      await _show(
        tester,
        size: const Size(320, 568),
        textScale: 2,
        const Row(
          children: <Widget>[
            Expanded(
              child: FigureTile(label: 'Time', figure: '1:52:10'),
            ),
            SizedBox(width: 8),
            Expanded(
              child: FigureTile(label: 'Sets', figure: '15'),
            ),
            SizedBox(width: 8),
            Expanded(
              child: FigureTile(label: 'Heart', figure: '124'),
            ),
            SizedBox(width: 8),
            Expanded(
              child: FigureTile(label: 'Kcal', figure: '318'),
            ),
          ],
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('the leading figure is drawn smaller before it is broken', (
      tester,
    ) async {
      await _show(
        tester,
        size: const Size(320, 568),
        textScale: 2,
        const HeroFigure('12498', unit: 'KG'),
      );
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('12498 KG'), findsOneWidget);
    });

    testWidgets('a small label is drawn in capitals and read in words', (
      tester,
    ) async {
      await _show(tester, const CapLabel('How did it feel?'));
      expect(find.text('HOW DID IT FEEL?'), findsOneWidget);
      expect(find.bySemanticsLabel('How did it feel?'), findsOneWidget);
    });

    testWidgets('the coach frame opens the conversation', (tester) async {
      var opened = 0;
      await _show(
        tester,
        CoachFrame(
          line: 'Every set landed. Bench goes up.',
          onTap: () => opened++,
        ),
      );
      await tester.tap(find.text('Every set landed. Bench goes up.'));
      await tester.pumpAndSettle();
      expect(opened, 1);
    });
  });

  group('LoadedBar', () {
    testWidgets('says the plates for each side and the bar it assumed', (
      tester,
    ) async {
      await _show(
        tester,
        LoadedBar(
          load: BarLoad.of(const Mass.kilograms(62.5), MassUnit.kilograms)!,
          unit: MassUnit.kilograms,
        ),
      );
      expect(find.text('EACH SIDE  20 + 1.25'), findsOneWidget);
      expect(find.text('20 kg bar'), findsOneWidget);
      expect(
        find.bySemanticsLabel('On a 20 kg bar. Each side  20 + 1.25.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('a weight no plates make says what is left over', (
      tester,
    ) async {
      await _show(
        tester,
        LoadedBar(
          load: BarLoad.of(const Mass.kilograms(61), MassUnit.kilograms)!,
          unit: MassUnit.kilograms,
        ),
      );
      expect(find.text('EACH SIDE  20, AND 0.5 MORE'), findsOneWidget);
    });
  });
}
