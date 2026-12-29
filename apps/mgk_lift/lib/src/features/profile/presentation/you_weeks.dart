import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../../planning/domain/standing_plan.dart';
import '../../stats/domain/activity_window.dart';
import '../../tracking/domain/session.dart';
import '../../tracking/presentation/today_opening.dart';
import '../../tracking/presentation/today_words.dart';
import 'you_words.dart';

/// Which days were lifted: the last four weeks, or the year behind them.
///
/// Four weeks is what somebody can still do something about, so it is what the
/// tab opens on, in squares large enough to read a weekday off. The year is
/// one press away and comes back the same way.
class YouWeeks extends StatefulWidget {
  const YouWeeks({
    super.key,
    required this.sessions,
    required this.now,
    required this.unit,
    this.plan,
  });

  /// Finished sessions.
  final List<Session> sessions;
  final DateTime now;
  final MassUnit unit;

  /// The plan Today and Plan show, for the days still to train. Null marks
  /// none.
  final StandingPlan? plan;

  @override
  State<YouWeeks> createState() => _YouWeeksState();
}

class _YouWeeksState extends State<YouWeeks> {
  bool _year = false;

  @override
  Widget build(BuildContext context) {
    final byDay = <DateTime, List<Session>>{};
    for (final session in widget.sessions) {
      final at = session.startedAt;
      (byDay[DateTime(at.year, at.month, at.day)] ??= <Session>[]).add(session);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_year)
          YouYear(
            window: ActivityWindow.from(widget.sessions, now: widget.now),
            byDay: byDay,
            now: widget.now,
            unit: widget.unit,
          )
        else
          YouFourWeeks(
            window: ActivityWindow.from(
              widget.sessions,
              now: widget.now,
              weeks: 4,
            ),
            byDay: byDay,
            now: widget.now,
            plan: widget.plan,
          ),
        Center(
          child: QuietAction(
            label: _year ? 'Show 4 weeks' : 'Show the year',
            onPressed: () => setState(() => _year = !_year),
          ),
        ),
      ],
    );
  }
}

