/// What stands in the coach's conversation beside the words: the card a
/// proposal is answered on, and the line that says which day this was.
library;

import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../domain/goal_draft.dart';
import '../domain/plan_shape.dart';
import '../domain/prescribed_distance.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import '../domain/week_adaptation.dart';
import '../../history/domain/run_draft.dart';
import 'chat_entry.dart';
import 'session_labels.dart';

/// A change to the runner's week, offered **inside the conversation**.
///
/// This was a modal sheet. A runner who asked for a change in a sentence had to
/// leave the conversation to agree to it, in a different visual language, and
/// the transcript kept no record of what they agreed — so next week, when they
/// wondered why Sunday moved, there was nothing to look at.
///
/// **What is inside it is already valid.** The model produced a sentence and an
/// intent; the adaptation service turned that into a revision and the validator
/// accepted it. The runner is approving a change, not approving model output.
class ProposalCard extends StatelessWidget {
  const ProposalCard({
    super.key,
    required this.proposal,
    this.unit = UnitSystem.metric,
    this.onApply,
    this.onDecline,
  });

  final CoachProposal proposal;
  final UnitSystem unit;
  final VoidCallback? onApply;
  final VoidCallback? onDecline;

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: AppMotion.base,
    curve: AppMotion.entrance,
    alignment: Alignment.topLeft,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Exhaustive: adding a kind of proposal will not compile until it has
        // a way to be shown, which is the point of sealing the type.
        switch (proposal) {
          final ChatProposal p => _WeekChange(proposal: p, unit: unit),
          RunProposal(:final draft, :final isEdit) => _Sentence(
            header: isEdit ? 'Change it to' : null,
            text: _describeRun(draft, unit),
          ),
          GoalProposal(:final draft, :final supersedes) => _Sentence(
            text: _describeTarget(draft, unit),
            // The cost, said before they tap rather than discovered after.
            // Every other proposal here adds or amends a row; this one throws
            // a block away, and showing only the new race would be hiding the
            // half of the decision they cannot reconstruct.
            note: supersedes != null && supersedes > 0
                ? 'This replaces your current plan, including '
                      '$supersedes ${supersedes == 1 ? 'week' : 'weeks'} '
                      'already worked through.'
                : null,
          ),
        },
        const SizedBox(height: 18),
        switch (proposal.state) {
          ProposalState.pending => _Actions(
            labels: _labels,
            onApply: onApply,
            onDecline: onDecline,
          ),
          ProposalState.applied => _Outcome(
            icon: Icons.check,
            text: switch (proposal) {
              ChatProposal() => 'Applied. Your week is updated.',
              RunProposal(:final isEdit) =>
                isEdit ? 'Run updated' : 'Added to your runs',
              GoalProposal(:final shape) =>
                shape == PlanShape.rhythm
                    ? 'Plan cleared. No goal set.'
                    : 'Plan rebuilt around your new goal',
            },
          ),
          ProposalState.declined => _Outcome(
            icon: Icons.close,
            text: switch (proposal) {
              ChatProposal() => 'Left as it was',
              RunProposal(:final isEdit) =>
                isEdit ? 'Left as it was' : 'Not added',
              GoalProposal() => 'Left as it was',
            },
          ),
          ProposalState.failed => _Actions(
            labels: _labels,
            onApply: onApply,
            onDecline: onDecline,
            note: "That didn't save.",
          ),
        },
      ],
    ),
  );

  /// What the two answers are called. "Keep 16" where one run's distance is all
  /// that is being decided, so the button says what they would be keeping.
  ({String yes, String no}) get _labels {
    switch (proposal) {
      case ChatProposal(:final changes):
        final only = changes.length == 1 ? changes.single : null;
        final before = only?.before;
        final after = only?.after;
        final figure =
            before != null && after != null && before.kind == after.kind
            ? prescribedValue(before.distanceMeters, unit).toStringAsFixed(0)
            : null;
        return (
          yes: 'Change it',
          no: figure == null || figure == '0' ? 'Keep' : 'Keep $figure',
        );
      case RunProposal(:final isEdit):
        // A run they did is not a change to keep out of. It is added or not.
        return isEdit
            ? (yes: 'Change it', no: 'Keep')
            : (yes: 'Add it', no: 'Not this time');
      case GoalProposal():
        return (yes: 'Change it', no: 'Keep');
    }
  }
}

