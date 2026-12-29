import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../data/adaptation_service.dart';
import '../data/coach_errors.dart';
import '../domain/prescribed_distance.dart';
import '../domain/runner_profile.dart';
import '../domain/training_plan.dart';
import '../domain/week_adaptation.dart';
import 'session_labels.dart';

/// Adjust a week from a natural-language request. The runner describes what to
/// change, the coach proposes a revised week (already validated), and the diff
/// is shown for approval. Pops with the revised [TrainingWeek] on apply, or null
/// on discard — the model proposes, the runner disposes.
class WeekAdjustSheet extends StatefulWidget {
  const WeekAdjustSheet({
    super.key,
    required this.adaptation,
    required this.week,
    required this.slot,
    required this.profile,
    this.initialRequest,
    this.unit = UnitSystem.metric,
  });

  final AdaptationService adaptation;
  final TrainingWeek week;
  final SkeletonWeek slot;
  final RunnerProfile profile;

  /// A request the runner has already made — in the chat, where they said "my
  /// calf is sore, can we move today's run" rather than opening this sheet. The
  /// sheet then opens already asking, so the request travels through the same
  /// propose → validate → diff → approve path as one typed in here. The chat
  /// hands the words over; it never changes the plan itself (CLAUDE.md rule 2).
  final String? initialRequest;

  final UnitSystem unit;

  /// Raises it with nothing written in the box, and answers the week the
  /// runner approved, or null when they backed out. Saving it is the caller's.
  static Future<TrainingWeek?> show(
    BuildContext context, {
    required AdaptationService adaptation,
    required TrainingWeek week,
    required SkeletonWeek slot,
    required RunnerProfile profile,
    UnitSystem unit = UnitSystem.metric,
  }) => showModalBottomSheet<TrainingWeek>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => WeekAdjustSheet(
      adaptation: adaptation,
      week: week,
      slot: slot,
      profile: profile,
      unit: unit,
    ),
  );

  @override
  State<WeekAdjustSheet> createState() => _WeekAdjustSheetState();
}

class _WeekAdjustSheetState extends State<WeekAdjustSheet> {
  final _input = TextEditingController();
  bool _busy = false;

  /// Why the last request failed, ready to show. A hit allowance and a request
  /// the coach couldn't work with need different words — "try rephrasing" is
  /// useless advice when the real problem is that you're out of requests.
  String? _failure;
  AdaptationProposal? _proposal;

  @override
  void initState() {
    super.initState();
    final request = widget.initialRequest?.trim();
    if (request == null || request.isEmpty) return;
    _input.text = request;
    // After the first frame: `_ask` sets state, and the sheet has not been laid
    // out yet. The request is left in the field so the runner can see — and
    // edit — what the coach is about to be asked on their behalf.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_ask());
    });
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    final request = _input.text.trim();
    if (request.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _failure = null;
      _proposal = null;
    });

    AdaptationProposal? proposal;
    String? failure;
    try {
      proposal = await widget.adaptation.propose(
        week: widget.week,
        slot: widget.slot,
        profile: widget.profile,
        request: request,
      );
      if (proposal == null) {
        failure = "The coach couldn't adjust that. Try rephrasing.";
      }
    } on AdaptationRefused catch (e) {
      // A week the validator would not stand behind. It knows why, and the
      // reason is usually a fact about the runner's own week rather than the
      // wording of the request, so telling them to rephrase would be wrong.
      // One of the reasons has a dash in it, and is written where the chat
      // saves it from.
      failure = e.message.replaceFirst(' — say which.', '. Say which.');
    } on CoachLimitException catch (e) {
      // The runner's allowance, not a bad request — rephrasing won't help.
      failure = e.message;
    } on CoachConsentRequiredException catch (e) {
      // Taken back since this opened, or refused by the account. The next way
      // into the coach asks the question.
      failure = e.message;
    }

    if (!mounted) return;
    setState(() {
      _busy = false;
      _proposal = proposal;
      _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AdaptationProposal? proposal = _proposal;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.md,
        AppSpacing.screen,
        AppSpacing.screen +
            math.max(
              MediaQuery.viewInsetsOf(context).bottom,
              MediaQuery.paddingOf(context).bottom,
            ),
      ),
      // The handle is this sheet's only way out. Its "Back" resets the
      // proposal and is not a dismiss, and it appears in one state of three.
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SheetHandle(bottomSpacing: AppSpacing.lg),
          Semantics(
            container: true,
            header: true,
            child: Text(
              'Adjust this week',
              style: AppType.text(19, weight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (proposal == null) ..._askView() else ..._reviewView(proposal),
        ],
      ),
    );
  }

  List<Widget> _askView() => <Widget>[
    TextField(
      controller: _input,
      enabled: !_busy,
      minLines: 1,
      maxLines: 3,
      // Not when the request arrived from the chat: the coach is already
      // working on it, and a keyboard over the answer helps nobody.
      autofocus: widget.initialRequest == null,
      textInputAction: TextInputAction.send,
      onSubmitted: (_) => _ask(),
      style: AppType.text(16),
      decoration: InputDecoration(
        hintText: 'What needs to change? e.g. can’t run Tuesday',
        hintStyle: AppType.text(16, color: AppColors.textLabel),
        hintMaxLines: 2,
        fillColor: AppColors.fieldVeil,
      ),
    ),
    if (_failure != null)
      Padding(
        padding: const EdgeInsets.only(top: AppSpacing.md),
        child: Semantics(
          liveRegion: true,
          child: Text(_failure!, style: AppType.text(15, line: 22)),
        ),
      ),
    const SizedBox(height: AppSpacing.lg),
    PillButton(label: 'Ask the coach', busy: _busy, onPressed: _ask),
  ];

  List<Widget> _reviewView(AdaptationProposal proposal) => <Widget>[
    Text('Here’s what I’d change:', style: AppType.body),
    const SizedBox(height: AppSpacing.md),
    RuledTable(
      rows: <RuledRow>[
        for (final SessionChange change in proposal.changes)
          _changeRow(change, widget.unit),
        // What the days above come to. A day made shorter and another made
        // longer say nothing on their own about whether the week got lighter,
        // which is what somebody tired or sore asked for.
        _totalRow(widget.week, proposal.week, widget.unit),
      ],
    ),
    const SizedBox(height: 18),
    PillButton(
      label: 'Apply',
      onPressed: () => Navigator.of(context).pop(proposal.week),
    ),
    const SizedBox(height: 10),
    PillButton(
      // Not "Back": it goes to the question, not out of the sheet.
      label: 'Ask again',
      kind: PillButtonKind.quietOnPhoto,
      size: PillButtonSize.compact,
      onPressed: () => setState(() => _proposal = null),
    ),
  ];
}

