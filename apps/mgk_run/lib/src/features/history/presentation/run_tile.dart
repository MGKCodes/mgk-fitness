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
    this.today,
  });

  final RunSummary run;
  final UnitSystem unit;
  final VoidCallback? onTap;

  /// The day the log is read on, so a run from an earlier year says which.
  final DateTime? today;

  /// Draws the rule under it as well, which closes the log.
  final bool last;

  @override
  Widget build(BuildContext context) {
    final List<String> figures = <String>[
      run.duration.hoursMinutesSeconds,
      ?_pace(run)?.format(unit),
    ];
    return RunRow(
      thumbnail: RouteThumbnail(points: run.points, type: run.type),
      last: last,
      onTap: onTap,
      detail: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            shortRunDate(run.startedAt, today: today),
            style: AppType.text(17, weight: FontWeight.w500),
          ),
          const SizedBox(height: 1),
          _Figures(figures),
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

/// A run's time and pace: on one line where they fit it, and on a line each
/// where they do not. The line never breaks inside a figure.
class _Figures extends StatelessWidget {
  const _Figures(this.figures);

  final List<String> figures;

  @override
  Widget build(BuildContext context) {
    final TextStyle style = AppType.text(
      14,
      color: AppColors.textBody,
      tabular: true,
    );
    final String joined = figures.join('  ·  ');
    final double needed = _widthOf(context, joined, style);
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final String line
              in needed <= constraints.maxWidth ? <String>[joined] : figures)
            // One figure alone outgrows the row only at the largest text a
            // phone has, where it is drawn a little smaller and still large.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(line, softWrap: false, style: style),
            ),
        ],
      ),
    );
  }

  /// How wide [text] is drawn, as the [Text] above draws it.
  static double _widthOf(BuildContext context, String text, TextStyle style) {
    TextStyle drawn = DefaultTextStyle.of(context).style.merge(style);
    if (MediaQuery.boldTextOf(context)) {
      drawn = drawn.copyWith(fontWeight: FontWeight.bold);
    }
    final TextPainter painter = TextPainter(
      text: TextSpan(text: text, style: drawn),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final double width = painter.width;
    painter.dispose();
    return width;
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
          focusInset: const EdgeInsets.symmetric(horizontal: -10),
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
                // Not a RuledCell, which measures its text in a way that
                // [_Figures] cannot answer.
                Expanded(child: detail),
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
///
/// With [today], a run from another year carries its year: "23 Aug 2025". A
/// log that runs past twelve months has two of every date otherwise.
String shortRunDate(DateTime at, {DateTime? today}) {
  final String day = '${at.day} ${_months[at.month - 1]}';
  return today == null || today.year == at.year ? day : '$day ${at.year}';
}
