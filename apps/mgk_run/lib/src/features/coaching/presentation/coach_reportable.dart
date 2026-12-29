import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../data/supabase_coach_reports.dart';
import '../domain/coach_report.dart';
import 'coach_report_sheet.dart';

/// The way to report anything a model wrote, wherever it is read: a long press,
/// and for a screen reader the same press with its hint and an action by name.
///
/// Used by the conversation's replies, the check-in, the review of a run and the
/// lines on Today and Plan, so that it is one thing to learn.
class LongPressToReport extends StatelessWidget {
  const LongPressToReport({
    super.key,
    required this.onReport,
    required this.child,
  });

  /// Not "this reply": a review of a run and a line on a screen answer
  /// nothing the runner asked.
  static const String label = 'Report this';

  /// The one place a runner is told, before the coach first writes to them.
  /// A long press is found by nobody who has not been.
  static const String how =
      'Press and hold anything your coach writes to\u00A0report\u00A0it.';

  final VoidCallback onReport;
  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      onLongPressHint: label,
      customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
        const CustomSemanticsAction(label: label): onReport,
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: onReport,
        child: child,
      ),
    ),
  );
}

/// Under what was reported, once it has been.
class ReportedNote extends StatelessWidget {
  const ReportedNote({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Text(
      "Reported. Thanks, we'll take a look.",
      style: AppType.text(14, color: AppColors.textLabel, line: 20),
    ),
  );
}

/// [child], which the coach wrote as [reply], with the way to report
/// it. With no [reply] the app wrote it, and there is nothing to report.
///
/// What is sent is what the conversation sends: the words, the reason, and a
/// note if they write one.
class CoachReportable extends StatefulWidget {
  const CoachReportable({
    super.key,
    required this.reply,
    required this.child,
    this.reporter = const SupabaseCoachReports(),
  });

  final String? reply;
  final CoachReporter reporter;
  final Widget child;

  @override
  State<CoachReportable> createState() => _CoachReportableState();
}

class _CoachReportableState extends State<CoachReportable> {
  /// The words that were reported, so that others are not marked as them.
  String? _reported;

  Future<void> _report(String reply) async {
    final sent = await reportCoachReply(
      context,
      reply: reply,
      reporter: widget.reporter,
    );
    if (sent && mounted) setState(() => _reported = reply);
  }

  @override
  Widget build(BuildContext context) {
    final reply = widget.reply;
    if (reply == null) return widget.child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        LongPressToReport(
          onReport: () => unawaited(_report(reply)),
          child: widget.child,
        ),
        if (_reported == reply) const ReportedNote(),
      ],
    );
  }
}