/// The week's running before and after, as the rows above are written.
RuledRow _totalRow(TrainingWeek before, TrainingWeek after, UnitSystem unit) {
  // The sum of the figures as they are shown, not of what they were rounded
  // from, so the rows above add up to it.
  String far(TrainingWeek week) {
    final double sum = week.runs.fold<double>(
      0,
      (sum, s) => sum + prescribedValue(s.distanceMeters, unit),
    );
    return '${sum.toStringAsFixed(0)} ${unit.distanceSuffix}';
  }

  final String was = far(before);
  final String now = far(after);
  final bool same = was == now;
  return RuledRow(
    semanticsLabel: same
        ? 'The week stays at $was'
        : 'The week, now $was, instead $now',
    cells: <RuledCell>[
      RuledCell.label(
        48,
        Text(
          'Week',
          style: AppType.text(
            15,
            weight: FontWeight.w500,
            color: AppColors.textLabel,
          ),
        ),
      ),
      RuledCell(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text.rich(
            TextSpan(
              children: <TextSpan>[
                if (same)
                  TextSpan(
                    text: 'Stays at $was',
                    style: AppType.text(16, weight: FontWeight.w600),
                  )
                else ...<TextSpan>[
                  TextSpan(text: was),
                  const TextSpan(text: '  →  '),
                  TextSpan(
                    text: now,
                    style: AppType.text(16, weight: FontWeight.w600),
                  ),
                ],
              ],
              style: AppType.text(16, color: AppColors.textBody),
            ),
          ),
        ),
      ),
    ],
  );
}

RuledRow _changeRow(SessionChange change, UnitSystem unit) {
  String label(PlannedSession? s) => s == null
      ? 'Rest'
      : '${kindLabel(s.kind)} ${formatPrescribed(s.distanceMeters, unit)}';
  return RuledRow(
    semanticsLabel:
        '${weekdayLongName(change.weekday)}, now ${label(change.before)}, '
        'instead ${label(change.after)}',
    cells: <RuledCell>[
      RuledCell.label(
        48,
        Text(
          weekdayName(change.weekday),
          style: AppType.text(
            15,
            weight: FontWeight.w500,
            color: AppColors.textLabel,
          ),
        ),
      ),
      RuledCell(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text.rich(
            TextSpan(
              children: <TextSpan>[
                TextSpan(text: label(change.before)),
                const TextSpan(text: '  →  '),
                TextSpan(
                  text: label(change.after),
                  style: AppType.text(16, weight: FontWeight.w600),
                ),
              ],
              style: AppType.text(16, color: AppColors.textBody),
            ),
          ),
        ),
      ),
    ],
  );
}
