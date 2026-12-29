/// Lift's own pieces, drawn from the real widgets in `lib/src/design`.
///
/// The check that what was built matches what was chosen in `lift_mix.dart`.
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_pieces.dart
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/tracking/domain/bar_load.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import 'plate.dart';

List<SheetSquare> _sets(int count, int reps, SquareState state) =>
    <SheetSquare>[for (var i = 0; i < count; i++) SheetSquare('$reps', state)];

class _Pieces extends StatelessWidget {
  const _Pieces({this.pounds = false});

  final bool pounds;

  @override
  Widget build(BuildContext context) {
    final unit = pounds ? MassUnit.pounds : MassUnit.kilograms;
    final weight = pounds ? Mass.pounds(225) : const Mass.kilograms(62.5);
    return Material(
      color: AppColors.groundLive,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          60,
          AppSpacing.screen,
          24,
        ),
        children: <Widget>[
          const CapLabel('Push', color: AppColors.textPrimary),
          HeroFigure(pounds ? '225' : '62.5', unit: pounds ? 'LB' : 'KG'),
          const SizedBox(height: 12),
          SetSheet(
            rowHeight: 44,
            onSquare: (_, _) {},
            lines: <SheetLine>[
              const SheetLine(
                name: 'Bench press',
                squares: <SheetSquare>[
                  SheetSquare('8', SquareState.beat),
                  SheetSquare('8', SquareState.now),
                  SheetSquare('8', SquareState.planned),
                ],
                end: '62.5',
                strong: true,
                mark: '+2.5',
              ),
              SheetLine(
                name: 'Incline dumbbell press',
                squares: _sets(4, 10, SquareState.done),
                end: '22',
              ),
              SheetLine(
                name: 'Shoulder press',
                squares: _sets(3, 8, SquareState.old),
                end: '40',
                struck: true,
              ),
            ],
          ),
          const SizedBox(height: 14),
          LoadedBar(
            load: BarLoad.of(weight, unit)!,
            unit: unit,
            height: 100,
            bleed: AppSpacing.screen,
          ),
          const SizedBox(height: 14),
          const Row(
            children: <Widget>[
              Expanded(
                child: FigureTile(label: 'Heart', figure: '141', unit: 'bpm'),
              ),
              SizedBox(width: 8),
              Expanded(
                child: FigureTile(label: 'Set peak', figure: '156'),
              ),
              SizedBox(width: 8),
              Expanded(
                child: FigureTile(label: 'Rest set', figure: '2:00'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          CoachFrame(line: 'Every set landed. Bench goes up.', onTap: () {}),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                flex: 3,
                child: SlabButton(label: 'Log set', onPressed: () {}),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SlabButton(
                  label: 'Rest 2:00',
                  filled: false,
                  onPressed: () {},
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const SlabButton(label: 'Start session', onPressed: null),
        ],
      ),
    );
  }
}

void main() {
  testWidgets('P1 The pieces', (tester) async {
    await plate(tester, 'p-1-pieces', const _Pieces());
  });
  testWidgets('P2 The pieces, in pounds on a narrow phone', (tester) async {
    await plate(
      tester,
      'p-2-pieces-small',
      const _Pieces(pounds: true),
      size: kSmallPhone,
    );
  });
}
