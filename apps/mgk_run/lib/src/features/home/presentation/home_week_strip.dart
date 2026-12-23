import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../coaching/domain/prescribed_distance.dart';
import '../../coaching/domain/race_day.dart';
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
///
/// **Race day is a flag, before, on and after the day.** A plan gives it no
/// session, because the race is not a training run, so without its own mark it
/// read as a day with nothing on it.
class HomeWeekStrip extends StatelessWidget {
  const HomeWeekStrip({
    super.key,
    required this.today,
    required this.unit,
    this.week,
    this.race,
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

  /// The race, when it falls in this week.
  final RaceOutlook? race;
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
          focusInset: const EdgeInsets.symmetric(horizontal: -10, vertical: -5),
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

    final bool isRace = race?.date.weekday == day;

    final _Mark mark = isRace
        ? (ran || day >= today ? _Mark.race : _Mark.raceGone)
        : ran
        ? _Mark.ran
        : isToday
        ? _Mark.today
        : session == null
        ? _Mark.nothing
        : gone
        ? _Mark.gone
        : _Mark.ahead;

    final double planned = session?.distanceMeters ?? 0;
    String exact(double? meters) => meters == null
        ? ''
        : Distance.meters(meters).inDisplayUnit(unit).toStringAsFixed(1);
    final String figure = switch (mark) {
      _Mark.ran => exact(ranMeters[day]),
      // To a decimal, as the day's own headline gives it.
      _Mark.race => exact(ran ? ranMeters[day] : race!.distanceMeters),
      _Mark.today || _Mark.ahead when planned > 0 => prescribedValue(
        planned,
        unit,
      ).toStringAsFixed(0),
      _ => '',
    };

    final Color color = ran || isToday || mark == _Mark.race
        ? AppColors.textPrimary
        : AppColors.textLabel;

    return Semantics(
      label: _say(day, session, mark, figure, ran: ran),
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

  String _say(
    int day,
    PlannedSession? session,
    _Mark mark,
    String figure, {
    required bool ran,
  }) {
    final String measure = figure.isEmpty
        ? ''
        : ', $figure ${unit.distanceSuffix}';
    final String distance = figure.isEmpty
        ? ''
        : ' $figure ${unit.distanceSuffix}';
    final String what = session == null
        ? 'nothing planned'
        : sessionName(session);
    return '${weekdayLongName(day)}${day == today ? ', today' : ''}, '
        '${switch (mark) {
          _Mark.ran => 'ran$measure',
          _Mark.race => 'race day${ran ? ', ran' : ','}$distance',
          _Mark.raceGone => 'race day',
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
    _Mark.race => const _Flag(color: AppColors.textPrimary),
    _Mark.raceGone => const _Flag(color: AppColors.textLabel),
    _Mark.nothing => Container(
      width: 8,
      height: 1.5,
      color: AppColors.textTertiary,
    ),
  };
}

enum _Mark { ran, today, ahead, gone, race, raceGone, nothing }

/// Taller than the other marks, standing on the line they are centred on.
class _Flag extends StatelessWidget {
  const _Flag({required this.color});

  final Color color;

  static const double _size = 16;

  @override
  Widget build(BuildContext context) => OverflowBox(
    maxHeight: _size,
    maxWidth: _size,
    child: Icon(Icons.flag, size: _size, color: color),
  );
}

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
