import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../domain/training_plan.dart';
import 'column_text.dart';
import 'plan_words.dart';
import 'session_labels.dart';

/// Consecutive weeks of one kind, with what to call them.
class PlanWeekGroup {
  PlanWeekGroup._(this.title, SkeletonWeek first, {required this.counts})
    : weeks = <SkeletonWeek>[first];

  final String title;
  final List<SkeletonWeek> weeks;

  /// Whether these weeks have an end, and so a number and a total. A rhythm's
  /// go round.
  final bool counts;

  /// The easy weeks a far race's plan opens with (ADR-0053).
  bool get isLeadIn => weeks.first.easyOnly;

  /// [weeks] by phase, in order. An easier week stays inside its phase: it is
  /// part of a build and not an interruption to it.
  ///
  /// The easy weeks before a build are their own group. Their phase is the
  /// same as the build's first weeks, and under one heading a runner could not
  /// tell where the build starts. [progresses] is false for a plan of level
  /// weeks, which has no phases to name.
  static List<PlanWeekGroup> of(
    List<SkeletonWeek> weeks, {
    bool progresses = true,
  }) {
    final List<PlanWeekGroup> groups = <PlanWeekGroup>[];
    final bool hasLeadIn = weeks.any((w) => w.easyOnly);
    for (final SkeletonWeek week in weeks) {
      final SkeletonWeek? last = groups.lastOrNull?.weeks.first;
      if (last != null &&
          last.phase == week.phase &&
          last.easyOnly == week.easyOnly) {
        groups.last.weeks.add(week);
        continue;
      }
      groups.add(
        PlanWeekGroup._(
          !progresses
              ? 'Every week'
              : week.easyOnly
              ? 'Base weeks'
              : hasLeadIn && week.phase == Phase.base
              ? 'Start of the build'
              : phaseLabel(week.phase),
          week,
          counts: progresses,
        ),
      );
    }
    return groups;
  }
}

/// The sum of the figures on screen, not of what they were rounded from.
///
/// Every row rounds by itself, so adding the exact metres and rounding once
/// gives another answer: a phase listed weeks summing to 373 km under a
/// heading that said 372.
String totalOfWeeks(Iterable<SkeletonWeek> weeks, UnitSystem unit) {
  final int total = weeks.fold<int>(
    0,
    (sum, w) => sum + int.parse(_figureOf(w.volumeMeters, unit)),
  );
  return '$total ${unit.distanceSuffix}';
}

String _figureOf(double meters, UnitSystem unit) =>
    Distance.meters(meters).inDisplayUnit(unit).toStringAsFixed(0);

/// One group of a plan's weeks: its name, and a ruled row for each week with
/// how far it is and how far its long run is.
///
/// Every week here is a *shape* and never a list of sessions. Sessions firm up
/// about a week ahead, so a Tuesday threshold in week nine would present a
/// guess as a commitment.
///
/// **A long run of base weeks is folded.** They are the same two weeks over and
/// over, up to 81 times, and in full they put the build a hundred rows down.
/// Folded, they are said in a sentence, with the runner's own week and the few
/// after it, and all of them are one tap away.
class PlanWeeksTable extends StatefulWidget {
  const PlanWeeksTable({
    super.key,
    required this.group,
    required this.unit,
    this.currentIndex,
    this.pastThrough,
    this.mondayOf,
    this.kindOf,
    this.onOpenWeek,
  });

  final PlanWeekGroup group;
  final UnitSystem unit;

  /// The week the runner is in. Null when it is none of the plan's: before it
  /// starts, or for a plan shown before it is anybody's.
  final int? currentIndex;

  /// The last week that is behind the runner. The one before [currentIndex]
  /// when null, which is right until a plan is over and has no current week.
  final int? pastThrough;

  /// The Monday a week starts on. Null for a plan with no dates yet, whose
  /// weeks go by their number.
  final DateTime Function(SkeletonWeek week)? mondayOf;

  /// A word for a week that is not like the others in its group.
  final String? Function(SkeletonWeek week)? kindOf;

  final void Function(SkeletonWeek week)? onOpenWeek;

  /// The most base weeks that are listed without being asked for.
  static const int foldedFrom = 8;

  @override
  State<PlanWeeksTable> createState() => _PlanWeeksTableState();
}

class _PlanWeeksTableState extends State<PlanWeeksTable> {
  /// The runner's own week and the three after it: one round of the base,
  /// easier week included.
  static const int _shownFolded = 4;

