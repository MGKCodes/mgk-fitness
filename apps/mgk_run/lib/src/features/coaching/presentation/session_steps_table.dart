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
/// It decides three things the steps themselves do not say:
///
/// - **One pace range to a step, its own.** Never the session's wider zone as
///   well. An easy warm-up or cool-down says "easy", because a range there is
///   a target nobody should be chasing.
/// - **A time trial says to warm up first**, since its steps have no warm-up
///   in them.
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
  });

  final PlannedSession session;
  final UnitSystem unit;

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
            SingleStep() => <RuledRow>[_single(step, stacked)],
            RepeatStep() => <RuledRow>[
              _row(
                label: repeatLabel(step, unit),
                how: _paceOrEffort(step.work),
                amount: formatStepDistance(
                  step.count * step.work.countedMeters,
                  unit,
                ),
                said:
                    '${step.count} times ${_amount(step.work)}, '
                    '${_sayPace(step.work)}, '
                    '${formatStepDistance(step.count * step.work.countedMeters, unit)}'
                    ' in all',
                main: true,
                stacked: stacked,
              ),
              _row(
                // After each, not between: the last rep has its jog too.
                label: 'Jog after each',
                how: _amount(step.recovery),
                amount: step.recovery.duration == null
                    ? formatStepDistance(
                        step.count * step.recovery.countedMeters,
                        unit,
                      )
                    : _formatTime(step.recovery.duration! * step.count),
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

  RuledRow _single(SingleStep step, bool stacked) {
    final String label = switch (step.role) {
      StepRole.warmUp => 'Warm up',
      StepRole.coolDown => 'Cool down',
      StepRole.recovery => 'Jog',
      StepRole.work => 'Main block',
      StepRole.steady => 'The whole run',
    };
    final bool easyEnd =
        step.role == StepRole.warmUp || step.role == StepRole.coolDown;
    return _row(
      label: label,
      how: easyEnd ? _effortWord(step) : _paceOrEffort(step),
      amount: _amount(step),
      said: easyEnd ? null : '$label, ${_sayPace(step)}, ${_amount(step)}',
      main: !easyEnd,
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

  String _amount(SingleStep step) => step.duration == null
      ? formatStepDistance(step.distanceMeters!, unit)
      : _formatTime(step.duration!);

  String _paceOrEffort(SingleStep step) {
    final PaceBand? pace = step.pace;
    return pace == null ? _effortWord(step) : formatPaceRange(pace, unit);
  }

  /// The range with its unit, which the drawn row leaves out.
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

/// "4 × 1 km".
String repeatLabel(RepeatStep step, UnitSystem unit) =>
    '${step.count} \u00D7 ${step.work.duration == null ? formatStepDistance(step.work.distanceMeters!, unit) : _formatTime(step.work.duration!)}';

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
