import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../../tracking/domain/progression.dart';
import '../../tracking/domain/template_movement.dart';
import '../../tracking/presentation/today_lines.dart';
import '../../tracking/presentation/today_opening.dart';
import '../../tracking/presentation/today_words.dart';
import '../domain/standing_plan.dart';
import '../domain/week_of_workouts.dart';

/// The chosen day, under the week: its lifts as a sheet, and what can be done
/// with it.
///
/// **Nothing starts here** (R8). Today's session starts from Today, and any
/// other day can be put there.
class PlanDay extends StatelessWidget {
  const PlanDay({
    super.key,
    required this.weekday,
    required this.day,
    required this.slots,
    required this.opens,
    required this.massUnit,
    required this.isToday,
    required this.todayIs,
    required this.todayDone,
    required this.movedDay,
    required this.onSwap,
    required this.onGoToTrack,
    required this.onDoToday,
    required this.onEdit,
  });

  final int weekday;

  /// The session planned, or null for a rest day.
  final String? day;
  final List<MovementSlot> slots;

  /// What the session opens with, as Today shows it. Empty when not known.
  final List<OpeningLift> opens;

  final MassUnit massUnit;

  /// Whether this is today's row of the week.
  final bool isToday;

  /// The session that is today's, by the calendar or brought forward.
  final String? todayIs;

  /// Whether [todayIs] was done today.
  final bool todayDone;

  final String? movedDay;

  final void Function(MovementSlot)? onSwap;
  final VoidCallback? onGoToTrack;
  final ValueChanged<String>? onDoToday;

  /// Opens this day's workout to be edited. Null hides it.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final day = this.day;
    final weekdayName = kWeekdays[weekday - 1];
    final says = _says;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        CapLabel(isToday ? '$weekdayName, today' : weekdayName),
        const SizedBox(height: 2),
        Text(
          day ?? 'Rest',
          style: LiftType.text(
            26,
            weight: LiftType.heavy,
            spacing: -0.5,
            height: 1.15,
          ),
        ),
        if (says != null) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Text(
            says,
            style: LiftType.text(15, color: AppColors.textBody, height: 1.35),
          ),
        ],
        if (slots.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          SetSheet(
            lines: _lines(),
            endHeader: massUnit.suffix,
            endWidth: 84,
            nameLines: 3,
          ),
        ],
        for (final slot in slots)
          if (slot.hasStalled) _stale(slot),
        ..._actions(),
      ],
    );
  }

  bool get _isMovedHere => day != null && day == movedDay && !isToday;

  /// What the day has to say for itself, or null for nothing.
  String? get _says {
    final todays = todayIs;
    if (isToday) {
      if (todays == null) {
        // A rest day is an answer: nothing is owed and nothing is behind.
        return 'Nothing scheduled, and nothing owed. Log something anyway if '
            'you feel like it.';
      }
      if (todayDone) return '$todays is done for today.';
      return movedDay != null && movedDay != day
          ? '$todays is on Today, brought forward.'
          : '$todays is on Today, ready to start.';
    }
    if (day == null) return 'No session on this day.';
    return _isMovedHere ? 'On Today.' : null;
  }

  List<Widget> _actions() {
    final day = this.day;
    final go = onGoToTrack;
    final bring = onDoToday;
    final edit = onEdit;
    return <Widget>[
      if (go != null && ((isToday && todayIs != null) || _isMovedHere))
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.lg),
          child: SlabButton(label: 'Go to Today', compact: true, onPressed: go),
        )
      else if (bring != null && day != null && !isToday && !_isMovedHere)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.lg),
          child: SlabButton(
            label: 'Do it today',
            compact: true,
            onPressed: () => bring(day),
          ),
        ),
      if (edit != null && day != null) ...<Widget>[
        const SizedBox(height: AppSpacing.xs),
        QuietAction(label: 'Edit $day', onPressed: edit),
      ],
    ];
  }

  /// A lift that has gone stale, and the way out of it. Only here: a swap
  /// offered beside every lift made a rare correction the loudest thing on
  /// the screen, and one beside the lift that needs it is a recommendation.
  Widget _stale(MovementSlot slot) {
    final swap = onSwap;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            <String>[
              '${slot.movement} has not moved in ${slot.sessionsAtSameTop} '
                  'sessions.',
              // What the replacement has to do.
              if (slot.role != unknownRole) 'Its role here: ${slot.role}.',
            ].join(' '),
            style: LiftType.text(15, color: AppColors.textBody, height: 1.35),
          ),
          if (swap != null)
            QuietAction(
              label: 'Swap ${slot.movement}',
              onPressed: () => swap(slot),
            ),
        ],
      ),
    );
  }

  List<SheetLine> _lines() {
    // The openings are read from the same workout as the slots, in the same
    // order. Were they ever not, the plan's own sets are shown and no weight
    // is put beside the wrong lift.
    final matched =
        opens.length == slots.length &&
        <int>[
          for (var i = 0; i < slots.length; i++) i,
        ].every((i) => opens[i].movement == slots[i].movement);
    final opening = matched
        ? openingLines(opens, massUnit)
        : const <SheetLine>[];
    return <SheetLine>[
      for (final (i, slot) in slots.indexed)
        _line(
          slot,
          matched ? opening[i] : null,
          matched ? opens[i].next.call : ProgressionCall.first,
        ),
    ];
  }

  SheetLine _line(MovementSlot slot, SheetLine? opening, ProgressionCall call) {
    final (String?, String?) last;
    if (slot.hasHistory) {
      final top = Mass.kilograms(slot.lastTopKg!);
      last = (
        // Held together, so a narrow column breaks after the word.
        'last ${weightOf(top.displayValue(massUnit))}\u00a0×\u00a0'
            '${slot.lastTopReps}',
        'last time ${top.label(massUnit)} × ${slot.lastTopReps}',
      );
    } else if (call == ProgressionCall.first) {
      last = ('first time', 'first time');
    } else {
      // Done before, with no weight on it.
      last = (null, null);
    }
    final reps = slot.reps > 0 ? ' of ${slot.reps}' : '';
    return SheetLine(
      name: slot.movement,
      squares:
          opening?.squares ??
          List<SheetSquare>.filled(
            slot.sets,
            SheetSquare(
              slot.reps > 0 ? '${slot.reps}' : '',
              SquareState.planned,
            ),
          ),
      end: opening?.end ?? '',
      strong: opening?.strong ?? false,
      mark: opening?.mark,
      under: slot.hasStalled ? 'gone stale' : last.$1,
      semanticsLabel: <String>[
        opening?.semanticsLabel ??
            '${slot.movement}, ${countOf(slot.sets, 'set')}$reps',
        ?last.$2,
        if (slot.hasStalled) 'gone stale',
      ].join(', '),
    );
  }
}
