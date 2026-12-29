import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../../coaching/presentation/coach_conversation.dart';
import '../../tracking/data/exercise_lookup.dart';
import '../../tracking/domain/session.dart';
import '../../tracking/presentation/exercise_thumb.dart';
import '../domain/coach_planner.dart';
import '../domain/swap_validator.dart';
import '../domain/planned_movement.dart';
import 'ask_coach_sheet.dart';

/// "I don't like barbell bench press, can we swap it out."
///
/// Opens from a movement in the live session, or from a lift in the plan that
/// has gone stale, asks the coach, and shows what it suggests. **Nothing changes until the lifter taps one** — the coach proposes,
/// and a coach that rewrote the session somebody was halfway through would be
/// worse than one that could not help at all.
///
/// The reply is always shown, even with no options behind it. "Honestly, skip
/// it today" is a complete answer, and so is a reply whose suggestions were all
/// discarded by the validator.
class SwapSheet extends StatefulWidget {
  const SwapSheet({
    super.key,
    required this.planner,
    required this.session,
    required this.movement,
    required this.log,
    this.fromPlan = false,
    this.unit = MassUnit.kilograms,
    this.validator = const SwapValidator(),
  });

  final CoachPlanner planner;

  /// The session as it stands. Sent to the coach because it is not a record
  /// yet — the device owns it until it is finished. From the plan it is the
  /// day's lifts, with none of them done.
  final Session session;

  /// Whether this was opened from Plan, with no session under way. The coach
  /// is told, so it does not answer as if the lifter were between sets.
  final bool fromPlan;

  /// The movement they want rid of.
  final String movement;

  /// Their finished sessions, so a suggested movement's target can be derived
  /// from what they have actually lifted.
  final List<Session> log;

  final MassUnit unit;
  final SwapValidator validator;

  /// Returns the chosen replacement, or null if they backed out.
  static Future<PlannedMovement?> show(
    BuildContext context, {
    required CoachPlanner planner,
    required Session session,
    required String movement,
    required List<Session> log,
    bool fromPlan = false,
    MassUnit unit = MassUnit.kilograms,
  }) => AskCoachSheet.show<PlannedMovement>(
    context,
    builder: (_) => SwapSheet(
      planner: planner,
      session: session,
      movement: movement,
      log: log,
      fromPlan: fromPlan,
      unit: unit,
    ),
  );

  @override
  State<SwapSheet> createState() => _SwapSheetState();
}

class _SwapSheetState extends State<SwapSheet> {
  SwapVerdict? _verdict;
  PlanFailure? _failure;
  bool _waiting = false;

  /// For the drawings: the coach only offers what the catalogue has.
  late final ExerciseLookup _lookup = ExerciseLookup();

  @override
  void initState() {
    super.initState();
    // Asked straight away with no reason given: most of the time there is not
    // one worth typing, and making somebody explain themselves before they can
    // change an exercise is friction for its own sake. The field stays, for
    // when the reason matters ("shoulder hurts").
    _ask('');
  }

  Future<void> _ask(String reason) async {
    setState(() {
      _waiting = true;
      _failure = null;
    });
    try {
      final proposal = await widget.planner.swap(
        message: reason.trim().isEmpty
            ? 'I want to swap out ${widget.movement}.'
            : 'I want to swap out ${widget.movement}. ${reason.trim()}',
        session: widget.session,
        fromPlan: widget.fromPlan,
      );
      if (!mounted) return;
      setState(() {
        _verdict = widget.validator.checkSwap(proposal, log: widget.log);
        _waiting = false;
      });
    } on PlanException catch (e) {
      if (!mounted) return;
      setState(() {
        _failure = e.failure;
        _waiting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final verdict = _verdict;
    return AskCoachSheet(
      // Names its subject: you are told what you are changing rather than
      // asked to remember.
      title: 'Instead of ${widget.movement}',
      hint: 'Why? (optional)',
      busy: _waiting,
      onAsk: _ask,
      children: <Widget>[
        if (_waiting)
          const ConversationWait(words: 'Asking your coach…')
        else if (_failure case final failure?)
          ConversationFailure(message: failure.message)
        else if (verdict != null) ...<Widget>[
          // Always shown, whatever happened to the options.
          ConversationTurn(text: verdict.reply, fromCoach: true),
          for (final (i, option) in verdict.options.indexed)
            _OptionRow(
              name: option.name,
              drawing: _lookup.find(option.name)?.startImage,
              does: _inWords(option),
              why: i < verdict.why.length ? verdict.why[i] : '',
              // Tapping an option IS the confirmation here, which is why this
              // sheet passes no footer.
              onTap: () => Navigator.of(context).pop(option),
            ),
          if (verdict.hasOptions)
            const SizedBox(
              height: 1,
              child: ColoredBox(color: AppColors.hairline),
            ),
        ],
      ],
    );
  }

  /// `3 sets of 8 at 57.5 kg`.
  String _inWords(PlannedMovement option) => option
      .render(widget.unit)
      .replaceAll(' × ', option.sets == 1 ? ' set of ' : ' sets of ')
      .replaceAll(' @ ', ' at ');
}

/// A lift offered in place of the old one: its drawing, what it would be done
/// at, and why.
class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.name,
    required this.drawing,
    required this.does,
    required this.why,
    required this.onTap,
  });

  final String name;
  final String? drawing;
  final String does;

  /// The coach's reason, or empty.
  final String why;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: <String>[name, does, if (why.isNotEmpty) why].join(', '),
    onTap: onTap,
    excludeSemantics: true,
    child: PressScale(
      haptic: false,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(
          // Clear, not absent: the whole row takes the press.
          color: Colors.transparent,
          border: Border(top: BorderSide(color: AppColors.hairline)),
        ),
        child: Row(
          children: <Widget>[
            ExerciseThumb(asset: drawing, size: 44),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    name,
                    style: LiftType.text(
                      16,
                      weight: LiftType.semi,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    does,
                    style: LiftType.text(
                      15,
                      weight: LiftType.medium,
                      color: AppColors.textSoft,
                      height: 1.3,
                    ),
                  ),
                  if (why.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      why,
                      style: LiftType.text(
                        14,
                        color: AppColors.textLabel,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            const Icon(
              Icons.add_circle_outline,
              size: 24,
              color: AppColors.textLabel,
            ),
          ],
        ),
      ),
    ),
  );
}
