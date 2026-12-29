import 'package:flutter/material.dart';

import '../../../design/design.dart';
import '../domain/session_figures.dart';

/// What Health measured beside a session: a tile for each figure there is, and
/// nothing where there is none.
///
/// It says nothing about the workout having been saved: nothing in the app
/// knows whether it was.
class HealthTiles extends StatelessWidget {
  const HealthTiles({super.key, required this.figures});

  final SessionFigures figures;

  /// Whether there is anything to show. A burn that rounds to nothing is not a
  /// figure.
  static bool any(SessionFigures figures) => _tiles(figures).isNotEmpty;

  static List<Widget> _tiles(SessionFigures figures) {
    final average = figures.averageBpm;
    final maximum = figures.maximumBpm;
    final burned = figures.activeKilocalories?.round() ?? 0;
    return <Widget>[
      if (average != null)
        FigureTile(
          label: 'Avg heart',
          figure: '$average',
          unit: 'bpm',
          minHeight: 66,
          semanticsLabel: 'Average heart rate, $average beats per minute',
        ),
      if (maximum != null)
        FigureTile(
          label: 'Max heart',
          figure: '$maximum',
          unit: 'bpm',
          minHeight: 66,
          semanticsLabel: 'Highest heart rate, $maximum beats per minute',
        ),
      if (burned > 0)
        FigureTile(
          label: 'Calories',
          figure: '$burned',
          unit: 'kcal',
          minHeight: 66,
          semanticsLabel: 'Calories burned, $burned',
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tiles = _tiles(figures);
    if (tiles.isEmpty) return const SizedBox.shrink();
    // Three across would draw large text small again to fit it.
    if (isLargeText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final (i, tile) in tiles.indexed) ...<Widget>[
            if (i > 0) const SizedBox(height: 8),
            tile,
          ],
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final (i, tile) in tiles.indexed) ...<Widget>[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: tile),
          ],
        ],
      ),
    );
  }
}
