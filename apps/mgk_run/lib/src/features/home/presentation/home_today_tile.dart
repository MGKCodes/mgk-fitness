import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../../coaching/data/plan_repository.dart';
import '../../coaching/domain/prescribed_distance.dart';
import '../../coaching/domain/race_day.dart';
import '../../coaching/domain/session_effort.dart';
import '../../coaching/domain/stored_plan.dart' show addDays;
import '../../coaching/domain/training_plan.dart';
import '../../coaching/domain/week_progress.dart';
import '../../coaching/presentation/session_labels.dart';
import '../../coaching/presentation/session_steps_table.dart';
import '../../onboarding/domain/walkthrough_script.dart' show TourSpot;
import '../../recording/domain/run_summary.dart';

/// What today is, and the button that starts it.
///
/// The words that lead the Today tab, over its photograph: what the day is
/// called, one thin line that says it largest, what there is to know about it,
/// and one button. [HomeTab] puts the date above it and the week below.
///
/// ## The runner with no plan
///
/// **Today is answered by the log rather than by the plan.** A free runner is
/// not shown a plan-shaped hole where a session would be
/// ([ADR-0019](../../../../docs/decisions/0019-onboarding-is-two-moments.md)).
/// They get a true fact about their own running today: the run they have done,
/// or that they have not done one yet.
///
/// ## Race day
///
/// **The day a plan was aimed at does not read like a Tuesday** (ADR-0027).
/// Three states sit above the ordinary one, the run-up, the day and the
/// morning after, and each arrives as a resolved [RaceOutlook]. Null is the
/// ordinary day, so nothing here branches on a [PlanShape] (ADR-0011).
class HomeTodayTile extends StatelessWidget {
  const HomeTodayTile({
    super.key,
    required this.now,
    required this.unit,
    required this.onFreeRun,
    required this.onStartSession,
    this.today,
    this.lastRun,
    this.outcomes = const <int, DayOutcome>{},
    this.onCloseRace,
    this.effortOpen,
  });

  /// One reading of the clock for the whole card, handed down rather than taken
  /// here — the same reason the shell reads it once. A card whose eyebrow and
  /// whose session name disagreed about the hour would be a bug that only ever
  /// fired at noon and at six.
  final DateTime now;

  final UnitSystem unit;

  /// Starts a run with **no session attached**, so nothing counts down and
  /// nothing is judged against a prescription the runner did not choose.
  final VoidCallback onFreeRun;

  /// Starts today's prescribed session, handing the recorder what was asked
  /// for so the in-run screen can say what is left of it.
  ///
  /// Falls back to a free run where there is no session, which is what makes
  /// the no-plan card work without a second code path.
  final VoidCallback onStartSession;

  /// Today's prescribed session, when a plan exists.
  final TodayView? today;

  /// Whether the effort is explained, where the screen around the tile wants to
  /// know: the coach's line under it says the first of the same words. Null
  /// leaves it to the line itself.
  final ValueNotifier<bool>? effortOpen;

  /// The newest run on record, whenever it was. Read only to answer "have they
  /// run today" and, for a runner with no plan, to say what that run was.
  final RunSummary? lastRun;

  final Map<int, DayOutcome> outcomes;

  /// Opens the flow that records what they ran and ends the plan.
  ///
  /// One callback for both answers — "here is my time" and "I did not race" —
  /// because they are the same question and the sheet behind this asks it once.
  /// Null hides the offer rather than showing a control that does nothing,
  /// which is the rule every optional control on Home follows.
  final VoidCallback? onCloseRace;

  /// Whether a run is already on record for today.
  ///
  /// Two sources because there are two kinds of runner. The outcome map is
  /// derived against the plan's week and is what the ribbon draws, so a plan
  /// runner and their own ribbon can never disagree; the log answers for
  /// everybody else, who has no week for an outcome to hang on.
  bool get _ranToday {
    final last = lastRun;
    if (last != null && _sameDay(last.startedAt, now)) return true;
    return outcomes[now.weekday] == DayOutcome.done;
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final view = today;
    final race = view?.race;
    final session = view?.session;

    if (view == null) {
      return _NoPlanDay(
        lastRun: _ranToday ? lastRun : null,
        unit: unit,
        onRecord: onFreeRun,
      );
    }
    if (view.startsOn != null) {
      return _BeforeThePlan(
        startsOn: view.startsOn!,
        first: view.firstSession,
        unit: unit,
        ranToday: _ranToday,
        onRecord: onFreeRun,
      );
    }
    if (race != null && race.phase == RacePhase.today) {
      return _RaceDay(
        race: race,
        unit: unit,
        ranToday: _ranToday,
        onStart: onStartSession,
        onCloseRace: onCloseRace,
      );
    }
    if (race != null && race.phase == RacePhase.awaiting) {
      return _AfterTheRace(
        race: race,
        onCloseRace: onCloseRace,
        onRecord: onFreeRun,
      );
    }

    // The run-up is not one of the days the race takes over: there is still a
    // session to run on the Thursday before a Sunday marathon, and replacing
    // it with a countdown would take the instruction off the one screen that
    // carries it.
    final Widget day = session != null
        ? _PrescribedDay(
            session: session,
            unit: unit,
            ranToday: _ranToday,
            onFreeRun: onFreeRun,
            onStartSession: onStartSession,
            effortOpen: effortOpen,
          )
        : _RestDay(session: view, onRecord: onFreeRun);
    if (race == null) return day;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _RaceNote(race: race),
        const SizedBox(height: 18),
        day,
      ],
    );
  }
}

