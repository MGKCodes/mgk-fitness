import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../domain/coach.dart';
import 'coach_screen.dart';

/// The coach, as a sheet over a session.
///
/// The conversation lives on the Coach tab (decision 0013). A screen pushed
/// over the shell covers the tabs, so from inside a session the coach still
/// comes up as this: something you pull up, say a thing to, and drop, with
/// the session under it.
///
/// The same conversation as the tab's, on the same ground. It was the suite's
/// frosted photograph until Lift had a look of its own (decision 0012): the
/// coach's words are set on the ground now, and glass is not one.
class CoachSheet extends StatelessWidget {
  const CoachSheet({
    super.key,
    required this.coach,
    this.transcript,
    this.opener,
    this.ask,
    this.massUnit = MassUnit.kilograms,
  });

  final CoachService coach;
  final CoachTranscript? transcript;
  final String? opener;

  /// A question to send as the sheet opens. See [CoachScreen.ask].
  final String? ask;

  /// Passed through to the asked-for values, which are offered in the system
  /// the lifter already uses everywhere else.
  final MassUnit massUnit;

  static Future<void> show(
    BuildContext context, {
    required CoachService coach,
    CoachTranscript? transcript,
    String? opener,
    String? ask,
  }) => showCoachSheet<void>(
    context,
    builder: (_) => CoachSheet(
      coach: coach,
      transcript: transcript,
      opener: opener,
      ask: ask,
    ),
  );

  /// The share of the screen it opens at: tall enough for a conversation,
  /// short enough that the session behind it stays in sight.
  static const double _share = 0.88;

  static const BorderRadius _radius = BorderRadius.vertical(
    top: Radius.circular(AppRadius.sheet),
  );

  @override
  Widget build(BuildContext context) => Padding(
    // Above the keyboard, keeping its share of what the keyboard leaves.
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: FractionallySizedBox(
      heightFactor: _share,
      alignment: Alignment.bottomCenter,
      child: DecoratedBox(
        // The session behind is on this ground too, so the sheet has an edge.
        position: DecorationPosition.foreground,
        decoration: const BoxDecoration(
          borderRadius: _radius,
          border: Border(top: BorderSide(color: AppColors.choiceEdge)),
        ),
        child: ClipRRect(
          borderRadius: _radius,
          child: ColoredBox(
            color: AppColors.ground,
            child: CoachScreen(
              coach: coach,
              transcript: transcript,
              opener: opener,
              ask: ask,
              massUnit: massUnit,
            ),
          ),
        ),
      ),
    ),
  );
}
