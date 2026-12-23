import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../coaching/domain/coach_off.dart';
import '../../coaching/domain/session_effort.dart';
import '../../coaching/domain/training_plan.dart';
import '../../coaching/presentation/coach_reportable.dart';
import '../../coaching/presentation/session_labels.dart';

/// What the coach says about today's session, in one line.
///
/// The first sentence of the session's own purpose, which is written in the app
/// and needs no network. A line the coach has written for the day takes its
/// place ([TodayCoachLine.written]).
String todayCoachLine(PlannedSession session) {
  final String purpose = effortFor(session.kind).purpose;
  final int end = purpose.indexOf('. ');
  return end < 0 ? purpose : purpose.substring(0, end + 1);
}

/// [todayCoachLine] as the coach's bar. Pressing it opens the Coach tab with a
/// question about the session written and **not sent**: a line that reads like
/// a remark should not spend a request.
class TodayCoachLine extends StatelessWidget {
  const TodayCoachLine({
    super.key,
    required this.session,
    required this.onTap,
    this.written,
    this.isOff = false,
  }) : assert(session != null || written != null, 'nothing to say');

  /// Null on a day with no run, which has only what the coach has written.
  final PlannedSession? session;

  /// What the coach wrote about today, or null while it has not.
  final String? written;

  /// The runner has not agreed to what the coach sends, so the line says so.
  /// Pressing it opens the question, as every way into the coach does.
  final bool isOff;
  final void Function(String question) onTap;

  @override
  Widget build(BuildContext context) {
    final PlannedSession? session = this.session;
    return CoachReportable(
      reply: isOff ? null : written,
      child: CoachBar(
        line: isOff ? CoachOff.line : written ?? todayCoachLine(session!),
        onTap: () => onTap(
          session == null
              ? 'Is there anything I should do today?'
              : 'Tell me more about this '
                    '${kindLabel(session.kind).toLowerCase()}.',
        ),
      ),
    );
  }
}