const double _aboveButton = 18;
const double _betweenButtons = 10;

/// The parts of a day, in the order every day has them.
class _Day extends StatelessWidget {
  const _Day({
    this.name,
    this.lead,
    this.title,
    this.detail,
    required this.actions,
    this.children = const <Widget>[],
  }) : assert((lead == null) != (title == null), 'One thing leads a day.');

  /// The line over [lead], naming what the figure under it is of.
  final String? name;

  /// The thin line: a figure, or two short words.
  final String? lead;

  /// What leads a day that takes a sentence to say.
  final String? title;

  final String? detail;
  final List<Widget> children;

  /// Top to bottom, the one to press first.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // What the tour lights when the whole day is too tall for it.
        WalkthroughTarget(
          id: TourSpot.todayLead,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (name != null)
                Text(name!, style: AppType.text(17, weight: FontWeight.w600)),
              if (lead != null) ThinNumeral(lead!),
              if (title != null)
                Text(
                  title!,
                  style: AppType.text(
                    34,
                    weight: FontWeight.w600,
                    tracking: -1,
                    line: 40,
                  ),
                ),
            ],
          ),
        ),
        if (detail != null) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            detail!,
            style: AppType.text(16, color: AppColors.textBody, line: 24),
          ),
        ],
        ...children,
        const SizedBox(height: _aboveButton),
        for (int i = 0; i < actions.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: _betweenButtons),
          actions[i],
        ],
      ],
    );
  }
}

/// The race, on a day that is not it yet.
///
/// **A taper week that does not say why it is small is a plan that looks like
/// it has given up.** Both lines are written in the domain, so this draws two
/// strings and asks nothing.
class _RaceNote extends StatelessWidget {
  const _RaceNote({required this.race});

  final RaceOutlook race;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(race.headline, style: AppType.finding),
        const SizedBox(height: 2),
        Text(
          race.detail,
          style: AppType.text(15, color: AppColors.textBody, line: 22),
        ),
      ],
    );
  }
}

/// The day itself.
///
/// **The heading is the occasion, not the distance.** Every other day leads
/// with how far. Today they already know. What they do not have is anyone
/// saying the day has arrived.
///
/// The result is offered here as well as tomorrow, because a runner who
/// finishes at eleven and opens the app at noon should not be told to come back
/// in the morning. It is second, since a run already on record today might be
/// the shakeout before the start rather than the race itself.
class _RaceDay extends StatelessWidget {
  const _RaceDay({
    required this.race,
    required this.unit,
    required this.ranToday,
    required this.onStart,
    this.onCloseRace,
  });

  final RaceOutlook race;
  final UnitSystem unit;
  final bool ranToday;
  final VoidCallback onStart;
  final VoidCallback? onCloseRace;

  @override
  Widget build(BuildContext context) => _Day(
    // "Marathon · 42.2 km". The word is what they entered and the figure is
    // what they are about to cover.
    name:
        '${race.name} · '
        '${Distance.meters(race.distanceMeters).format(unit, fractionDigits: 1)}',
    lead: race.headline,
    detail: race.detail,
    actions: <Widget>[
      StartRunButton(label: 'Start the race', onTap: onStart),
      if (ranToday && onCloseRace != null)
        PillButton(
          label: 'Add your result',
          kind: PillButtonKind.quietOnPhoto,
          size: PillButtonSize.compact,
          onPressed: onCloseRace,
        ),
    ],
  );
}

