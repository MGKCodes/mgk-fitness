import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../domain/pace_model.dart';
import '../domain/prescribed_distance.dart';
import '../domain/session_effort.dart';
import '../domain/training_plan.dart';

/// A session's steps as a ruled table: what to do, how, and how much of it.
///
/// **The one drawing of a session's steps.** Today and Plan both use it, so a
/// session cannot read one way on one screen and another on the next.
///
/// It decides four things the steps themselves do not say:
///
/// - **One pace range to a step, its own.** Never the session's wider zone as
///   well. An easy warm-up or cool-down says "easy", because a range there is
///   a target nobody should be chasing.
/// - **A time trial says to warm up first**, since its steps have no warm-up
///   in them.
/// - **A session that is one step has one figure**, the whole number its
///   headline says ([formatPrescribed]), and not the step's own.
/// - **A jog is a time.** The ground it covers is only an estimate
///   ([SingleStep.estimatedMeters]), so its total is given in minutes.
///
/// A session with no steps draws nothing: rest, strength, and a day already
/// run before sessions had steps.
class SessionStepsTable extends StatelessWidget {
  const SessionStepsTable({
    super.key,
    required this.session,
    required this.unit,
    this.inset = 0,
    this.current,
  });

  final PlannedSession session;
  final UnitSystem unit;

  /// The step being run, on the running screen: its row is the highlighted
  /// one. One of [session]'s own steps, or a repeat's work or recovery. Null
  /// everywhere else, and once the steps are done.
  final SingleStep? current;

  /// The margin at each side. See [RuledTable.inset].
  final double inset;

  @override
  Widget build(BuildContext context) {
    final List<SessionStep> steps = session.steps;
    if (steps.isEmpty) return const SizedBox.shrink();
    // Past this the three columns do not fit side by side, so how a step is
    // run goes under its name.
    final bool stacked = MediaQuery.textScalerOf(context).scale(16) > 16 * 1.3;

    return RuledTable(
      inset: inset,
      rows: <RuledRow>[
        if (_needsOwnWarmUp(steps))
          RuledRow(
            height: _rowHeight,
            cells: <RuledCell>[
              RuledCell(
                Text(
                  'Warm up first. It is not part of the '
                  '${formatPrescribed(session.distanceMeters, unit)}.',
                  style: AppType.text(15, color: AppColors.textQuiet),
                ),
              ),
            ],
          ),
        for (final SessionStep step in steps)
          ...switch (step) {
            SingleStep() => <RuledRow>[
              _single(step, stacked, isWholeSession: steps.length == 1),
            ],
            RepeatStep() => <RuledRow>[
              _row(
                label: repeatLabel(step, unit),
                how: _paceOrEffort(step.work),
                amount: formatRepeatTotal(step, unit),
                said:
                    '${step.count} times ${_repLength(step.work, unit)}, '
                    '${_sayPace(step.work)}, '
                    '${formatRepeatTotal(step, unit)} in all',
                main: true,
                now: identical(step.work, current),
                stacked: stacked,
              ),
              _row(
                // After each, not between: the last rep has its jog too.
                label: 'Jog after each',
                how: _repLength(step.recovery, unit),
                amount: step.recovery.duration == null
                    ? _repsCome(step.count, step.recovery, unit)
                    : _formatTime(step.recovery.duration! * step.count),
                now: identical(step.recovery, current),
                stacked: stacked,
              ),
            ],
          },
      ],
    );
  }

  static const double _rowHeight = 36;
  static const double _amountMax = 96;

  static bool _needsOwnWarmUp(List<SessionStep> steps) =>
      steps.length == 1 &&
      switch (steps.single) {
        SingleStep(:final effort) => effort == SessionKind.timeTrial,
        RepeatStep() => false,
      };

  RuledRow _single(
    SingleStep step,
    bool stacked, {
    required bool isWholeSession,
  }) {
    final String label = switch (step.role) {
      StepRole.warmUp => 'Warm up',
      StepRole.coolDown => 'Cool down',
      StepRole.recovery => 'Jog',
      StepRole.work => 'Main block',
      StepRole.steady => 'The whole run',
    };
    final bool easyEnd =
        step.role == StepRole.warmUp || step.role == StepRole.coolDown;
    final String amount = step.duration != null
        ? _formatTime(step.duration!)
        : isWholeSession
        ? formatPrescribed(session.distanceMeters, unit)
        : formatStepDistance(step.distanceMeters!, unit);
    return _row(
      label: label,
      how: easyEnd ? _effortWord(step) : _paceOrEffort(step),
      amount: amount,
      said: easyEnd ? null : '$label, ${_sayPace(step)}, $amount',
      main: !easyEnd,
      now: identical(step, current),
      stacked: stacked,
    );
  }