const List<String> _months = <String>[
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// `Monday 17 August`.
String _dayName(DateTime day) =>
    '${kWeekdays[day.weekday - 1]} ${day.day} ${_months[day.month - 1]}';

/// Four weeks, a row to each and a column to each weekday, this week last.
///
/// White when a session was logged, ringed today, and quiet otherwise. A day
/// still to come is fainter than a day off: it has not been missed. Two
/// sessions in a day are said as two, so the squares add up to the count over
/// them.
///
/// Today and the days to come are outlined when the plan trains on them, as
/// they are on Today. **A day gone by never is**: it shows what was lifted and
/// nothing about what was meant to be.
class YouFourWeeks extends StatelessWidget {
  const YouFourWeeks({
    super.key,
    required this.window,
    required this.byDay,
    required this.now,
    this.plan,
  });

  final ActivityWindow window;
  final Map<DateTime, List<Session>> byDay;
  final DateTime now;
  final StandingPlan? plan;

  static const double _gap = 6;

  @override
  Widget build(BuildContext context) {
    var count = 0;
    for (final day in window.days) {
      if (!day.isFuture) count += byDay[day.date]?.length ?? 0;
    }

    Widget across(Widget Function(int weekday) cell) => Row(
      children: <Widget>[
        for (var weekday = 0; weekday < 7; weekday++) ...<Widget>[
          if (weekday > 0) const SizedBox(width: _gap),
          Expanded(child: cell(weekday)),
        ],
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        CapLabel(
          // Before the first session there is no count to report.
          byDay.isEmpty
              ? 'Last 4 weeks'
              : 'Last 4 weeks, '
                    '${count == 0 ? 'no sessions' : countOf(count, 'session')}',
        ),
        const SizedBox(height: AppSpacing.md),
        // Not scaled with the phone's text size: seven share one row, and each
        // square says its own day to a reader.
        ExcludeSemantics(
          child: MediaQuery.withNoTextScaling(
            child: across(
              (weekday) => Text(
                kWeekdays[weekday].substring(0, 1),
                textAlign: TextAlign.center,
                style: LiftType.text(
                  13,
                  weight: LiftType.bold,
                  color: AppColors.textLabel,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        for (var week = 0; week < window.weeks; week++)
          Padding(
            padding: const EdgeInsets.only(bottom: _gap),
            child: across((weekday) {
              final day = window.dayAt(week, weekday);
              final isToday = sameDay(day.date, now);
              return _DayBlock(
                day: day,
                sessions: byDay[day.date]?.length ?? 0,
                isToday: isToday,
                planned:
                    !day.isTrained &&
                    (isToday || day.isFuture) &&
                    (plan?.weekdays.contains(day.date.weekday) ?? false),
              );
            }),
          ),
      ],
    );
  }
}

class _DayBlock extends StatelessWidget {
  const _DayBlock({
    required this.day,
    required this.sessions,
    required this.isToday,
    required this.planned,
  });

  final ActivityDay day;
  final int sessions;
  final bool isToday;

  /// Whether the plan trains on this day and it is still to be done.
  final bool planned;

  @override
  Widget build(BuildContext context) {
    final lifted = day.isTrained;
    final fill = Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: lifted
            ? AppColors.textPrimary
            : isToday || planned
            ? null
            : day.isFuture
            ? AppColors.surface.withValues(alpha: 0.45)
            : AppColors.surface,
        border: planned ? Border.all(color: AppColors.choiceEdge) : null,
        borderRadius: BorderRadius.all(Radius.circular(isToday ? 3 : 6)),
      ),
      child: lifted && sessions > 1
          ? FittedBox(
              child: Text(
                '$sessions',
                textScaler: TextScaler.noScaling,
                style: LiftType.text(
                  13,
                  weight: LiftType.heavy,
                  color: AppColors.onPrimary,
                  height: 1,
                ),
              ),
            )
          : null,
    );
    return Semantics(
      container: true,
      label: <String>[
        _dayName(day.date),
        if (isToday) 'today',
        if (sessions > 1)
          '$sessions sessions'
        else if (lifted)
          'lifted'
        else if (planned)
          'planned'
        else if (day.isFuture)
          'still to come'
        else if (isToday)
          'not lifted yet'
        else
          'rest day',
      ].join(', '),
      excludeSemantics: true,
      child: Container(
        height: 22,
        // Today keeps its ring once it is lifted, with the fill inside it.
        padding: isToday ? const EdgeInsets.all(2) : null,
        decoration: isToday
            ? BoxDecoration(
                border: Border.all(color: AppColors.textPrimary, width: 2),
                borderRadius: const BorderRadius.all(Radius.circular(6)),
              )
            : null,
        child: fill,
      ),
    );
  }
}

/// The year, seven rows deep and fifty-two columns wide.
///
/// **Attendance, not amount**, as the suite's own year is: white for a day
/// with a session in it and grey for a day without. The amount is the line
/// under the squares, for the day that is pressed.
class YouYear extends StatefulWidget {
  const YouYear({
    super.key,
    required this.window,
    required this.byDay,
    required this.now,
    required this.unit,
  });

  final ActivityWindow window;
  final Map<DateTime, List<Session>> byDay;
  final DateTime now;
  final MassUnit unit;

  @override
  State<YouYear> createState() => _YouYearState();
}

class _YouYearState extends State<YouYear> {
  final ScrollController _scroll = ScrollController();

  /// The day that was pressed. A square is too small to carry its own words,
  /// so they are said on one line under all of them.
  DateTime? _picked;

  static const double _square = 12;
  static const double _pitch = 15;
  static const double _monthRow = 20;

  /// The room a month's three letters need.
  static const double _monthWidth = 30;

  @override
  void initState() {
    super.initState();
    // Opens on the present: the question asked of it is almost always about
    // the last month.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  double _load(DateTime day) => (widget.byDay[day] ?? const <Session>[]).fold(
    0,
    (sum, s) => sum + s.volumeKg,
  );

  /// What a day held: its load, or that it was trained on when nothing in it
  /// had a weight.
  String _held(DateTime day) {
    if (!widget.byDay.containsKey(day)) return 'rest day';
    final kg = _load(day);
    return kg > 0 ? totalLabel(kg, widget.unit) : 'trained';
  }

  @override
  Widget build(BuildContext context) {
    final window = widget.window;
    var total = 0.0;
    for (final day in window.days) {
      if (day.isTrained) total += _load(day.date);
    }
    final n = window.trainedDays;
    final volume = compactVolume(
      Mass.kilograms(total).inDisplayUnit(widget.unit),
      widget.unit,
    );
    final width = window.weeks * _pitch - (_pitch - _square);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const CapLabel('The year'),
        const SizedBox(height: AppSpacing.xs),
        Text(
          n == 0
              ? 'Every session you log shows up here.'
              : '${countOf(n, 'day')} trained'
                    '${total > 0 ? ', $volume' : ''}.',
          style: LiftType.text(15, color: AppColors.textBody, height: 1.35),
        ),
        const SizedBox(height: AppSpacing.md),
        // Not scaled with the phone's text size: the letters belong to squares
        // of a fixed size, and each square says its own day to a reader.
        MediaQuery.withNoTextScaling(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // Outside the scroll, or it would be a label that leaves.
              ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.only(top: _monthRow),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (var weekday = 0; weekday < 7; weekday++)
                        SizedBox(
                          height: _pitch,
                          width: 20,
                          // Every other one, which is what makes them legible
                          // beside squares this size.
                          child: weekday.isEven && weekday < 6
                              ? Text(
                                  kWeekdays[weekday].substring(0, 1),
                                  style: LiftType.text(
                                    13,
                                    weight: LiftType.bold,
                                    color: AppColors.textLabel,
                                    height: 1,
                                  ),
                                )
                              : null,
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: width,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        ExcludeSemantics(child: _monthNames(width)),
                        for (var weekday = 0; weekday < 7; weekday++)
                          SizedBox(
                            height: _pitch,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                for (var week = 0; week < window.weeks; week++)
                                  Padding(
                                    padding: EdgeInsets.only(
                                      right: week == window.weeks - 1
                                          ? 0
                                          : _pitch - _square,
                                    ),
                                    child: _cell(window.dayAt(week, weekday)),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _foot(),
      ],
    );
  }

  /// Each month over the column it starts in. The last is drawn back from the
  /// edge when it starts too close to it to be read.
  Widget _monthNames(double width) => SizedBox(
    height: _monthRow,
    child: Stack(
      children: <Widget>[
        for (final month in widget.window.monthLabels)
          Positioned(
            left: math.min(month.week * _pitch, width - _monthWidth),
            child: Text(
              month.label,
              softWrap: false,
              style: LiftType.text(
                13,
                weight: LiftType.bold,
                color: AppColors.textLabel,
                height: 1,
              ),
            ),
          ),
      ],
    ),
  );

  Widget _cell(ActivityDay day) {
    final isToday = sameDay(day.date, widget.now);
    final picked = day.date == _picked;
    final ringed = picked || (isToday && !day.isTrained);
    final fill = day.isTrained
        ? AppColors.textPrimary
        : day.isFuture
        ? AppColors.surface.withValues(alpha: 0.45)
        : AppColors.surface;
    final box = Container(
      width: _square,
      height: _square,
      padding: ringed ? const EdgeInsets.all(1.5) : null,
      decoration: BoxDecoration(
        color: ringed ? null : fill,
        border: ringed
            ? Border.all(color: AppColors.textPrimary, width: 1.5)
            : null,
        borderRadius: const BorderRadius.all(Radius.circular(3)),
      ),
      child: ringed && day.isTrained ? ColoredBox(color: fill) : null,
    );
    // A day still to come has nothing to say.
    if (day.isFuture) return ExcludeSemantics(child: box);
    void pick() => setState(() => _picked = picked ? null : day.date);
    return Semantics(
      container: true,
      button: true,
      selected: picked,
      label: <String>[
        _dayName(day.date),
        if (isToday) 'today',
        _held(day.date),
      ].join(', '),
      onTap: pick,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: pick,
        child: box,
      ),
    );
  }

  /// The day that was pressed, or the key while none is.
  Widget _foot() {
    final picked = _picked;
    if (picked != null) {
      return Semantics(
        liveRegion: true,
        child: Text(
          '${shortDate(picked)} ${picked.year}, ${_held(picked)}',
          style: LiftType.text(
            15,
            weight: LiftType.medium,
            color: AppColors.textSoft,
            height: 1.35,
          ),
        ),
      );
    }
    return Wrap(
      spacing: AppSpacing.lg,
      runSpacing: AppSpacing.xs,
      children: <Widget>[
        for (final (fill, word) in const <(Color, String)>[
          (AppColors.textPrimary, 'Trained'),
          (AppColors.surface, 'Rest'),
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: _square,
                height: _square,
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: const BorderRadius.all(Radius.circular(3)),
                ),
              ),
              const SizedBox(width: 6),
              Text(word, style: LiftType.text(14, color: AppColors.textLabel)),
            ],
          ),
      ],
    );
  }
}