/// The morning after, and every morning until somebody says what happened.
///
/// **This is the only thing that can end a plan on the runner's terms**, so it
/// persists for [kRaceGraceDays], after which the app closes the plan itself
/// from the log ([overdueClosureFor]).
///
/// Recording a run stays available underneath it. A runner who raced on Sunday
/// and jogged on Wednesday should not find the app's core action missing
/// because it is busy asking them a question.
class _AfterTheRace extends StatelessWidget {
  const _AfterTheRace({
    required this.race,
    required this.onRecord,
    this.onCloseRace,
  });

  final RaceOutlook race;
  final VoidCallback onRecord;
  final VoidCallback? onCloseRace;

  @override
  Widget build(BuildContext context) => _Day(
    title: race.headline,
    detail: race.detail,
    actions: <Widget>[
      if (onCloseRace != null)
        PillButton(label: 'Add your result', onPressed: onCloseRace),
      PillButton(
        label: 'Record a run',
        kind: PillButtonKind.quietOnPhoto,
        size: PillButtonSize.compact,
        onPressed: onRecord,
      ),
    ],
  );
}

/// A day the plan has asked for a run on.
///
/// **What to do gets the size.** The reps where the session is reps, and how
/// far everywhere else. The line over it names the session, and carries the
/// whole distance when the large line is not already saying it.
class _PrescribedDay extends StatelessWidget {
  const _PrescribedDay({
    required this.session,
    required this.unit,
    required this.ranToday,
    required this.onFreeRun,
    required this.onStartSession,
    this.effortOpen,
  });

  final PlannedSession session;
  final UnitSystem unit;
  final bool ranToday;
  final VoidCallback onFreeRun;
  final VoidCallback onStartSession;
  final ValueNotifier<bool>? effortOpen;

