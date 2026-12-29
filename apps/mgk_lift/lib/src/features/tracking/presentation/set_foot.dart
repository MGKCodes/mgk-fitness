import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../../onboarding/domain/walkthrough_spot.dart';

/// What is in hand and its two ways out of the way: swapping the lift, and
/// everything else that can be done to it.
///
/// The same row heads the dials and the rest, so neither action moves when a
/// rest starts.
class InHandHeading extends StatelessWidget {
  const InHandHeading({
    super.key,
    required this.label,
    required this.onSwap,
    required this.onMenu,
  });

  final String label;

  /// Null where there is no lift to act on.
  final VoidCallback? onSwap;
  final VoidCallback? onMenu;

  /// `set 2 of 3` goes to the next line in one piece: broken, it left a 3 on
  /// a line of its own.
  static String _kept(String label) {
    final at = label.lastIndexOf(', set ');
    if (at < 0) return label;
    return label.substring(0, at + 2) +
        label.substring(at + 2).replaceAll(' ', '\u00A0');
  }

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      Expanded(
        // Said when it changes, because logging a set moves it on.
        child: Semantics(
          liveRegion: true,
          child: Text(
            _kept(label).toUpperCase(),
            semanticsLabel: label,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: LiftType.cap(color: AppColors.textPrimary),
          ),
        ),
      ),
      if (onSwap != null)
        // Swap, because the machine being taken is the ordinary reason a
        // session goes off plan.
        WalkthroughTarget(
          id: WalkthroughSpot.swap,
          child: AppIconButton(
            icon: Icons.swap_horiz,
            tooltip: 'Swap this out',
            onPressed: onSwap,
            size: 22,
            color: AppColors.textLabel,
            visualDensity: VisualDensity.compact,
          ),
        ),
      if (onMenu != null)
        AppIconButton(
          icon: Icons.more_horiz,
          tooltip: 'More for this lift',
          onPressed: onMenu,
          size: 22,
          color: AppColors.textLabel,
          visualDensity: VisualDensity.compact,
        ),
    ],
  );
}

/// One of a set's two numbers: the figure, pressed to type it, with less and
/// more under it.
class SetDial extends StatelessWidget {
  const SetDial({
    super.key,
    required this.label,
    required this.field,
    required this.onLess,
    required this.onMore,
    required this.lessLabel,
    required this.moreLabel,
    this.steps = true,
  });

  final String label;

  /// The figure: a `SetNumberField`.
  final Widget field;

  final VoidCallback onLess;
  final VoidCallback onMore;

  /// What the two steps are called: `Less weight`, `More weight`.
  final String lessLabel;
  final String moreLabel;

  /// Off while the keyboard is up, where the number is being typed.
  final bool steps;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
    decoration: BoxDecoration(
      border: Border.all(color: AppColors.choiceEdge),
      borderRadius: SlabButton.radius,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ExcludeSemantics(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              label.toUpperCase(),
              style: LiftType.text(
                13,
                weight: LiftType.bold,
                color: AppColors.textLabel,
                spacing: 0.8,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        field,
        if (steps) ...<Widget>[
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              _Step(Icons.remove, label: lessLabel, onPressed: onLess),
              _Step(Icons.add, label: moreLabel, onPressed: onMore),
            ],
          ),
        ],
      ],
    ),
  );
}

class _Step extends StatelessWidget {
  const _Step(this.icon, {required this.label, required this.onPressed});

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  static const BorderRadius _radius = BorderRadius.all(Radius.circular(10));

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    excludeFromSemantics: true,
    child: Semantics(
      button: true,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: PressScale(
        onTap: onPressed,
        focusRadius: _radius,
        child: Container(
          width: 48,
          height: 44,
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: _radius,
          ),
          child: Icon(icon, size: 20, color: AppColors.textPrimary),
        ),
      ),
    ),
  );
}

/// The set in hand: what it is, the lines about it, and its two numbers.
class SetFoot extends StatelessWidget {
  const SetFoot({
    super.key,
    required this.heading,
    required this.lines,
    this.weight,
    this.reps,
    this.typing = false,
  });

  final Widget heading;

  /// Last time, and why the lift opened at this weight. Not while typing: the
  /// keyboard has their room.
  final List<String> lines;

  /// The two dials. Null for a lift with no sets yet.
  final Widget? weight;
  final Widget? reps;

  final bool typing;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      heading,
      if (!typing)
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(
              line,
              style: LiftType.text(15, color: AppColors.textQuiet, height: 1.3),
            ),
          ),
      if (weight != null && reps != null)
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 12),
          child: Row(
            children: <Widget>[
              Expanded(child: weight!),
              const SizedBox(width: 10),
              Expanded(child: reps!),
            ],
          ),
        )
      else
        const SizedBox(height: 12),
    ],
  );
}

/// A new best, said when the set that was one is logged (R7).
class BestNotice extends StatelessWidget {
  const BestNotice({super.key, required this.headline, this.detail});

  final String headline;

  /// Left out where large text and a short phone have no room for it.
  final String? detail;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    container: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(headline, style: LiftType.text(17, weight: LiftType.heavy)),
        if (detail case final detail?)
          Text(
            detail,
            style: LiftType.text(15, color: AppColors.textQuiet, height: 1.3),
          ),
      ],
    ),
  );
}
