import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../domain/run_split.dart';
import '../domain/shown_splits.dart';
import 'finished_pieces.dart';
import 'finished_words.dart';

/// A run's splits, folded to one line until the runner asks for the rest.
///
/// **Twenty-two rows was the bottom half of a half marathon's summary.** The
/// full list is the right thing to have and the wrong thing to lead with: on
/// the day of a long run the runner scrolls past a screen of near-identical
/// bars, and the two numbers anybody reads off a list that long are the
/// quickest kilometre and the slowest. So those two are said, the shape of the
/// whole run is drawn in one small chart, and the list is a tap away rather
/// than gone (Matthew, after the Royal Parks half, 2026-10-13).
///
/// A short run is not folded at all. Five rows is not a list anybody needs to
/// be protected from, and a fold over three kilometres would be a control with
/// nothing behind it.
class FoldedSplits extends StatefulWidget {
  const FoldedSplits({
    super.key,
    required this.splits,
    required this.unit,
    this.heartRates = const <int, int>{},
    this.initiallyOpen = false,
  });

  /// A kilometre or a mile each, whichever [unit] reads (`shownSplits`).
  final List<RunSplit> splits;
  final UnitSystem unit;

  /// The average heart rate of each split that has one, by [RunSplit.index].
  final Map<int, int> heartRates;

  final bool initiallyOpen;

  /// Up to this many splits are shown in full, unfolded.
  static const int foldAbove = 5;

  @override
  State<FoldedSplits> createState() => _FoldedSplitsState();
}

double _paceSeconds(RunSplit split) =>
    split.duration.inSeconds / (split.distanceMeters / 1000);

class _FoldedSplitsState extends State<FoldedSplits> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final List<RunSplit> splits = widget.splits;
    final Widget table = _SplitsTable(
      splits: splits,
      unit: widget.unit,
      heartRates: widget.heartRates,
    );
    const Widget heading = FinishedHeading('Splits');

    if (splits.length <= FoldedSplits.foldAbove) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[heading, table],
      );
    }

    // Whole ones only: a 0.69 km sprint for the line must not be crowned
    // the slowest one.
    RunSplit? fastest;
    RunSplit? slowest;
    for (final RunSplit s in splits) {
      if (isPartSplit(s, widget.unit)) continue;
      final double pace = _paceSeconds(s);
      if (fastest == null || pace < _paceSeconds(fastest)) fastest = s;
      if (slowest == null || pace > _paceSeconds(slowest)) slowest = s;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        heading,
        _Shape(splits: splits, unit: widget.unit),
        const SizedBox(height: AppSpacing.lg),
        RuledTable(
          rows: <RuledRow>[
            if (fastest != null) _extreme('Fastest', fastest),
            if (slowest != null && slowest != fastest)
              _extreme('Slowest', slowest),
          ],
        ),
        AnimatedSize(
          duration: AppMotion.base,
          curve: AppMotion.standard,
          alignment: Alignment.topCenter,
          child: _open
              ? Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.lg),
                  child: table,
                )
              : const SizedBox(width: double.infinity),
        ),
        FinishedAction(
          label: _open ? 'Hide splits' : 'Show all ${splits.length} splits',
          icon: _open
              ? Icons.keyboard_arrow_up_rounded
              : Icons.keyboard_arrow_down_rounded,
          onPressed: () => setState(() => _open = !_open),
        ),
      ],
    );
  }

  RuledRow _extreme(String label, RunSplit split) {
    final Pace pace = Pace.secondsPerKilometer(_paceSeconds(split));
    return RuledRow(
      height: 44,
      semanticsLabel:
          '$label, ${widget.unit.isMetric ? 'kilometre' : 'mile'} '
          '${split.index}, ${sayPace(pace, widget.unit)}',
      cells: <RuledCell>[
        RuledCell.label(84, rowName(label)),
        RuledCell(
          Text(
            '${widget.unit.isMetric ? 'km' : 'mile'} ${split.index}',
            style: AppType.text(15, color: AppColors.textLabel, tabular: true),
          ),
        ),
        RuledCell.fit(rowFigure(pace.format(widget.unit))),
      ],
    );
  }
}

/// Every split on a row: which, a bar, its pace, and its average heart rate
/// where any split has one.
class _SplitsTable extends StatelessWidget {
  const _SplitsTable({
    required this.splits,
    required this.unit,
    required this.heartRates,
  });

  final List<RunSplit> splits;
  final UnitSystem unit;
  final Map<int, int> heartRates;