  @override
  Widget build(BuildContext context) {
    final RepeatStep? reps = repeatIn(session);
    final String distance = formatPrescribed(session.distanceMeters, unit);

    return _Day(
      name: reps == null
          ? sessionName(session)
          : '${sessionName(session)}, $distance',
      lead: reps == null ? distance : repeatLabel(reps, unit),
      // The action *is* today's session. There is no "Mark done" beside it: a
      // session is complete when a run exists on the day, which the app can
      // see for itself (ADR-0017). Already run today, and it is the offer of a
      // second run rather than an instruction.
      //
      // **One button, because a prescription is not a rule.** Pressing Start
      // and running something else is already allowed, so there is no second
      // start for a run with no session attached.
      actions: <Widget>[
        if (ranToday)
          PillButton(
            label: 'Record another',
            kind: PillButtonKind.quietOnPhoto,
            size: PillButtonSize.compact,
            onPressed: onFreeRun,
          )
        else
          StartRunButton(label: 'Start', onTap: onStartSession),
      ],
      children: <Widget>[
        // A new session closes it again.
        _EffortLine(
          key: ValueKey<SessionKind>(session.kind),
          session: session,
          open: effortOpen,
        ),
        SessionStepsTable(session: session, unit: unit),
        if (ranToday) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: <Widget>[
              const Icon(
                Icons.check_circle,
                size: 20,
                color: AppColors.textPrimary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Run recorded today.',
                  style: AppType.text(16, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// The effort cue, with the rest of it behind a tap.
///
/// A cue, "comfortably hard", is what a runner needs at the door. What the
/// session is for, the effort it should sit at and how it should feel is what
/// they want when they are deciding whether they can face it, which is a
/// different moment.
///
/// Expanded in place rather than pushed as a sheet: the question is "what does
/// that mean", and an answer that replaces the screen it was asked on makes the
/// runner navigate back to where they already were.
class _EffortLine extends StatefulWidget {
  const _EffortLine({super.key, required this.session, this.open});

  final PlannedSession session;

  /// Where the open state is kept, when somebody else reads it too.
  final ValueNotifier<bool>? open;

  @override
  State<_EffortLine> createState() => _EffortLineState();
}

class _EffortLineState extends State<_EffortLine> {
  final ValueNotifier<bool> _own = ValueNotifier<bool>(false);

  ValueNotifier<bool> get _state => widget.open ?? _own;

  bool get _open => _state.value;

  void _toggle() => setState(() => _state.value = !_state.value);

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final effort = effortFor(widget.session.kind);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          button: true,
          expanded: _open,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggle,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: RuledRow.minTarget),
              child: Row(
                children: <Widget>[
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.sm,
                      ),
                      child: Text(
                        effort.cue,
                        style: AppType.text(16, color: AppColors.textBody),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    _open ? Icons.expand_less : Icons.expand_more,
                    size: 22,
                    color: AppColors.textBody,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_open) ...<Widget>[
          Text(
            effort.feel,
            style: AppType.text(15, color: AppColors.textBody, line: 22),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(effort.purpose, style: AppType.body),
          const SizedBox(height: AppSpacing.sm),
          Text(
            // Stated as the range it is, not a single figure: an effort is a
            // band.
            'Effort ${effort.rpeLow}–${effort.rpeHigh} out of 10',
            style: AppType.text(15, weight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
      ],
    );
  }
}

/// A day before the plan starts: when it does, and what it opens with.
///
/// **Nothing is prescribed, because nothing has been.** A plan starts on the
/// coming Monday (ADR-0034). It is not a rest day either: the plan has not
/// begun, so any run is the runner's own, and recording one is the action.
class _BeforeThePlan extends StatelessWidget {
  const _BeforeThePlan({
    required this.startsOn,
    required this.first,
    required this.unit,
    required this.ranToday,
    required this.onRecord,
  });

  final DateTime startsOn;
  final PlannedSession? first;
  final UnitSystem unit;
  final bool ranToday;
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context) {
    final run = first;
    return _Day(
      title: 'Your plan starts ${dayAndDate(startsOn)}',
      detail: <String>[
        if (run != null)
          'First up: ${sessionName(run).toLowerCase()}, '
              '${formatPrescribed(run.distanceMeters, unit)}, on '
              '${dayAndDate(addDays(startsOn, run.weekday - 1))}.',
        'Nothing is set before then.',
      ].join(' '),
      actions: <Widget>[
        StartRunButton(
          label: ranToday ? 'Record another run' : 'Record a run',
          onTap: onRecord,
        ),
      ],
    );
  }
}

/// A day the plan has not asked for a run on — rest, or work this app does not
/// prescribe.
class _RestDay extends StatelessWidget {
  const _RestDay({required this.session, required this.onRecord});

  final TodayView session;
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context) {
    final support = session.support;
    return _Day(
      lead: support == null ? 'Rest day' : kindLabel(support.kind),
      // A day carrying strength is not a rest day. What is *in* the session is
      // not this app's to say (ADR-0010), so this says when, and stops.
      detail: support == null
          ? 'Nothing scheduled. Rest is part of the plan.'
          : 'No run today: ${effortFor(support.kind).cue}.',
      // **The same button in every state.** Recording is what this app is for,
      // so the label is the only thing that changes with the day.
      actions: <Widget>[StartRunButton(label: 'Record a run', onTap: onRecord)],
    );
  }
}

/// Today for a runner with no plan: the run they have done, or the one they
/// have not.
class _NoPlanDay extends StatelessWidget {
  const _NoPlanDay({
    required this.lastRun,
    required this.unit,
    required this.onRecord,
  });

  /// Today's run, when there is one. Non-null only for a run recorded today —
  /// the caller has already decided that.
  final RunSummary? lastRun;

  final UnitSystem unit;
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context) {
    final run = lastRun;
    if (run == null) {
      return _Day(
        title: 'No run yet today',
        // "the app", not the product name and not a bare "Run" — see
        // docs/naming.md.
        detail:
            'Press start and the app tracks the route, the splits and the '
            'pace.',
        actions: <Widget>[
          StartRunButton(label: 'Record a run', onTap: onRecord),
        ],
      );
    }
    return _Day(
      // "Afternoon run" — off the run's own start time rather than off the
      // clock.
      name: runName(run.startedAt),
      // **A decimal, deliberately.** This is a distance the runner covered,
      // and prescriptions round where achievements do not.
      lead: Distance.meters(run.distanceMeters).format(unit, fractionDigits: 1),
      detail: _describe(run, unit),
      actions: <Widget>[
        StartRunButton(label: 'Record another run', onTap: onRecord),
      ],
    );
  }

  /// "58:28 · 5:44 /km". The stored average pace where there is one, derived
  /// from the totals otherwise, and omitted entirely for a run with no distance
  /// — `0:00 /km` would be a lie rather than a blank.
  static String _describe(RunSummary run, UnitSystem unit) {
    final stored = run.avgPaceSecondsPerKm;
    final pace = stored != null
        ? Pace.secondsPerKilometer(stored)
        : run.distanceMeters > 0
        ? Pace.from(Distance.meters(run.distanceMeters), run.duration)
        : null;
    return <String>[
      run.duration.hoursMinutesSeconds,
      ?pace?.format(unit),
    ].join('  ·  ');
  }
}

/// The one physical action on Today: start tracking.
class StartRunButton extends StatelessWidget {
  const StartRunButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      // What the tour's last step lights (ADR-0050). Outside a tour, nothing.
      WalkthroughTarget(
        id: TourSpot.start,
        child: PillButton(label: label, onPressed: onTap),
      );
}
