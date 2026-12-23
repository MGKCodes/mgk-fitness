import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../coaching/domain/prescribed_distance.dart';
import '../../coaching/domain/training_history.dart';
import '../../coaching/domain/training_plan.dart';
import '../../coaching/domain/week_progress.dart';
import '../../coaching/presentation/session_labels.dart';

/// The week in one line: a letter, a mark and a distance for each day.
///
/// The same strip with and without a plan. With one, a day still to come shows
/// what it asks for. Without one there is nothing to come, so it shows the
/// runs and leaves the rest of the week as dashes.
///
/// **The mark is a shape before it is a shade.** A filled dot is a run, a bar
/// is today, a ring is still to come, a dash is a day with nothing on it. A
/// planned day that went by is a dim dot with no figure: said, and not
/// underlined.
class HomeWeekStrip extends StatelessWidget {
  const HomeWeekStrip({
    super.key,
    required this.today,
    required this.unit,
    this.week,
    this.outcomes = const <int, DayOutcome>{},
    this.runDays = const <RunDay>[],
    this.ranMeters = const <int, double>{},
    this.onOpenPlan,
  });

  /// `DateTime.monday`..`sunday`.
  final int today;
  final UnitSystem unit;

  /// This week's sessions, when a plan has started.
  final TrainingWeek? week;
  final Map<int, DayOutcome> outcomes;

  /// Monday to Sunday off the log. Fewer than seven reads as still to come.
  final List<RunDay> runDays;

  /// What was run on each weekday, for the days that have a run.
  final Map<int, double> ranMeters;

  /// Opens the Plan tab. Only wired when there is a plan to open onto.
  final VoidCallback? onOpenPlan;

  @override
  Widget build(BuildContext context) {
    final Widget strip = Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (int day = 1; day <= 7; day++) Expanded(child: _day(day)),
        ],
      ),
    );
    if (week == null || onOpenPlan == null) return strip;
    return MergeSemantics(
      child: Semantics(
        button: true,
        hint: 'Opens your plan',
        child: PressScale(
          haptic: false,
          scale: 0.99,
          onTap: onOpenPlan,
          child: ColoredBox(color: Colors.transparent, child: strip),
        ),
      ),
    );
  }

  Widget _day(int day) {
    final PlannedSession? session = week?.sessionOn(day);
    final bool isToday = day == today;
    final bool ran =
        (ranMeters[day] ?? 0) > 0 ||
        outcomes[day] == DayOutcome.done ||
        (day <= runDays.length && runDays[day - 1] == RunDay.ran);
    final bool gone =
        outcomes[day] == DayOutcome.missed ||
        outcomes[day] == DayOutcome.skipped;

    final _Mark mark = ran
        ? _Mark.ran
        : isToday
        ? _Mark.today
        : session == null
        ? _Mark.nothing
        : gone
        ? _Mark.gone
        : _Mark.ahead;

    final double planned = session?.distanceMeters ?? 0;
    final String figure = switch (mark) {
      _Mark.ran =>
        ranMeters[day] == null
            ? ''
            : Distance.meters(
                ranMeters[day]!,
              ).inDisplayUnit(unit).toStringAsFixed(1),
      _Mark.today || _Mark.ahead when planned > 0 => prescribedValue(
        planned,
        unit,
      ).toStringAsFixed(0),
      _ => '',
    };

    final Color color = ran || isToday
        ? AppColors.textPrimary
        : AppColors.textLabel;

    return Semantics(
      label: _say(day, session, mark, figure),
      excludeSemantics: true,
      child: Column(
        children: <Widget>[
          Text(
            weekdayName(day).substring(0, 1),
            style: AppType.text(
              13,
              weight: isToday ? FontWeight.w700 : FontWeight.w500,
              color: color,
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(height: 10, child: Center(child: _drawn(mark))),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              figure.isEmpty ? ' ' : figure,
              style: AppType.text(
                13,
                weight: FontWeight.w600,
                color: color,
                tabular: true,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _say(int day, PlannedSession? session, _Mark mark, String figure) {
    final String measure = figure.isEmpty
        ? ''
        : ', $figure ${unit.distanceSuffix}';
    final String what = session == null
        ? 'nothing planned'
        : sessionName(session);
    return '${weekdayLongName(day)}${day == today ? ', today' : ''}, '
        '${switch (mark) {
          _Mark.ran => 'ran$measure',
          _Mark.gone => '$what, not run',
          _Mark.nothing => week == null ? 'no run' : 'nothing planned',
          _Mark.today when week == null => 'no run yet',
          _Mark.today || _Mark.ahead => '$what$measure',
        }}';
  }

  static Widget _drawn(_Mark mark) => switch (mark) {
    _Mark.ran => const _Dot(color: AppColors.textPrimary),
    _Mark.gone => const _Dot(color: AppColors.textTertiary),
    _Mark.ahead => Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.textLabel, width: 1.5),
      ),
    ),
    _Mark.today => Container(
      width: 22,
      height: 3,
      decoration: BoxDecoration(
        color: AppColors.textPrimary,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
    ),
    _Mark.nothing => Container(
      width: 8,
      height: 1.5,
      color: AppColors.textTertiary,
    ),
  };
}

enum _Mark { ran, today, ahead, gone, nothing }

class _Dot extends StatelessWidget {
  const _Dot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}