/// A change to the week as a ruled table: what is planned now, and what it
/// would be instead, with the week's total under it.
///
/// One change is headed by its day. Several are headed "This week" and each row
/// carries its own day.
class _WeekChange extends StatelessWidget {
  const _WeekChange({required this.proposal, required this.unit});

  final ChatProposal proposal;
  final UnitSystem unit;

  static const double _now = 60;
  static const double _instead = 70;

  double _figure(PlannedSession? s) =>
      s == null ? 0 : prescribedValue(s.distanceMeters, unit);

  @override
  Widget build(BuildContext context) {
    final changes = proposal.changes;
    final single = changes.length == 1;
    // Summed the way the rows are rounded, so the column adds up on screen.
    final total = proposal.week.runs.fold<double>(
      0,
      (sum, s) => sum + _figure(s),
    );
    final before = changes.fold<double>(
      total,
      (sum, c) => sum - _figure(c.after) + _figure(c.before),
    );

    Text heading(String text) => Text(
      text,
      style: AppType.text(
        14,
        weight: FontWeight.w500,
        color: AppColors.textQuiet,
      ),
    );

    return RuledTable(
      header: RuledHeader(
        cells: <RuledCell>[
          RuledCell(
            heading(
              single ? weekdayLongName(changes.single.weekday) : 'This week',
            ),
          ),
          RuledCell.end(_now, heading('Now')),
          RuledCell.end(_instead, heading('Instead')),
        ],
      ),
      rows: <RuledRow>[
        for (final change in changes)
          RuledRow(
            height: 54,
            semanticsLabel:
                '${single ? '' : '${weekdayLongName(change.weekday)}, '}'
                '${_kind(change)}, now ${_said(change.before)}, '
                'instead ${_said(change.after)}',
            cells: <RuledCell>[
              RuledCell(_name(change, withDay: !single)),
              RuledCell.end(_now, _was(change.before)),
              RuledCell.end(_instead, _becomes(change.after)),
            ],
          ),
        RuledRow(
          height: 46,
          semanticsLabel:
              'Week total, now ${before.toStringAsFixed(0)} '
              '${unit.distanceSuffix}, instead ${total.toStringAsFixed(0)} '
              '${unit.distanceSuffix}',
          cells: <RuledCell>[
            RuledCell(
              Text(
                'Week total',
                style: AppType.text(16, weight: FontWeight.w500),
              ),
            ),
            RuledCell.end(
              _now,
              _number(
                before,
                AppType.text(
                  17,
                  weight: FontWeight.w300,
                  color: AppColors.textQuiet,
                  tabular: true,
                ),
              ),
            ),
            RuledCell.end(
              _instead,
              _number(
                total,
                AppType.text(17, weight: FontWeight.w600, tabular: true),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// The run, and when the change is to what kind of run it is, both of them.
  String _kind(SessionChange change) => switch ((change.before, change.after)) {
    (final b?, final a?) when b.kind != a.kind =>
      '${kindLabel(b.kind)} to ${kindLabel(a.kind).toLowerCase()}',
    (final b?, _) => kindLabel(b.kind),
    (_, final a?) => kindLabel(a.kind),
    _ => kindLabel(SessionKind.rest),
  };

  /// A figure for the row's sentence. The table draws it bare, as the design
  /// has it.
  String _said(PlannedSession? s) =>
      s == null ? 'rest' : formatPrescribed(s.distanceMeters, unit);

  Widget _name(SessionChange change, {required bool withDay}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (withDay)
            Text(
              weekdayLongName(change.weekday),
              style: AppType.text(14, color: AppColors.textQuiet, line: 19),
            ),
          Text(
            _kind(change),
            style: AppType.text(17, weight: FontWeight.w600, line: 22),
          ),
        ],
      ),
    );
  }

  Widget _was(PlannedSession? s) => s == null
      ? _rest(AppColors.textQuiet, FontWeight.w400)
      : _number(
          _figure(s),
          AppType.text(
            20,
            weight: FontWeight.w300,
            color: AppColors.textQuiet,
            tabular: true,
          ),
        );

  Widget _becomes(PlannedSession? s) => s == null
      ? _rest(AppColors.textPrimary, FontWeight.w600)
      : _number(
          _figure(s),
          AppType.text(26, weight: FontWeight.w600, tabular: true),
        );

  Widget _rest(Color color, FontWeight weight) => Text(
    'Rest',
    style: AppType.text(17, weight: weight, color: color),
  );

  /// The space before it only shows in large text, where the figure is shrunk
  /// to its column and would otherwise touch the one beside it.
  Widget _number(double value, TextStyle style) => Padding(
    padding: const EdgeInsets.only(left: AppSpacing.md),
    child: Text(value.toStringAsFixed(0), maxLines: 1, style: style),
  );
}

/// A run or a target, in one line the runner can check against what they said.
///
/// Reads as a sentence rather than a table. The runner is being asked "is this
/// the run you did?", and a labelled grid invites proof-reading fields instead
/// of recognising a run, which is the thing they can actually judge.
class _Sentence extends StatelessWidget {
  const _Sentence({required this.text, this.header, this.note});

  final String text;
  final String? header;

  /// What it costs, under it.
  final String? note;

  @override
  Widget build(BuildContext context) => RuledTable(
    header: header == null
        ? null
        : RuledHeader(
            cells: <RuledCell>[
              RuledCell(
                Text(
                  header!,
                  style: AppType.text(
                    14,
                    weight: FontWeight.w500,
                    color: AppColors.textQuiet,
                  ),
                ),
              ),
            ],
          ),
    rows: <RuledRow>[
      RuledRow(
        height: 54,
        cells: <RuledCell>[
          RuledCell(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    text,
                    style: AppType.text(17, weight: FontWeight.w600, line: 24),
                  ),
                  if (note != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.xs),
                    Text(note!, style: AppType.body),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    ],
  );
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.labels,
    this.onApply,
    this.onDecline,
    this.note,
  });

  final ({String yes, String no}) labels;
  final VoidCallback? onApply;
  final VoidCallback? onDecline;
  final String? note;

  /// The text size past which half the card's width is too little for a label.
  static const double _sideBySide = 1.3;

  @override
  Widget build(BuildContext context) {
    final yes = PillButton(
      label: labels.yes,
      size: PillButtonSize.compact,
      onPressed: onApply,
    );
    final no = PillButton(
      label: labels.no,
      size: PillButtonSize.compact,
      kind: PillButtonKind.quietOnPhoto,
      onPressed: onDecline,
    );
    final stacked =
        MediaQuery.textScalerOf(context).scale(16) / 16 > _sideBySide;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (note != null) ...<Widget>[
          Text(note!, style: AppType.text(15, color: AppColors.textBody)),
          const SizedBox(height: AppSpacing.md),
        ],
        if (stacked) ...<Widget>[yes, const SizedBox(height: 10), no] else
          Row(
            children: <Widget>[
              Expanded(child: yes),
              const SizedBox(width: 10),
              Expanded(child: no),
            ],
          ),
      ],
    );
  }
}

/// What was decided, in the place the buttons were. The transcript is a record
/// of decisions, not only of sentences.
class _Outcome extends StatelessWidget {
  const _Outcome({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      Icon(icon, size: 18, color: AppColors.textQuiet),
      const SizedBox(width: AppSpacing.sm),
      Expanded(
        child: Text(
          text,
          style: AppType.text(
            15,
            weight: FontWeight.w500,
            color: AppColors.textQuiet,
          ),
        ),
      ),
    ],
  );
}

/// A day boundary in the transcript.
///
/// It earns its place mostly in a conversation read back from the history
/// sheet, which can be long and can cross midnight. In the live sheet it is now
/// nearly unreachable — a conversation ends after half an hour of silence
/// (ADR-0025), so it can only span two days by being had across midnight. That
/// is a deliberate consequence rather than dead code: without a divider, a
/// question asked last Tuesday sitting directly above one asked this morning
/// reads as one long conversation nobody had, which is precisely the confusion
/// sessions exist to prevent.
class DayDivider extends StatelessWidget {
  const DayDivider({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
    child: Row(
      children: <Widget>[
        const Expanded(child: Divider(color: AppColors.hairline, height: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Text(
            label,
            style: AppType.text(
              13,
              weight: FontWeight.w500,
              color: AppColors.textLabel,
            ),
          ),
        ),
        const Expanded(child: Divider(color: AppColors.hairline, height: 1)),
      ],
    ),
  );
}

/// "Today", "Yesterday", the weekday inside a week, or the date beyond it.
String dayLabel(DateTime at, DateTime now) {
  // Not a plain `DateTime(...).difference(...).inDays`: that is absolute
  // time between two local midnights, and a daylight-saving change shrinks
  // or stretches one of them to 23 or 25 hours — which read a divider
  // dated the day before spring-forward as "Today" instead of "Yesterday"
  // the moment `now` crossed into the following day. `daysBetweenDates` is
  // UTC-normalised, so the change cannot move it.
  final days = daysBetweenDates(at, now);
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (days < 7) return weekdayLongName(at.weekday);
  return '${at.day} ${monthShortName(at.month)}';
}

/// The new target, in words the runner can check against what they said.
///
/// Names the shape rather than only the numbers, because "42.2 km" alone does
/// not tell them whether they are getting a countdown or an open-ended build,
/// and those are different plans (ADR-0011).
String _describeTarget(GoalDraft draft, UnitSystem unit) {
  final distance = draft.goalDistanceMeters;
  // Stepping off a goal is a decision worth stating plainly rather than
  // rendering as an absence.
  if (distance == null) return 'No goal — just keeping the running going';

  // The runner's own word for it where there is one. A goal is stored exactly
  // (42,195 m, because every pace projection hangs off it) but "42.2 km" is
  // nobody's name for a marathon, and "42 km" is a worse one. See
  // [describeGoal].
  final label = describeGoal(distance, unit);
  final date = draft.eventDate;
  if (date == null) return '$label · no race date yet';
  return '$label on ${date.day} ${monthShortName(date.month)}';
}

/// The run the coach heard, before it becomes a row in their log.
String _describeRun(RunDraft draft, UnitSystem unit) {
  final parts = <String>[];
  final d = draft.distanceMeters;
  if (d != null) {
    // A decimal on purpose, and the one place in this file that keeps one.
    // This is a run the runner *did*, typed to the coach or read back off a
    // recording they are editing, not a distance the plan asked for.
    // Prescriptions round; achievements do not, and telling someone who ran
    // 10.18 km that they ran "10 km" is the app shaving their work down to
    // fit its own grid. See `prescribed_distance.dart`.
    parts.add(Distance.meters(d).format(unit, fractionDigits: 1));
  }
  final t = draft.duration;
  if (t != null) parts.add('in ${_hms(t)}');
  final when = draft.startedAt;
  if (when != null) parts.add(_when(when));
  if (draft.type == kTypeTreadmill) parts.add('on the treadmill');
  final line = parts.join(' ');
  final rpe = draft.rpe;
  return rpe == null ? line : '$line · effort $rpe/10';
}

String _hms(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  final s = d.inSeconds % 60;
  if (h > 0) return '${h}h ${m}m';
  return s == 0 ? '${m}m' : '${m}m ${s}s';
}

/// Relative, like the rest of the coach's language: a runner confirming a run
/// they just did should read "this morning", not a date they have to decode.
String _when(DateTime at) {
  final now = DateTime.now();
  // DST-safe day count; see dayLabel above, which has the same fix for the
  // same reason.
  final days = daysBetweenDates(at, now);
  if (days == 0) return at.hour < 12 ? 'this morning' : 'today';
  if (days == 1) return 'yesterday';
  if (days < 7) return '$days days ago';
  return 'on ${at.day}/${at.month}';
}
