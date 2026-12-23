import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../domain/prescribed_distance.dart';
import '../domain/session_status.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import 'column_text.dart';
import 'plan_words.dart';
import 'session_labels.dart';

/// A week as seven days, Monday to Sunday, with today picked out.
///
/// A list of sessions says what to do; a calendar says where you are in the
/// week: what is gone, what is rest, what is coming.
///
/// **Each day carries two facts: the date, and how far.** The figure has its
/// unit, because "7" under "20" is two numbers and no information. What kind
/// of session it is does not fit in a seventh of a phone, and is what the week
/// itself is for.
///
/// Ruled off from the week above it, with no pane of its own. Today is the one
/// day that is filled.
class WeekCalendar extends StatelessWidget {
  const WeekCalendar({
    super.key,
    required this.week,
    required this.weekStart,
    this.today,
    this.statusFor,
    this.onTapDay,
    this.title,
    this.subtitle,
    this.dimmed = false,
    this.unit = UnitSystem.metric,
    this.raceWeekday,
  });

  /// The weekday the race falls on, when it is in this week. Its cell says so
  /// instead of drawing whatever the week holds for the day.
  final int? raceWeekday;

  final TrainingWeek week;

  /// The Monday this week begins on, so day numbers are real dates.
  final DateTime weekStart;

  /// Today, when it falls inside this week. Null when looking at another week:
  /// nothing should read as "now" in a week that is not now.
  final DateTime? today;

  /// The recorded status of a given weekday, if any.
  final SessionStatus? Function(int weekday)? statusFor;

  /// Receives the weekday tapped (1=Mon..7=Sun).
  final void Function(int weekday)? onTapDay;

  /// "This week, 11 to 17 January".
  final String? title;

  /// The line under it: the week's planned distance.
  final String? subtitle;

  /// Weeks past the planning horizon, set a step back so they read as
  /// provisional without being hidden.
  final bool dimmed;

  final UnitSystem unit;

  /// A seventh of the narrowest phone is under a finger's width inside the
  /// screen's margin, so the days reach past it.
  static const double _margin = 6;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: AppColors.hairline)),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(_margin, 14, _margin, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screen - _margin,
                0,
                AppSpacing.screen - _margin,
                AppSpacing.sm,
              ),
              child: MergeSemantics(
                child: Semantics(
                  header: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title!,
                        style: AppType.text(
                          17,
                          weight: FontWeight.w600,
                          color: dimmed
                              ? AppColors.textBody
                              : AppColors.textPrimary,
                        ),
                      ),
                      if (subtitle != null) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: AppType.text(14, color: AppColors.textLabel),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (int weekday = 1; weekday <= 7; weekday++)
                Expanded(
                  child: _Day(
                    date: addDays(weekStart, weekday - 1),
                    session: weekday == raceWeekday
                        ? null
                        : week.sessionOn(weekday),
                    isRace: weekday == raceWeekday,
                    marked: statusFor != null,
                    status: statusFor?.call(weekday),
                    isToday: today != null && today!.weekday == weekday,
                    dimmed: dimmed,
                    unit: unit,
                    onTap: onTapDay == null ? null : () => onTapDay!(weekday),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _Day extends StatelessWidget {
  const _Day({
    required this.date,
    required this.session,
    required this.isRace,
    required this.marked,
    required this.status,
    required this.isToday,
    required this.dimmed,
    required this.unit,
    this.onTap,
  });

  final DateTime date;
  final PlannedSession? session;
  final bool isRace;

  /// Whether this week keeps a line for what became of each day.
  final bool marked;
  final SessionStatus? status;
  final bool isToday;
  final bool dimmed;
  final UnitSystem unit;
  final VoidCallback? onTap;

  /// "8 km", "Race", or null for a day with nothing on it.
  String? get _figure {
    if (isRace) return 'Race';
    final PlannedSession? run = session;
    if (run == null) return null;
    // Three letters, because "Strength" does not fit a seventh of a phone at a
    // size anyone can read. A screen reader is given the whole word.
    if (run.kind.isSupport) return 'Gym';
    return formatPrescribed(run.distanceMeters, unit);
  }

  @override
  Widget build(BuildContext context) {
    final String? figure = _figure;
    final Color ink = isToday || isRace
        ? AppColors.textPrimary
        : dimmed || figure == null || status == SessionStatus.skipped
        ? AppColors.textLabel
        : AppColors.textPrimary;

    final Widget cell = Container(
      constraints: const BoxConstraints(minHeight: RuledRow.minTarget),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: isToday
          ? const BoxDecoration(
              color: AppColors.rowHighlight,
              borderRadius: AppRadius.chipAll,
            )
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _line(
            weekdayName(date.weekday).substring(0, 1),
            AppType.text(
              13,
              weight: isToday ? FontWeight.w600 : FontWeight.w400,
              color: isToday ? AppColors.textPrimary : AppColors.textLabel,
            ),
          ),
          const SizedBox(height: 3),
          _line(
            '${date.day}',
            AppType.text(
              17,
              weight: isToday ? FontWeight.w600 : FontWeight.w300,
              color: ink,
              tabular: true,
            ),
          ),
          const SizedBox(height: 5),
          if (figure == null)
            // As tall as a figure, so the days stand on one line.
            Stack(
              alignment: Alignment.center,
              children: <Widget>[
                _line(' ', AppType.text(13)),
                Container(width: 8, height: 1.5, color: AppColors.textLabel),
              ],
            )
          else
            _line(
              figure,
              AppType.text(
                13,
                weight: isToday || isRace ? FontWeight.w700 : FontWeight.w500,
                color: ink,
                tabular: true,
              ),
            ),
          if (marked)
            SizedBox(
              height: 18,
              // Guarded on the session, not just the status: a status for a
              // day with no session would otherwise draw a tick on a rest day.
              child: switch (session == null ? null : status) {
                SessionStatus.completed => const Icon(
                  Icons.check,
                  size: 16,
                  color: AppColors.textPrimary,
                ),
                // Greyscale: a skipped session is a normal event in a block
                // and not an error.
                SessionStatus.skipped => const Icon(
                  Icons.close,
                  size: 16,
                  color: AppColors.textLabel,
                ),
                _ => null,
              },
            ),
        ],
      ),
    );

    return Semantics(
      // The visual is deliberately terse; the label is not.
      label: _said(),
      button: onTap != null ? true : null,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // Rest days too: a dead cell in the middle of a live row is a worse
        // affordance than a live one that shows a rest day.
        onTap: onTap,
        child: ColumnText(cell),
      ),
    );
  }

  /// One line, whole at any text size: it shrinks into the day's width and is
  /// never cut.
  static Widget _line(String text, TextStyle style) => Padding(
    // So that two days' figures never touch.
    padding: const EdgeInsets.symmetric(horizontal: 1.5),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, softWrap: false, style: style),
    ),
  );

  String _said() {
    final PlannedSession? run = session;
    return <String>[
      '${weekdayLongName(date.weekday)} ${date.day}',
      if (isRace)
        'race day'
      else if (run == null)
        'rest day'
      else ...<String>[
        sessionName(run),
        if (run.kind.isRun)
          sayDistance(
            prescribedValue(run.distanceMeters, unit).toStringAsFixed(0),
            unit,
          ),
      ],
      if (isToday) 'today',
      if (status == SessionStatus.completed) 'completed',
      if (status == SessionStatus.skipped) 'skipped',
    ].join(', ');
  }
}
