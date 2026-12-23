import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../domain/pace_model.dart';
import '../domain/prescribed_distance.dart';
import '../domain/session_effort.dart';
import '../domain/training_plan.dart';
import 'session_labels.dart';
import 'session_steps_table.dart';

/// The coach on one session: what it is, what it should feel like, what pace
/// that works out to for this runner, and why it is in the week at all.
///
/// **Deterministic, and that is the point.** Every number here is derived in
/// Dart from the runner's own time trial, so the brief cannot quote a pace they
/// cannot run or invent a session that is not in the plan. The model's job
/// starts at the button on the bottom: anything that needs judgement — "my
/// calf is sore", "why this and not intervals" — is a conversation, and
/// conversations are what the coach is for.
class SessionBriefSheet extends StatelessWidget {
  const SessionBriefSheet({
    super.key,
    required this.session,
    required this.date,
    this.paces,
    this.unit = UnitSystem.metric,
    this.onAskCoach,
    this.now,
  });

  /// The session, or null for a rest day — which gets a brief of its own,
  /// because "why am I not running today" is a real question and answering it
  /// is how a rest day stops feeling like a gap.
  final PlannedSession? session;
  final DateTime date;
  final TrainingPaces? paces;
  final UnitSystem unit;

  /// Opens the conversation with this session in hand.
  final void Function(String opener)? onAskCoach;

  /// The clock, injected so [_title] is testable. Only ever compared against
  /// [date] — the brief needs to know whether it is looking at today, not what
  /// the time is anywhere else.
  final DateTime? now;

  /// Shows the brief as a bottom sheet.
  static Future<void> show(
    BuildContext context, {
    required PlannedSession? session,
    required DateTime date,
    TrainingPaces? paces,
    UnitSystem unit = UnitSystem.metric,
    void Function(String opener)? onAskCoach,
    DateTime? now,
  }) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => SessionBriefSheet(
      session: session,
      date: date,
      paces: paces,
      unit: unit,
      onAskCoach: onAskCoach,
      now: now,
    ),
  );

  SessionKind get _kind => session?.kind ?? SessionKind.rest;

  /// What to head the brief with.
  ///
  /// The brief is always opened on a named date, which is what lets it tell
  /// today from Friday — and on today, and only today, there is an hour to put
  /// in front of the activity. Tapping Friday gets "Threshold run"; tapping
  /// today gets "Afternoon threshold run". The distinction is
  /// [sessionNameAt]'s, and it is the reason this screen takes a clock at all.
  String _title() {
    final s = session;
    if (s == null) return kindLabel(SessionKind.rest);
    final clock = now ?? DateTime.now();
    final isToday =
        date.year == clock.year &&
        date.month == clock.month &&
        date.day == clock.day;
    return isToday ? sessionNameAt(s, clock) : sessionName(s);
  }

  @override
  Widget build(BuildContext context) {
    final SessionEffort effort = effortFor(_kind);
    final PlannedSession? run = session;
    final bool hasDistance = run != null && run.distanceMeters > 0;
    final bool hasSteps = run?.steps.isNotEmpty ?? false;
    // **One pace, and the closer one.** A step says its own range, so the
    // session's wider zone is given only where there are no steps to say it: a
    // day already run before sessions had them.
    final PaceBand? zone = hasSteps || paces == null
        ? null
        : bandFor(_kind, paces!);
    final bool saysPace = zone != null || (run != null && _stepsHavePace(run));
    final RepeatStep? reps = run == null ? null : repeatIn(run);
    final String distance = hasDistance
        ? formatPrescribed(run.distanceMeters, unit)
        : '';

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      builder: (context, scroll) => DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: ListView(
          controller: scroll,
          padding: EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.md,
            AppSpacing.screen,
            AppSpacing.xxl + MediaQuery.paddingOf(context).bottom,
          ),
          children: <Widget>[
            const SheetHandle(bottomSpacing: AppSpacing.lg),
            Text(
              dayAndLongDate(date),
              style: AppType.text(15, color: AppColors.textBody),
            ),
            const SizedBox(height: AppSpacing.xs),

            // As Today says it: the session by name, and what to do at size.
            if (hasDistance) ...<Widget>[
              Semantics(
                header: true,
                child: Text(
                  reps == null ? _title() : '${_title()}, $distance',
                  style: AppType.text(17, weight: FontWeight.w600),
                ),
              ),
              ThinNumeral(reps == null ? distance : repeatLabel(reps, unit)),
            ] else
              Semantics(
                header: true,
                child: Text(_title(), style: AppType.title),
              ),

            // Skipped where it would only repeat the title: rest and strength
            // have no effort to state.
            if (effort.rpeHigh > 0) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                'Effort ${_rpe(effort)} out of 10, ${effort.cue}',
                style: AppType.text(16, color: AppColors.textBody, line: 23),
              ),
              if (hasSteps || zone != null)
                const SizedBox(height: AppSpacing.md),
            ],
            if (hasSteps)
              SessionStepsTable(session: run!, unit: unit)
            else if (zone != null)
              RuledTable(
                rows: <RuledRow>[
                  RuledRow(
                    height: 44,
                    cells: <RuledCell>[
                      RuledCell(
                        Text(
                          'Pace for you',
                          style: AppType.text(16, color: AppColors.textBody),
                        ),
                      ),
                      RuledCell.fit(
                        Text(
                          '${formatPaceRange(zone, unit)} ${unit.paceSuffix}',
                          style: AppType.text(
                            17,
                            weight: FontWeight.w600,
                            tabular: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),

            const SizedBox(height: 22),
            _Note(title: 'How it should feel', body: effort.feel),
            const SizedBox(height: 18),
            _Note(title: 'Why it is here', body: effort.purpose),
            if (saysPace) ...<Widget>[
              const SizedBox(height: 18),
              // Said out loud, because a runner given a range will still treat
              // it as a target unless told not to.
              const _Note(
                title: 'About that pace',
                body:
                    'It is a range, not a target to hit: anywhere in it is '
                    'this session run correctly. It comes from your time '
                    'trial, so it moves as you do. Hills, heat and a bad '
                    "night's sleep all cost you time without costing you "
                    'effort, and on those days the effort is the one to '
                    'trust.',
              ),
            ],

            if (onAskCoach != null) ...<Widget>[
              const SizedBox(height: 26),
              PillButton(
                label: 'Ask your coach about this',
                onPressed: () {
                  Navigator.of(context).pop();
                  onAskCoach!(_opener());
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  static bool _stepsHavePace(PlannedSession session) => session.steps.any(
    (step) => switch (step) {
      SingleStep(:final pace) => pace != null,
      RepeatStep(:final work) => work.pace != null,
    },
  );

  static String _rpe(SessionEffort effort) => effort.rpeLow == effort.rpeHigh
      ? '${effort.rpeLow}'
      : '${effort.rpeLow} to ${effort.rpeHigh}';

  /// The question a runner would actually ask, pre-written so the conversation
  /// starts somewhere rather than at an empty box.
  String _opener() => switch (_kind) {
    SessionKind.rest => 'Could I run today instead of resting?',
    SessionKind.strength => 'What should I do for this strength session?',
    _ => 'Tell me more about this ${kindLabel(_kind).toLowerCase()}.',
  };
}

class _Note extends StatelessWidget {
  const _Note({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Semantics(
        header: true,
        child: Text(title, style: AppType.text(16, weight: FontWeight.w600)),
      ),
      const SizedBox(height: AppSpacing.xs),
      Text(body, style: AppType.body),
    ],
  );
}