  static const double _total = 52;
  static const double _long = 52;

  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final List<SkeletonWeek> weeks = widget.group.weeks;
    final int first = weeks.first.index;
    final int last = weeks.last.index;
    final String span = first == last ? 'Week $first' : 'Weeks $first to $last';
    final bool folds =
        widget.group.isLeadIn && weeks.length > PlanWeeksTable.foldedFrom;
    final Iterable<SkeletonWeek> shown = !folds || _open ? weeks : _folded();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
          child: Semantics(
            container: true,
            header: true,
            child: Text(
              widget.group.title,
              style: AppType.text(19, weight: FontWeight.w600),
            ),
          ),
        ),
        if (folds) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
            child: Text(_inWords(), style: AppType.body),
          ),
        ],
        const SizedBox(height: AppSpacing.xs),
        RuledTable(
          inset: AppSpacing.screen,
          header: RuledHeader(
            cells: <RuledCell>[
              RuledCell(
                _columnName(
                  !widget.group.counts
                      ? (widget.mondayOf == null ? 'Weeks' : 'Dates')
                      : '$span, ${totalOfWeeks(weeks, widget.unit)}'
                            '${isTight(context) ? '' : ' in all'}',
                ),
              ),
              RuledCell.end(_total, _columnName('Week')),
              RuledCell.end(_long, _columnName('Long')),
            ],
          ),
          rows: <RuledRow>[
            for (final SkeletonWeek week in shown) _row(week),
            if (folds)
              RuledRow(
                height: 52,
                onTap: () => setState(() => _open = !_open),
                cells: <RuledCell>[
                  RuledCell(
                    Text(
                      _open
                          ? 'Show fewer'
                          : 'Show all ${weeks.length} base weeks',
                      style: AppType.text(16, weight: FontWeight.w600),
                    ),
                  ),
                  RuledCell.fit(
                    Icon(
                      _open ? Icons.expand_less : Icons.expand_more,
                      size: 22,
                      color: AppColors.textLabel,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }

  /// This week and the few after it, or the first few when this week is not
  /// one of them.
  Iterable<SkeletonWeek> _folded() {
    final List<SkeletonWeek> weeks = widget.group.weeks;
    final int at = weeks.indexWhere((w) => w.index == widget.currentIndex);
    final int from = at < 0 ? 0 : at.clamp(0, weeks.length - _shownFolded);
    return weeks.skip(from).take(_shownFolded);
  }

  String _inWords() {
    final List<SkeletonWeek> weeks = widget.group.weeks;
    String far(double meters) =>
        '${_figureOf(meters, widget.unit)} ${widget.unit.distanceSuffix}';
    final SkeletonWeek full = weeks.firstWhere(
      (w) => !w.isDeload,
      orElse: () => weeks.first,
    );
    final SkeletonWeek? easier = weeks.where((w) => w.isDeload).firstOrNull;
    return 'Easy running at the distance you run now, until the build starts: '
        '${far(full.volumeMeters)} a week'
        '${easier == null ? '' : ', and ${far(easier.volumeMeters)} every fourth week'}'
        '.';
  }

  static Widget _columnName(String text) => ColumnText(
    Text(
      text,
      style: AppType.text(
        13,
        weight: FontWeight.w500,
        color: AppColors.textBody,
      ),
    ),
  );

  RuledRow _row(SkeletonWeek week) {
    final int? now = widget.currentIndex;
    final bool isCurrent = week.index == now;
    final int past = widget.pastThrough ?? (now ?? 1) - 1;
    final bool isPast = week.index <= past;
    final Color ink = isPast ? AppColors.textLabel : AppColors.textPrimary;
    final DateTime? monday = widget.mondayOf?.call(week);
    final String under = <String>[
      if (isCurrent) 'This week',
      ?widget.kindOf?.call(week),
    ].join(' · ');
    final String total = _figureOf(week.volumeMeters, widget.unit);
    // Race week has none: the race is in its place.
    final bool hasLong = week.longRunMeters > 0;
    final String long = hasLong
        ? _figureOf(week.longRunMeters, widget.unit)
        : '–';

    return RuledRow(
      height: isCurrent ? 58 : 46,
      highlighted: isCurrent,
      onTap: widget.onOpenWeek == null ? null : () => widget.onOpenWeek!(week),
      semanticsLabel: <String>[
        'Week ${week.index}',
        if (monday != null) weekSpan(monday),
        if (under.isNotEmpty) under,
        sayDistance(total, widget.unit),
        if (hasLong) 'long run ${sayDistance(long, widget.unit)}',
        if (isPast) 'past',
      ].join(', '),
      cells: <RuledCell>[
        if (monday != null)
          RuledCell.label(
            38,
            Text(
              '${week.index}',
              style: AppType.text(
                15,
                weight: isCurrent ? FontWeight.w600 : FontWeight.w500,
                color: isCurrent ? AppColors.textPrimary : AppColors.textLabel,
                tabular: true,
              ),
            ),
          ),
        RuledCell(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  monday == null ? 'Week ${week.index}' : shortWeekSpan(monday),
                  style: AppType.text(
                    16,
                    weight: isCurrent ? FontWeight.w600 : FontWeight.w400,
                    color: ink,
                  ),
                ),
                if (under.isNotEmpty)
                  Text(
                    under,
                    style: AppType.text(
                      13,
                      color: isCurrent
                          ? AppColors.textBody
                          : AppColors.textLabel,
                    ),
                  ),
              ],
            ),
          ),
        ),
        RuledCell.end(
          _total,
          Text(
            total,
            style: AppType.text(
              16,
              weight: isCurrent ? FontWeight.w600 : FontWeight.w400,
              color: ink,
              tabular: true,
            ),
          ),
        ),
        RuledCell.end(
          _long,
          Text(
            long,
            style: AppType.text(
              16,
              weight: FontWeight.w300,
              color: isCurrent ? AppColors.textPrimary : AppColors.textLabel,
              tabular: true,
            ),
          ),
        ),
      ],
    );
  }
}
