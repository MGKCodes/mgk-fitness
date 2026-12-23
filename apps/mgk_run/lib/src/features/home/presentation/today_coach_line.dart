import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../coaching/domain/session_effort.dart';
import '../../coaching/domain/training_plan.dart';
import '../../coaching/presentation/session_labels.dart';

/// What the coach says about today's session, in one line.
///
/// **The one place the words come from.** For now they are the first sentence
/// of the session's own purpose, which is written in the app and needs no
/// network. A line the coach has written for the day replaces the return value
/// here and nothing about the layout.
String todayCoachLine(PlannedSession session) {
  final String purpose = effortFor(session.kind).purpose;
  final int end = purpose.indexOf('. ');
  return end < 0 ? purpose : purpose.substring(0, end + 1);
}

/// [todayCoachLine] as the coach's bar. Pressing it opens the Coach tab with a
/// question about the session written and **not sent**: a line that reads like
/// a remark should not spend a request.
class TodayCoachLine extends StatelessWidget {
  const TodayCoachLine({super.key, required this.session, required this.onTap});

  final PlannedSession session;
  final void Function(String question) onTap;

  @override
  Widget build(BuildContext context) => CoachBar(
    line: todayCoachLine(session),
    onTap: () => onTap(
      'Tell me more about this ${kindLabel(session.kind).toLowerCase()}.',
    ),
  );
}
