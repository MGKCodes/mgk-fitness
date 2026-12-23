import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../../recording/domain/run_summary.dart';
import 'route_thumbnail.dart';

/// One run in the training log: its route sketched, the day it happened with
/// its time and pace under it, and its distance at the end of the row.
///
/// A ruled row, as every table in the app is. The distance is a column, so a
/// month of runs can be compared by running an eye down it.
class RunTile extends StatelessWidget {
  const RunTile({
    super.key,
    required this.run,
    this.unit = UnitSystem.metric,
    this.onTap,
    this.last = false,
  });

  final RunSummary run;
  final UnitSystem unit;
  final VoidCallback? onTap;

  /// Draws the rule under it as well, which closes the log.
  final bool last;

  @override
  Widget build(BuildContext context) {
    final List<String> figures = <String>[
      run.duration.hoursMinutesSeconds,
      ?_pace(run)?.format(unit),
    ];
    final bool large = MediaQuery.textScalerOf(context).scale(16) > 16 * 1.3;
    return RunRow(
      thumbnail: RouteThumbnail(points: run.points, type: run.type),
      last: last,
      onTap: onTap,
      detail: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            shortRunDate(run.startedAt),
            style: AppType.text(17, weight: FontWeight.w500),
          ),
          const SizedBox(height: 1),
          // One line, or a line each for somebody reading large text. Never
          // broken inside a figure, which is where the text would break it.
          for (final String line
              in large ? figures : <String>[figures.join('  ·  ')])
            Text(
              line,
              softWrap: false,
              style: AppType.text(14, color: AppColors.textBody, tabular: true),
            ),
        ],
      ),
      figure: Text(
        Distance.meters(run.distanceMeters).format(unit),
        style: AppType.text(17, weight: FontWeight.w300, tabular: true),
      ),
    );
  }

  /// The stored average when there is one, else derived from the totals. A run
  /// with no distance has no pace — showing `0:00 /km` would be a lie.
  Pace? _pace(RunSummary run) {
    if (run.avgPaceSecondsPerKm != null) {
      return Pace.secondsPerKilometer(run.avgPaceSecondsPerKm!);
    }
    if (run.distanceMeters > 0) {
      return Pace.from(Distance.meters(run.distanceMeters), run.duration);
    }
    return null;
  }
}

/// The shape of a row in the log, for a run and for the placeholders that stand
/// in before there is one.
///
/// `RuledTable` draws this look for a table whose rows are all there at once.
/// The log is built a row at a time as it scrolls, so each row draws its own
/// rule.
class RunRow extends StatelessWidget {
  const RunRow({
    super.key,
    required this.thumbnail,
    required this.detail,
    required this.figure,
    required this.last,
    this.onTap,
  });

  final Widget thumbnail;
  final Widget detail;
  final Widget figure;
  final bool last;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const BorderSide rule = BorderSide(color: AppColors.hairline);
    final bool tappable = onTap != null;
    return MergeSemantics(
      child: Semantics(
        button: tappable ? true : null,
        child: PressScale(
          enabled: tappable,
          // A log scrolls as often as it is tapped.
          haptic: false,
          scale: 0.99,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 68),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            decoration: BoxDecoration(
              // Clear, not absent: the gaps in the row are part of the target.
              color: Colors.transparent,
              border: Border(top: rule, bottom: last ? rule : BorderSide.none),
            ),
            child: Row(
              children: <Widget>[
                thumbnail,
                const SizedBox(width: AppSpacing.md),
                RuledCell(detail),
                const SizedBox(width: AppSpacing.sm),
                RuledCell.end(78, figure),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const List<String> _months = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "23 Aug" — a run's day, as the log row writes it.
///
/// Public so that anything naming a run in a sentence names it the same way the
/// row the runner tapped did. The coach in particular: a question about "my run
/// on 23 Aug" has to match what they were looking at, or the two are about
/// different runs as far as the reader is concerned.
String shortRunDate(DateTime at) => '${at.day} ${_months[at.month - 1]}';
