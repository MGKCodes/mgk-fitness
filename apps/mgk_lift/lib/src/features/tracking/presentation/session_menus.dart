import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../domain/session.dart';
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
  return showGlassSheet<SessionChoice>(
    context: context,
    builder: (sheet) => _Menu(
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
}) => showGlassSheet<SessionChoice>(
  context: context,
  builder: (sheet) => _Menu(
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
  return showGlassSheet<bool>(
    context: context,
    builder: (sheet) => _Menu(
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
          _Row(
            Icons.delete_outline,
            'Discard session',
            danger: true,
            onTap: () => Navigator.of(sheet).pop(true),
          ),
      ],
    ),
  );
}

class _Menu extends StatelessWidget {
  const _Menu({required this.title, required this.children, this.subtitle});

  final String title;
  final String? subtitle;
  final List<Widget> children;

  // As tall as its rows and scrollable below that: a cap overflowed it on a
  // short screen.
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.md,
        AppSpacing.screen,
        AppSpacing.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SheetHandle(),
          Text(title, style: LiftType.text(20, weight: LiftType.heavy)),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                subtitle!,
                style: LiftType.text(15, color: AppColors.textQuiet),
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          ...children,
        ],
      ),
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
  Widget build(BuildContext context) => ChoicePills(
    labels: <String>[for (final (_, label) in _kinds) label],
    selectedIndex: _kinds.indexWhere((k) => k.$1 == set.setType),
    onSelected: (i) =>
        Navigator.of(context).pop<SessionChoice>(ChooseType(_kinds[i].$1)),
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
  Widget build(BuildContext context) => _Row(
    icon,
    label,
    detail: detail,
    danger: danger,
    onTap: !enabled || choice == null
        ? null
        : () => Navigator.of(context).pop<SessionChoice>(ChooseAction(choice!)),
  );
}

class _Row extends StatelessWidget {
  const _Row(
    this.icon,
    this.label, {
    required this.onTap,
    this.detail,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final String? detail;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.danger : AppColors.textPrimary;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minTileHeight: 50,
      enabled: onTap != null,
      leading: Icon(icon, color: onTap == null ? null : color, size: 22),
      title: Text(
        label,
        style: LiftType.text(
          16,
          weight: LiftType.medium,
          color: onTap == null ? AppColors.textLabel : color,
        ),
      ),
      subtitle: detail == null
          ? null
          : Text(detail!, style: LiftType.text(14, color: AppColors.textLabel)),
      onTap: onTap,
    );
  }
}
