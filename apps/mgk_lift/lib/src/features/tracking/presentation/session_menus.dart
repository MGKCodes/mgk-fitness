import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../domain/session.dart';
import 'menu_sheet.dart';
import 'session_lines.dart';

/// What was chosen from one of the session's menus.
sealed class SessionChoice {
  const SessionChoice();
}

/// What kind of set the set in hand is.
class ChooseType extends SessionChoice {
  const ChooseType(this.type);
  final SetType type;
}

enum LiftAction { addSet, removeSet, swap, replace, stats, removeLift }

class ChooseAction extends SessionChoice {
  const ChooseAction(this.action);
  final LiftAction action;
}

/// Everything that can be done to the lift in hand and to its set, one press
/// from the dials.
///
/// [about] is the line under the lift's name: what it works and how it is
/// loaded, or that the lifter typed it in themselves. [lastTime] is under it,
/// because the smallest screen has no room to say it over the dials.
Future<SessionChoice?> showLiftMenu(
  BuildContext context, {
  required SetSpot spot,
  required String about,
  required String? lastTime,
  required bool canAsk,
}) {
  final (:lift, :set) = spot;
  final full = !lift.canAddSet;
  return showLiftSheet<SessionChoice>(
    context: context,
    builder: (sheet) => MenuSheet(
      title: lift.name,
      subtitle: lastTime == null ? about : '$about\n$lastTime',
      children: <Widget>[
        if (set != null) ...<Widget>[
          _TypeOfSet(lift: lift, set: set),
          const SizedBox(height: AppSpacing.sm),
        ],
        _Item(
          Icons.add,
          lift.sets.isEmpty ? 'Add first set' : 'Add a set',
          detail: full
              ? '${SessionLimits.setsPerMovement} sets is the most one lift '
                    'holds.'
              : null,
          choice: full ? null : LiftAction.addSet,
          enabled: !full,
        ),
        if (set != null)
          _Item(
            Icons.remove,
            'Remove ${setName(lift, set)}',
            choice: LiftAction.removeSet,
            danger: true,
          ),
        if (canAsk)
          const _Item(
            Icons.chat_bubble_outline,
            'Swap with the coach',
            choice: LiftAction.swap,
          ),
        const _Item(
          Icons.swap_horiz,
          'Replace with another lift',
          choice: LiftAction.replace,
        ),
        const _Item(
          Icons.show_chart,
          'How this lift is going',
          choice: LiftAction.stats,
        ),
        _Item(
          Icons.delete_outline,
          'Remove ${lift.name}',
          choice: LiftAction.removeLift,
          danger: true,
        ),
      ],
    ),
  );
}

/// The set's own menu, from holding its square.
Future<SessionChoice?> showSetMenu(
  BuildContext context, {
  required SessionExercise lift,
  required SessionSet set,
}) => showLiftSheet<SessionChoice>(
  context: context,
  builder: (sheet) => MenuSheet(
    title: '${lift.name}, ${setName(lift, set)}',
    children: <Widget>[
      _TypeOfSet(lift: lift, set: set),
      const SizedBox(height: AppSpacing.sm),
      _Item(
        Icons.delete_outline,
        'Remove ${setName(lift, set)}',
        choice: LiftAction.removeSet,
        danger: true,
      ),
    ],
  ),
);

/// What the session adds up to so far, and the way to throw it away.
///
/// True when the lifter pressed Discard. It is in here, and not beside Finish,
/// because it is the one thing on the screen that cannot be undone.
Future<bool?> showSessionMenu(
  BuildContext context, {
  required Session session,
  required MassUnit unit,
  required bool editing,
}) {
  final lifts = session.exercises.length;
  final sets = session.completedSets;
  return showLiftSheet<bool>(
    context: context,
    builder: (sheet) => MenuSheet(
      title: session.name,
      subtitle: <String>[
        '$sets ${sets == 1 ? 'set' : 'sets'} logged',
        '$lifts ${lifts == 1 ? 'lift' : 'lifts'}',
        if (session.volumeKg > 0)
          '${Mass.kilograms(session.volumeKg).label(unit)} lifted',
      ].join(', '),
      children: <Widget>[
        if (lifts >= SessionLimits.movements)
          Text(
            '${SessionLimits.movements} lifts is the most one session holds.',
            style: LiftType.text(15, color: AppColors.textQuiet),
          ),
        if (editing)
          Text(
            'To delete it, go back to its page.',
            style: LiftType.text(15, color: AppColors.textQuiet),
          )
        else
          MenuRow(
            Icons.delete_outline,
            'Discard session',
            danger: true,
            onTap: () => Navigator.of(sheet).pop(true),
          ),
      ],
    ),
  );
}

class _TypeOfSet extends StatelessWidget {
  const _TypeOfSet({required this.lift, required this.set});

  final SessionExercise lift;
  final SessionSet set;

  static const List<(SetType, String)> _kinds = <(SetType, String)>[
    (SetType.working, 'Working'),
    (SetType.warmup, 'Warm-up'),
    (SetType.dropSet, 'Drop set'),
    (SetType.failure, 'To failure'),
  ];

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.sm,
    children: <Widget>[
      for (final (type, label) in _kinds)
        ChoiceTag(
          label: label,
          selected: type == set.setType,
          onTap: () =>
              Navigator.of(context).pop<SessionChoice>(ChooseType(type)),
        ),
    ],
  );
}

class _Item extends StatelessWidget {
  const _Item(
    this.icon,
    this.label, {
    required this.choice,
    this.detail,
    this.enabled = true,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final String? detail;
  final LiftAction? choice;
  final bool enabled;
  final bool danger;

  @override
  Widget build(BuildContext context) => MenuRow(
    icon,
    label,
    detail: detail,
    danger: danger,
    onTap: !enabled || choice == null
        ? null
        : () => Navigator.of(context).pop<SessionChoice>(ChooseAction(choice!)),
  );
}