  static const double _which = 58;
  static const double _pace = 78;
  static const double _heart = 48;

  /// One of these splits' own, so a rate with no split to stand beside does
  /// not open an empty column.
  int? _bpm(RunSplit split) => heartRates[split.index] ?? split.avgHr;

  @override
  Widget build(BuildContext context) {
    final double slowest = splits.map(_paceSeconds).fold<double>(1, math.max);
    // Only when some split has one. A column with nothing in it says nothing
    // on every row.
    final bool hasHeart = splits.any((RunSplit s) => _bpm(s) != null);

    // The figures keep their size in larger text and the bars give up their
    // room. The same pace is in the row, and the shape is in the chart above.
    final double text = math.max(1, MediaQuery.textScalerOf(context).scale(1));

    return RuledTable(
      header: RuledHeader(
        cells: _cells(
          text,
          which: _column(unit.isMetric ? 'km' : 'mile'),
          pace: _column('pace'),
          heart: hasHeart ? _column('bpm') : null,
        ),
      ),
      rows: <RuledRow>[
        for (final RunSplit split in splits)
          _row(split, slowest, hasHeart, text),
      ],
    );
  }

  static List<RuledCell> _cells(
    double text, {
    required Widget which,
    required Widget pace,
    Widget? heart,
    Widget bar = const SizedBox.shrink(),
  }) => <RuledCell>[
    if (text > 1.2)
      RuledCell(which)
    else ...<RuledCell>[RuledCell.label(_which, which), RuledCell.drawing(bar)],
    RuledCell.end(_pace * text, pace),
    if (heart != null) RuledCell.end(_heart * text, heart),
  ];

  static Widget _column(String name) =>
      Text(name, style: AppType.text(13, color: AppColors.textLabel));

  RuledRow _row(RunSplit split, double slowest, bool hasHeart, double text) {
    final bool partial = isPartSplit(split, unit);
    final double seconds = _paceSeconds(split);
    final Pace pace = Pace.secondsPerKilometer(seconds);
    final int? bpm = _bpm(split);
    return RuledRow(
      height: 40,
      semanticsLabel: <String>[
        partial
            ? 'Last ${sayDistance(split.distanceMeters, unit)}'
            : '${unit.isMetric ? 'Kilometre' : 'Mile'} ${split.index}',
        sayPace(pace, unit),
        if (bpm != null) 'average heart rate ${sayHeartRate(bpm)}',
      ].join(', '),
      cells: _cells(
        text,
        which: Text(
          partial
              ? Distance.meters(
                  split.distanceMeters,
                ).format(unit, fractionDigits: 2)
              : '${split.index}',
          style: AppType.text(15, color: AppColors.textLabel, tabular: true),
        ),
        bar: RowBar(
          // Against the slowest split, so the bars compare within this run.
          fraction: (seconds / slowest).clamp(0.08, 1.0),
          faint: partial,
        ),
        pace: rowFigure(pace.format(unit)),
        // Nothing where there is nothing. Not a dash and not a nought.
        heart: !hasHeart
            ? null
            : bpm == null
            ? const SizedBox.shrink()
            : rowFigure('$bpm'),
      ),
    );
  }
}

/// Every split as one bar, so the shape of the run reads at a glance: taller is
/// slower, the same way round the list's bars are longer for slower.
class _Shape extends StatelessWidget {
  const _Shape({required this.splits, required this.unit});

  final List<RunSplit> splits;
  final UnitSystem unit;

  static const double _height = 44;

  @override
  Widget build(BuildContext context) {
    final List<double> paces = splits.map(_paceSeconds).toList();
    final double slowest = paces.fold<double>(1, math.max);
    final double quickest = paces.fold<double>(slowest, math.min);
    // Scaled across this run's own range rather than from zero, or every bar
    // of an evenly paced run is the same height and the chart says nothing.
    // The floor keeps the quickest one visible as a bar.
    final double range = slowest - quickest;
    return Semantics(
      label: 'Pace of each split, slower is taller',
      child: SizedBox(
        height: _height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            for (int i = 0; i < splits.length; i++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(left: i == 0 ? 0 : 3),
                  child: Container(
                    height:
                        _height *
                        (range <= 0
                            ? 0.6
                            : 0.25 + 0.75 * (paces[i] - quickest) / range),
                    decoration: BoxDecoration(
                      color: isPartSplit(splits[i], unit)
                          ? AppColors.choiceEdge
                          : AppColors.textPrimary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
