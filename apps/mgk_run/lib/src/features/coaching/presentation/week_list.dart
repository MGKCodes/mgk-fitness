import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../../recording/domain/run_summary.dart';
import '../domain/prescribed_distance.dart';
import '../domain/race_day.dart';
import '../domain/session_effort.dart';
import '../domain/session_status.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import 'column_text.dart';
import 'plan_words.dart';
import 'session_labels.dart';
import 'session_steps_table.dart';

/// One week as a ruled table, Monday to Sunday: what the plan asked for, and
/// beside it what was run.
///
/// **A list, not a grid.** A seven-column grid gives each day about 48 points,
/// which holds a mark and a figure and no more. A row holds the day, the
/// session by name and both distances. The grid is [WeekCalendar], where weeks
/// are stacked and the job is comparing them.
///
/// **The two columns are not the same kind of number.** A plan is a round
/// figure somebody would say, and a run is what the phone measured, to a
/// decimal. The unit is said once, beside the total, so that the figures line
/// up.
class WeekList extends StatelessWidget {
  const WeekList({
    super.key,
    required this.week,
    required this.weekStart,
    this.now,
    this.runs = const <RunSummary>[],
    this.statusFor,
    this.onTapDay,
    this.unit = UnitSystem.metric,
    this.raceDay,
    this.heading,
  });

  /// Null while the week is still being read, which draws the days and no
  /// sessions.
  final TrainingWeek? week;

  /// The race, when it falls in this week. Its row is the race, whatever the
  /// week holds for that day.
  final RaceDayEntry? raceDay;

  /// The Monday this week begins on, so the dates are real.
  final DateTime weekStart;

  /// The clock, once the plan has started. Null before that: nothing has been
  /// asked for yet, so there is no today and no second column.
  final DateTime? now;

  /// The run log. What was run on a day is every run on that day.
  final List<RunSummary> runs;

  /// A status recorded by hand, for a day the log has nothing on.
  final SessionStatus? Function(int weekday)? statusFor;
  final void Function(int weekday)? onTapDay;
  final UnitSystem unit;

  /// What stands over the table's first two columns. The week's dates when
  /// this is null.
  final String? heading;

  /// Today, when it falls in this week.
  ///
  /// By the date and not by the weekday. A plan that stopped the week before
  /// its race still shows its last week in race week, and matching weekdays
  /// lit a day in it that was a week ago.
  DateTime? get today {
    final DateTime? at = now;
    return at != null && isInWeekOf(weekStart, at) ? at : null;
  }

  static const double _day = 66;
  static const double _plan = 40;
  static const double _ran = 52;

  double _ranOn(int weekday) {
    final DateTime date = addDays(weekStart, weekday - 1);
    return runs
        .where((run) => daysBetweenDates(run.startedAt, date) == 0)
        .fold<double>(0, (sum, run) => sum + run.distanceMeters);
  }

  String _exact(double meters) =>
      Distance.meters(meters).inDisplayUnit(unit).toStringAsFixed(1);

  /// The race's own figure, without the unit the column does not carry.
  String get _raceFigure => raceDay!.distanceLabel(unit).split(' ').first;