  RuledRow _row({
    required String label,
    required String how,
    required String amount,
    required bool stacked,
    String? said,
    bool main = false,
    bool now = false,
  }) {
    final Widget name = Text(
      label,
      style: AppType.text(16, weight: main ? FontWeight.w600 : FontWeight.w400),
    );
    final Widget manner = Text(
      how,
      style: AppType.text(
        15,
        color: main ? AppColors.textPrimary : AppColors.textQuiet,
        tabular: true,
      ),
    );
    return RuledRow(
      height: _rowHeight,
      highlighted: now,
      semanticsLabel: said ?? '$label, $how, $amount',
      cells: <RuledCell>[
        if (stacked)
          RuledCell(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[name, manner],
              ),
            ),
          )
        else ...<RuledCell>[RuledCell.label(128, name), RuledCell(manner)],
        // As wide as the figure, up to a ceiling, so large text shrinks the
        // figure and not the words beside it.
        RuledCell.fit(
          Container(
            constraints: const BoxConstraints(maxWidth: _amountMax),
            padding: const EdgeInsets.only(left: AppSpacing.sm),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                amount,
                style: AppType.text(17, weight: FontWeight.w300, tabular: true),
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _paceOrEffort(SingleStep step) {
    final PaceBand? pace = step.pace;
    return pace == null
        ? _effortWord(step)
        : '${formatPaceRange(pace, unit)} ${unit.paceSuffix}';
  }

  /// The range with its unit in words.
  String _sayPace(SingleStep step) => step.pace == null
      ? _effortWord(step)
      : '${formatPaceRange(step.pace!, unit)} a '
            '${unit.isMetric ? 'kilometre' : 'mile'}';

  static String _effortWord(SingleStep step) =>
      effortFor(step.effort).label.toLowerCase();
}

/// The repeat in [session], or null when it has none: what a session of reps
/// is known by.
RepeatStep? repeatIn(PlannedSession session) =>
    session.steps.whereType<RepeatStep>().firstOrNull;

/// "4 × 1 km", "4 × 0.62 mi".
String repeatLabel(RepeatStep step, UnitSystem unit) =>
    '${step.count} \u00D7 ${_repLength(step.work, unit)}';

/// How far the reps of [step] come to: "4 km", "2.5 mi".
String formatRepeatTotal(RepeatStep step, UnitSystem unit) =>
    _repsCome(step.count, step.work, unit);

/// One rep. In miles it keeps two decimals, because 1 km is 0.62 of a mile and
/// four of "0.6" are not the 2.5 beside them.
String _repLength(SingleStep rep, UnitSystem unit) {
  if (rep.duration != null) return _formatTime(rep.duration!);
  if (unit.isMetric) return formatStepDistance(rep.distanceMeters!, unit);
  return '${_figure(_shownMiles(rep), 2)} ${unit.distanceSuffix}';
}

/// [count] of [rep]. In miles it is worked out from the length the runner is
/// shown, so the two always agree, and a quarter-mile rep keeps the quarters.
String _repsCome(int count, SingleStep rep, UnitSystem unit) {
  if (unit.isMetric || rep.duration != null) {
    return formatStepDistance(count * rep.countedMeters, unit);
  }
  final double each = _shownMiles(rep);
  return '${_figure(count * each, each < 0.3 ? 2 : 1)} ${unit.distanceSuffix}';
}

/// A rep's length in miles as it is printed, to two decimals.
double _shownMiles(SingleStep rep) =>
    (Distance.meters(rep.distanceMeters!).miles * 100).round() / 100;

/// [value] to [decimals], without the zeros at the end.
String _figure(double value, int decimals) =>
    value.toStringAsFixed(decimals).replaceFirst(RegExp(r'\.?0+$'), '');

/// "4:45 to 4:55", fastest first and with no unit.
String formatPaceRange(PaceBand band, UnitSystem unit) {
  String bare(Pace pace) => pace.format(unit).split(' ').first;
  final String fast = bare(band.fast);
  final String slow = bare(band.slow);
  return fast == slow ? fast : '$fast to $slow';
}

/// How far a step is, no more exactly than somebody would say it.
///
/// Not [formatPrescribed], which rounds to a whole unit: a 400 m rep would be
/// "1 km". In miles a short rep keeps a second decimal, so 400 m is 0.25 mi
/// and not 0.2.
String formatStepDistance(double meters, UnitSystem unit) {
  if (unit.isMetric && meters < 1000) return '${meters.round()} m';
  final Distance distance = Distance.meters(meters);
  final double value = unit.isMetric ? distance.kilometers : distance.miles;
  final String figure = value.toStringAsFixed(value < 0.3 ? 2 : 1);
  final String trimmed = figure.endsWith('.0')
      ? figure.substring(0, figure.length - 2)
      : figure;
  return '$trimmed ${unit.distanceSuffix}';
}

/// "90 seconds", "2 min", "7 min 30".
String _formatTime(Duration time) {
  if (time.inSeconds < 120) return '${time.inSeconds} seconds';
  final int seconds = time.inSeconds % 60;
  final String minutes = '${time.inMinutes} min';
  return seconds == 0 ? minutes : '$minutes $seconds';
}