  @override
  Widget build(BuildContext context) {
    final bool begun = now != null;
    return RuledTable(
      inset: AppSpacing.screen,
      header: RuledHeader(
        cells: <RuledCell>[
          RuledCell(_columnName(heading ?? weekSpan(weekStart))),
          RuledCell.end(_plan, _columnName('Plan')),
          if (begun) RuledCell.end(_ran, _columnName('Ran')),
        ],
      ),
      rows: <RuledRow>[
        for (int weekday = 1; weekday <= 7; weekday++) _row(weekday),
        if (week != null) _total(),
      ],
    );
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

  static Widget _figure(
    String text, {
    FontWeight weight = FontWeight.w300,
    Color color = AppColors.textPrimary,
  }) => Text(
    text,
    style: AppType.text(16, weight: weight, color: color, tabular: true),
  );

  RuledRow _row(int weekday) {
    final DateTime date = addDays(weekStart, weekday - 1);
    final RaceDayEntry? race = raceDay?.weekday == weekday ? raceDay : null;
    // On race day the row is the race. A session the week still holds for the
    // day, from a plan written before race day was kept clear, is not drawn.
    final PlannedSession? session = race == null
        ? week?.sessionOn(weekday)
        : null;
    final bool isToday = today != null && daysBetweenDates(today!, date) == 0;
    final bool isPast = now != null && daysBetweenDates(now!, date) < 0;
    final bool isRest = session == null && race == null;
    // Strength takes the day but has no distance and no pace, so the row
    // carries the word and nothing else ([SessionKind.strength]).
    final bool isRun = race != null || (session?.kind.isRun ?? false);

    final double ran = now == null ? 0 : _ranOn(weekday);
    final SessionStatus? status = statusFor?.call(weekday);
    // Gone by with nothing on the log and nothing said about it.
    final bool missed =
        isPast && isRun && ran == 0 && status != SessionStatus.completed;

    final String name = race != null
        ? 'Race day'
        : session != null
        ? sessionName(session)
        : week == null
        ? ''
        : 'Rest';
    final String planned = race != null
        ? _raceFigure
        : isRun
        ? prescribedValue(session!.distanceMeters, unit).toStringAsFixed(0)
        : '';
    final String? under = race != null
        ? raceLines(race)
        : isToday && isRun
        ? _howToday(session!)
        : null;

    return RuledRow(
      height: isToday
          ? 62
          : isRest
          ? 40
          : 48,
      highlighted: isToday,
      // The race has no session brief: there is nothing to prescribe.
      onTap: onTapDay == null || race != null || week == null
          ? null
          : () => onTapDay!(weekday),
      semanticsLabel: <String>[
        '${weekdayLongName(weekday)} ${date.day}',
        if (isToday) 'today',
        if (name.isNotEmpty) name,
        if (race != null) race.detail() else ?under,
        if (planned.isNotEmpty) 'planned ${sayDistance(planned, unit)}',
        if (ran > 0)
          'ran ${sayDistance(_exact(ran), unit)}'
        else if (status == SessionStatus.completed)
          'completed'
        else if (status == SessionStatus.skipped)
          'skipped'
        else if (missed)
          'not run',
      ].join(', '),
      cells: <RuledCell>[
        RuledCell.label(
          _day,
          ColumnText(
            Text(
              '${weekdayName(weekday)} ${date.day}',
              style: AppType.text(
                15,
                weight: isToday ? FontWeight.w600 : FontWeight.w500,
                color: isToday ? AppColors.textPrimary : AppColors.textLabel,
                tabular: true,
              ),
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
                  name,
                  style: AppType.text(
                    17,
                    weight: isToday || ran > 0 || race != null
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: isRest || missed
                        ? AppColors.textLabel
                        : AppColors.textPrimary,
                  ),
                ),
                if (under != null) ...<Widget>[
                  const SizedBox(height: 1),
                  Text(
                    under,
                    style: AppType.text(13, color: AppColors.textBody),
                  ),
                ],
              ],
            ),
          ),
        ),
        RuledCell.end(
          _plan,
          _figure(
            planned,
            weight: race != null ? FontWeight.w600 : FontWeight.w300,
            color: ran > 0 || missed
                ? AppColors.textLabel
                : AppColors.textPrimary,
          ),
        ),
        if (now != null)
          RuledCell.end(_ran, _outcome(ran, status, missed: missed)),
      ],
    );
  }

  /// What a day came to: the distance, or a mark where there is none to give.
  Widget _outcome(double ran, SessionStatus? status, {required bool missed}) {
    if (ran > 0) return _figure(_exact(ran), weight: FontWeight.w600);
    return switch (status) {
      SessionStatus.completed => const Icon(
        Icons.check,
        size: 18,
        color: AppColors.textPrimary,
      ),
      // Greyscale, not red: a skipped session is a normal event in a block and
      // not an error.
      SessionStatus.skipped => const Icon(
        Icons.close,
        size: 18,
        color: AppColors.textLabel,
      ),
      _ => _figure(missed ? '–' : '', color: AppColors.textLabel),
    };
  }

  /// Today's session in a line: its reps and their own pace, or how it should
  /// feel. The whole of it is one tap away.
  String _howToday(PlannedSession session) {
    final RepeatStep? reps = repeatIn(session);
    final String cue = effortFor(session.kind).cue;
    if (reps == null) return cue;
    final pace = reps.work.pace;
    return pace == null
        ? '${repeatLabel(reps, unit)}, $cue'
        : '${repeatLabel(reps, unit)} at ${formatPaceRange(pace, unit)} '
              '${unit.paceSuffix}';
  }

  /// The sum of the figures above it, not of what they were rounded from: a
  /// runner who adds up seven rows and gets another number has found a bug.
  ///
  /// In race week it is the training, and says so. With the race in it the
  /// lightest week of the plan came out as one of the heaviest, under a line
  /// saying there is less running in it.
  RuledRow _total() {
    final String name = raceDay == null ? 'Total' : 'Total before the race';
    final Iterable<PlannedSession> counted = week!.runs.where(
      (s) => s.weekday != raceDay?.weekday,
    );
    final double planned = counted.fold<double>(
      0,
      (sum, s) => sum + prescribedValue(s.distanceMeters, unit),
    );
    double ran = 0;
    // A run the week asked for has gone by. Until one has, nothing run is
    // nothing to report; after, an empty total under a day marked as not run
    // reads as a figure that failed to load.
    bool owed = false;
    if (now != null) {
      for (int weekday = 1; weekday <= 7; weekday++) {
        if (weekday == raceDay?.weekday) continue;
        final double on = _ranOn(weekday);
        if (on > 0) ran += double.parse(_exact(on));
        final DateTime date = addDays(weekStart, weekday - 1);
        if (daysBetweenDates(now!, date) < 0 &&
            (week!.sessionOn(weekday)?.kind.isRun ?? false)) {
          owed = true;
        }
      }
    }
    final String plannedFigure = planned.toStringAsFixed(0);
    final String ranFigure = ran > 0
        ? ran.toStringAsFixed(1)
        : owed
        ? '–'
        : '';
    return RuledRow(
      height: 44,
      semanticsLabel:
          '$name, planned ${sayDistance(plannedFigure, unit)}'
          '${ran > 0 ? ', ran ${sayDistance(ranFigure, unit)}' : ''}',
      cells: <RuledCell>[
        RuledCell(
          Text.rich(
            TextSpan(
              text: name,
              children: <InlineSpan>[
                TextSpan(
                  text: ' ${unit.distanceSuffix}',
                  style: AppType.text(14, color: AppColors.textLabel),
                ),
              ],
            ),
            style: AppType.text(16, weight: FontWeight.w600),
          ),
        ),
        RuledCell.end(_plan, _figure(plannedFigure)),
        if (now != null)
          RuledCell.end(
            _ran,
            ran > 0
                ? _figure(ranFigure, weight: FontWeight.w600)
                : _figure(ranFigure, color: AppColors.textLabel),
          ),
      ],
    );
  }
}
