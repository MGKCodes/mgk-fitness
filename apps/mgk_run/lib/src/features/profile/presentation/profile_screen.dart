import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';

import '../domain/backup_state.dart';
import 'backup_card.dart';
import 'package:mgk_units/mgk_units.dart';
import '../../coaching/domain/plan_history.dart';
import '../../coaching/domain/prescribed_distance.dart';
import '../../coaching/domain/runner_profile.dart';
import '../../coaching/domain/stored_plan.dart';
import '../../coaching/domain/training_history.dart';
import '../../coaching/domain/training_standing.dart';
import 'year_grid.dart';
import '../../history/presentation/route_thumbnail.dart';
import '../../history/presentation/run_tile.dart';
import '../../home/presentation/tab_photo_ground.dart';
import '../../recording/domain/best_effort.dart';
import '../../recording/domain/run_point.dart';
import '../../recording/domain/run_summary.dart';
import '../domain/runner_stats.dart';
import '../../onboarding/domain/walkthrough_script.dart' show TourSpot;

/// The You tab. What the runner has done: their lifetime totals, what their coach makes of
/// them, their bests, the goal they are training for, and every run recorded.
///
/// The training log lives here rather than on a page of its own. Totals and a
/// log of the runs they are derived from are the same subject read at two
/// depths, and splitting them meant the numbers sat on a screen with nothing
/// under the fold while the log sat on a screen with no identity above it.
///
/// **This is a page about running, not an account page.** The address the
/// runner signed in with and the date they joined say nothing about their
/// training, and led the page with administration; both live in Settings now.
///
/// Everything shown is derived from data already on the device — no new storage,
/// nothing to keep in sync.
///
/// **A runner with no history sees this same page, held open.** The sections do
/// not vanish when there is nothing in them yet: the lifetime card, the coach's
/// read, the records and the log all render with their figures as dashes, so
/// somebody who has not run yet can see what the page will tell them once they
/// have. The page used to collapse to a single "No runs yet" card over bare
/// background, which reads as broken rather than as new — the counter-signal
/// [ADR-0019](../../../../docs/decisions/0019-onboarding-is-two-moments.md)
/// names for a free surface, arrived at from the run side instead of the plan
/// side.
///
/// The rule the empty tiles follow: **a dash is an absence, a zero is a claim.**
/// `0.0 km` and `0:00 /km` are numbers this app has not earned, and a runner
/// cannot tell an unearned number from a wrong one. The unit is stated once, on
/// the lifetime figure, where a distance with no unit promises nothing; the
/// tiles below it are labelled and can stay quiet.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.stats,
    this.pastPlans = const <LabelledPlan>[],
    this.profile,
    this.standing,
    this.standingLocked = false,
    this.runs = const <RunSummary>[],
    this.now,
    this.unit = UnitSystem.metric,
    this.onOpenRun,
    this.onAddRun,
    this.onAskCoach,
    this.onOpenSettings,
    this.backup,
  });

  /// Where the runner's training actually is, or null to say nothing.
  ///
  /// Null on an unwired shell, in the preview harness and in the thirty-odd
  /// tests that pump this screen directly — which is why the card is absent
  /// rather than empty in all of them. A runner with no account and no consent
  /// also gets null: there is nothing to report, and an empty status line is
  /// furniture on a page whose own doc says a zero is a claim.
  final ProfileBackupState? backup;

  final RunnerStats stats;

  /// The clock the year view is drawn against. Injected rather than read here
  /// so a plate and a test can stand on a fixed day — a grid whose last column
  /// moves with the calendar is a grid no assertion can pin.
  final DateTime? now;

  /// Plans the runner has finished with, oldest first, already labelled.
  ///
  /// **Past ones only** — the current plan is the Plan tab, and listing
  /// it here as history would read as two plans. Empty for a runner on their
  /// first, which hides the section rather than showing an empty one: "no
  /// previous plans" is not a fact worth a heading.
  final List<LabelledPlan> pastPlans;

  /// The profile behind the current plan, if there is one.
  final RunnerProfile? profile;

  /// Where the runner stands: their position in the plan and whether they have
  /// been turning up. Null hides the card entirely — for a caller that has not
  /// worked it out rather than for a runner who has no standing, since every
  /// runner has one.
  final TrainingStanding? standing;

  /// Whether the standing is withheld because the coach has not been bought.
  ///
  /// Separate from passing a null [standing], and the distinction is the point:
  /// null means *there is nothing to show* and hides the card, this means
  /// *there is something and it costs money* and keeps it as a door. Defaults
  /// to false so the thirty-odd tests that pump this screen directly, and the
  /// preview harness, keep showing the real card.
  final bool standingLocked;

  /// The training log, newest first. The caller orders it — this screen shows
  /// what it is given rather than re-sorting a list it did not build.
  final List<RunSummary> runs;

  final UnitSystem unit;

  final void Function(RunSummary run)? onOpenRun;

  /// Adds a run the phone did not record. Null hides the affordance — a build
  /// that cannot write runs should not offer to.
  final VoidCallback? onAddRun;

  /// Opens the conversation on the given question. Null when no coach is
  /// configured for this build, which hides the action rather than offering a
  /// control that cannot do anything.
  final void Function(String opener)? onAskCoach;

  /// Settings sit behind this page: it is where a runner comes to look at their
  /// own details, so it is where they look for the controls over them.
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    // Read once per build rather than per use, so the year's last column and
    // its "today" square cannot disagree inside one frame.
    final DateTime at = now ?? DateTime.now();
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    // Only when something pushed this page. As a tab it has nowhere to go back
    // to.
    final bool pushed = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;

    return Material(
      color: AppColors.ground,
      // The Coach tab's photograph, where the Coach tab has it.
      child: TabPhotoGround(
        child: Padding(
          padding: EdgeInsets.only(top: math.max(safe.top - 10, 10)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _Title(back: pushed, onOpenSettings: onOpenSettings),
              Expanded(child: _FadeUnderTitle(child: _page(context, at))),
            ],
          ),
        ),
      ),
    );
  }

  /// Between one section and the next.
  static const SizedBox _gap = SizedBox(height: 36);

  /// The last row stops here, clear of where the shell starts to fade the page
  /// out above its tabs.
  static const double _aboveTabs = 28;

  Widget _page(BuildContext context, DateTime at) => CustomScrollView(
    slivers: <Widget>[
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          _FadeUnderTitle.extent,
          AppSpacing.screen,
          0,
        ),
        sliver: SliverList(
          delegate: SliverChildListDelegate(<Widget>[
            // The lifetime total leads. It is the number the page is about. It
            // leads on an empty log too, holding that figure open at a dash.
            Entrance(
              child: _Lifetime(stats: stats, unit: unit),
            ),

            // Under the lifetime figures, because it is about all of them. "Is
            // this safe?" is a question you ask while looking at the thing you
            // would lose, which is why it is here as well as in Settings.
            if (backup case final ProfileBackupState state)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.lg),
                child: BackupCard(state: state, now: at),
              ),

            // Shown on an empty log as well: a new runner should be able to
            // tell that somebody is going to look at their training. Null
            // still hides it, for the reason the field documents.
            if (standing case final TrainingStanding standing) ...<Widget>[
              _gap,
              Entrance(
                index: 1,
                child: _Standing(
                  standing: standing,
                  onAsk: onAskCoach,
                  locked: standingLocked,
                ),
              ),
            ],

            _gap,
            Entrance(
              index: 2,
              child: _Records(stats: stats, unit: unit),
            ),

            // The long view, and the reason it is here rather than on Home: a
            // year is a fact about the runner, and Home is about this week. It
            // is drawn on an empty log too: the shape of the year is the
            // promise.
            _gap,
            Entrance(
              index: 3,
              child: YearGrid(
                weeks: runYear(runs: runs, now: at),
                unit: unit,
              ),
            ),

            if (profile case final RunnerProfile profile) ...<Widget>[
              _gap,
              Entrance(
                index: 3,
                child: _Goal(profile: profile, unit: unit, now: at),
              ),
            ],

            // Only the plans behind them. The current one is the Plan tab, and
            // repeating it here as "history" would read as two plans.
            if (pastPlans.isNotEmpty) ...<Widget>[
              _gap,
              Entrance(index: 4, child: _PastPlans(plans: pastPlans)),
            ],

            // The log heads itself even when it is empty: a runner who has not
            // run has still come to a page about their runs.
            _gap,
            Entrance(
              index: 5,
              child: _LogHeader(count: runs.length, onAdd: onAddRun),
            ),

            // Two rows in the shape a run takes, so the promise reaches the
            // level a runner actually reads their training at.
            if (runs.isEmpty)
              const Entrance(index: 6, child: _LogPlaceholder()),
          ]),
        ),
      ),

      // The log is its own sliver rather than more children of the list above:
      // built lazily, it costs one row per screen no matter how many years of
      // running sit below the fold.
      SliverPadding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.screen,
          0,
          AppSpacing.screen,
          IconTabBar.heightOf(context) + _aboveTabs,
        ),
        sliver: SliverList.builder(
          itemCount: runs.length,
          itemBuilder: (context, i) => Entrance(
            // Continues the header's sequence, so the first rows arrive after
            // the sections above them rather than alongside.
            index: i + 5,
            child: RunTile(
              run: runs[i],
              unit: unit,
              today: at,
              last: i == runs.length - 1,
              onTap: onOpenRun == null ? null : () => onOpenRun!(runs[i]),
            ),
          ),
        ),
      ),
    ],
  );
}

/// The page's name, where the Coach tab has its own, and the way to Settings.
class _Title extends StatelessWidget {
  const _Title({required this.back, required this.onOpenSettings});

  final bool back;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) => Padding(
    // A button's own margin is its touch target, so the row ends nearer the
    // edge than the text does.
    padding: EdgeInsets.only(left: back ? 4 : AppSpacing.screen, right: 12),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: <Widget>[
          if (back) const BackButton(color: AppColors.textPrimary),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                'You',
                style: AppType.text(18, weight: FontWeight.w600),
              ),
            ),
          ),
          if (onOpenSettings != null)
            // What the tour lights for Settings (ADR-0050).
            WalkthroughTarget(
              id: TourSpot.settings,
              child: AppIconButton(
                icon: Icons.settings_outlined,
                tooltip: 'Settings',
                color: AppColors.textSoft,
                onPressed: onOpenSettings,
              ),
            ),
        ],
      ),
    ),
  );
}

/// Fades the page out as it passes under the title.
///
/// A mask rather than a strip of colour: there is a photograph behind, and a
/// strip would be seen against it.
class _FadeUnderTitle extends StatelessWidget {
  const _FadeUnderTitle({required this.child});

  final Widget child;

  static const double extent = AppSpacing.lg;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (Rect box) => const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: <Color>[Color(0x00000000), Color(0xFF000000)],
    ).createShader(Rect.fromLTWH(0, 0, box.width, extent)),
    child: child,
  );
}

/// The name of a section of the page.
class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: AppType.text(17, weight: FontWeight.w600)),
  );
}

/// What a figure is called, in a row of a table.
Widget _name(String text) =>
    Text(text, style: AppType.text(16, color: AppColors.textBody));

/// A figure at the end of a row. A dash sits a step back: at full strength
/// beside a real figure it reads as a value that has gone wrong rather than as
/// one not set yet.
Widget _figure(String? value) => Text(
  value ?? '—',
  style: AppType.text(
    17,
    weight: FontWeight.w300,
    color: value == null ? AppColors.textLabel : AppColors.textPrimary,
    tabular: true,
  ),
);

/// A column of times in the records, wide enough for a marathon's.
const double _timeColumn = 88;

/// Room before a time, inside its column. A column of times fills with larger
/// text, and two of them side by side then read as one number.
Widget _apart(Widget child) => Padding(
  padding: const EdgeInsets.only(left: AppSpacing.md),
  child: child,
);

/// What a column of the records is called.
Widget _columnName(String text) => Text(
  text,
  style: AppType.text(13, weight: FontWeight.w500, color: AppColors.textBody),
);

RuledRow _row(String name, String? value) => RuledRow(
  height: 44,
  cells: <RuledCell>[RuledCell(_name(name)), RuledCell.fit(_figure(value))],
);

/// The heading over the training log, with the count beside it and the order
/// stated — a list of runs with no stated order invites the runner to guess.
///
/// With nothing in the log it names the section instead of counting it. "0 runs"
/// is the zero this screen refuses everywhere else, and "newest first" is a
/// claim about an order that has nothing in it to order; the heading's job on an
/// empty log is simply to say what the rows below it are going to be.
///
/// *Add a run* survives the empty case, and is the one control that matters
/// most there: somebody who ran this morning without the app has a run to put
/// in, and until now the only affordance for it was hidden behind having
/// already recorded one.
class _LogHeader extends StatelessWidget {
  const _LogHeader({required this.count, this.onAdd});

  final int count;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _Heading(switch (count) {
              0 => 'Your runs',
              1 => '1 run',
              _ => '$count runs',
            }),
          ),
          if (onAdd != null)
            AppTextButton(
              label: 'Add a run',
              icon: Icons.add,
              onPressed: onAdd,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textPrimary,
                textStyle: AppType.text(15, weight: FontWeight.w600),
                // Ends on the margin, where the figures under it end.
                padding: const EdgeInsets.only(left: AppSpacing.md),
                minimumSize: const Size(44, 48),
              ),
            )
          else if (count > 0)
            Text(
              'Newest first',
              style: AppType.text(13, color: AppColors.textLabel),
            ),
        ],
      ),
    );
  }
}

/// Where the runner stands, and the way into arguing with it.
///
/// This is deliberately **not** the note Home shows. Home answers "what just
/// happened"; this answers "how am I doing" — the standing question, the one an
/// athlete actually brings to a coach. It is [TrainingStanding], derived in
/// Dart, so the claim is checkable against the runs below it (CLAUDE.md rule
/// 2). The conversation behind the tap is where the model belongs.
///
/// The whole card is the target rather than a button in the corner: the card is
/// a statement about them, and the thing a runner wants to do with a statement
/// about them is take it up with someone.
class _Standing extends StatelessWidget {
  const _Standing({
    required this.standing,
    required this.onAsk,
    this.locked = false,
  });

  final TrainingStanding standing;
  final void Function(String opener)? onAsk;

  /// Whether to withhold the standing itself from a runner who has not bought
  /// the coach.
  ///
  /// **This card was the last free copy of the paid thing.** `TrainingStanding`
  /// is derived on the device, so it cost nothing to compute and was shown to
  /// everybody — but `coach_access.dart` says the subscription buys *the
  /// coach's reading* of the runner's own numbers, and "64.0 km, up from 36.0
  /// km the four before" is exactly that reading. The coach note on Home was
  /// gated for this reason (ADR-0030) and this was missed in the same pass.
  ///
  /// The card stays rather than disappearing, for the reason the note's mark
  /// stays: it is a door, and a door removed is a door nobody finds. The
  /// heading, the frame and the tap are unchanged; only the two lines that
  /// state the reading are replaced.
  final bool locked;

  /// What the card says when it is not bought. Deliberately not a teaser — no
  /// blurred number, no "you ran ██ km". A censored figure is still a claim
  /// that there is a figure worth having, made by a surface that has not
  /// earned the right to make it.
  static const String _lockedHeadline = 'Your coach reads your training.';
  static const String _lockedDetail =
      'Where you stand, what has changed, and what to do about it. '
      'Included with a subscription.';

  /// What the tap asks on the runner's behalf.
  ///
  /// The standing question, phrased the way a runner would ask it. The coach
  /// answers it against this runner's own history — see the chat instructions
  /// in `supabase/functions/coach/surfaces.ts`, which is where "you versus you"
  /// is enforced rather than hoped for.
  String get _opener => switch (standing.verdict) {
    StandingVerdict.nothingYet => 'What should I be working on first?',
    StandingVerdict.gettingStarted => 'I am just starting out. How am I doing?',
    StandingVerdict.returning => 'I have had time off. How do I come back?',
    StandingVerdict.easing => 'My mileage has dropped. Does that matter?',
    _ => 'How am I doing?',
  };

  @override
  Widget build(BuildContext context) {
    final bool tappable = onAsk != null;
    // One step back when it is not bought, so the locked reading does not pass
    // for a real one. Still a grey that can be read.
    final Color? dimmed = locked ? AppColors.textLabel : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _Heading('Your coach'),
        const SizedBox(height: AppSpacing.md),
        PressScale(
          enabled: tappable,
          scale: 0.99,
          onTap: tappable ? () => onAsk!(_opener) : null,
          focusInset: const EdgeInsets.symmetric(horizontal: -10, vertical: -8),
          child: Semantics(
            button: tappable ? true : null,
            child: ColoredBox(
              color: Colors.transparent,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const CoachBadge(),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          locked ? _lockedHeadline : standing.headline,
                          style: AppType.finding.copyWith(color: dimmed),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    locked ? _lockedDetail : standing.detail,
                    style: AppType.body.copyWith(color: dimmed),
                  ),
                  if (tappable)
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              'Ask about this',
                              style: AppType.text(15, weight: FontWeight.w600),
                            ),
                          ),
                          const Icon(
                            Icons.arrow_forward,
                            size: 18,
                            color: AppColors.textLabel,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Lifetime totals. The distance counts up — it is the number the screen is
/// about, and watching it climb is the point of having it.
///
/// **Before there is a first run this card is the empty state**, rather than
/// being swapped out for one. Four figures the runner is going to watch — the
/// lifetime distance, how many runs it took, how long they spent and how many
/// weeks in a row — held open as dashes, with the sentence that used to be the
/// whole screen sitting underneath them. That sentence names totals, records
/// and streak, which is now a caption for placeholders the runner can see
/// rather than a description of a page they cannot.
///
/// The figure does not count up to nothing. [CountUp] animating 0.0 → 0.0 is a
/// flourish over an absence, and the unit is carried on the dash instead: a
/// blank where a distance goes promises nothing, `— km` promises kilometres.
class _Lifetime extends StatelessWidget {
  const _Lifetime({required this.stats, required this.unit});

  final RunnerStats stats;
  final UnitSystem unit;

  @override
  Widget build(BuildContext context) {
    final bool empty = stats.isEmpty;
    final double total = Distance.meters(stats.totalMeters).inDisplayUnit(unit);
    // A tenth of a kilometre is a real distinction on a single run and none at
    // all on a career. Below ten the decimal is most of the number, so it
    // stays.
    String write(double v) => v >= 10 ? '${v.round()}' : v.toStringAsFixed(1);
    final List<(String, String?)> figures = <(String, String?)>[
      ('Runs', empty ? null : '${stats.runCount}'),
      // `305 h`, not `305:32:23`. See [DurationFormat.totalHours].
      ('Time', empty ? null : stats.totalDuration.totalHours),
      // A dash here on a log that does have runs is a lapsed streak.
      (
        'Streak',
        stats.currentStreakWeeks <= 0 ? null : '${stats.currentStreakWeeks} wk',
      ),
    ];
    Widget numeral(String value, String said) => ThinNumeral(
      value,
      scale: NumeralScale.result,
      unit: unit.distanceSuffix,
      semanticsLabel: said,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const _Heading('Lifetime'),
        if (empty)
          // A step back from a real figure, unit and all, which is how the
          // whole block reads as waiting.
          Opacity(
            opacity: 0.6,
            child: Padding(
              // A dash has none of the blank a digit is moved back by.
              padding: EdgeInsets.only(left: NumeralScale.result.inset),
              child: numeral('—', 'No distance yet'),
            ),
          )
        else
          CountUp(
            value: total,
            format: write,
            // Said at its final value, not at whatever it has climbed to.
            builder: (value, _) =>
                numeral(value, '${write(total)} ${unit.distanceSuffix}'),
          ),
        const SizedBox(height: AppSpacing.md),
        // Three across, or a table for somebody reading large text.
        if (MediaQuery.textScalerOf(context).scale(16) > 16 * 1.3)
          RuledTable(
            rows: <RuledRow>[
              for (final (String label, String? value) in figures)
                _row(label, value),
            ],
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final (String label, String? value) in figures)
                _stat(label, value),
            ],
          ),
        if (empty) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Record your first run and your totals, records and streak will '
            'build here.',
            style: AppType.body,
          ),
        ],
      ],
    );
  }

  /// One of the three figures under the total. Its column has no upper bound on
  /// what goes in it, so the figure shrinks before it reaches the next one.
  Widget _stat(String label, String? value) => Expanded(
    child: MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(right: AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: AppType.text(
                13,
                weight: FontWeight.w500,
                color: AppColors.textLabel,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value ?? '—',
                style: AppType.text(
                  22,
                  weight: FontWeight.w300,
                  color: value == null
                      ? AppColors.textLabel
                      : AppColors.textPrimary,
                  tabular: true,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// What the runner has trained for before.
///
/// Newest first here, unlike the list it is given — labels are *numbered* from
/// the first plan so they stay put, but a runner scanning their own past reads
/// the most recent thing first. Two different orderings for two different jobs.
class _PastPlans extends StatelessWidget {
  const _PastPlans({required this.plans});

  final List<LabelledPlan> plans;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const _Heading('Before this'),
        const SizedBox(height: AppSpacing.md),
        RuledTable(
          rows: <RuledRow>[
            for (final LabelledPlan entry in plans.reversed)
              RuledRow(
                height: 64,
                cells: <RuledCell>[
                  RuledCell(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          entry.label,
                          style: AppType.text(17, weight: FontWeight.w500),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          _describe(entry.record),
                          style: AppType.text(14, color: AppColors.textBody),
                        ),
                      ],
                    ),
                  ),
                  RuledCell.fit(_OutcomeMark(outcome: entry.record.outcome)),
                ],
              ),
          ],
        ),
      ],
    );
  }

  /// The one line under the label: when it ran, and how far they got.
  ///
  /// A week number only when they stopped short. "Week 16 of 16" is a strange
  /// way to say they finished, and the tick beside it already says it.
  ///
  /// **The time takes the line where there is one**, because it is the answer
  /// to what the plan was for. "Aug 2026 · 16 weeks" describes the process; a
  /// runner reading their own history wants the result, and the process is the
  /// thing they already remember.
  String _describe(PlanRecord record) {
    final when = _monthYear(record.startDate);
    final time = record.raceTime;
    if (time != null) return '$when · ${time.hoursMinutesSeconds}';
    if (record.wasSeenThrough) return '$when · ${record.weeks} weeks';
    return '$when · stopped at week ${record.weekReached} of ${record.weeks}';
  }

  static String _monthYear(DateTime d) => '${_months[d.month - 1]} ${d.year}';

  static const List<String> _months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
}

/// How a plan ended, as a mark rather than a word.
///
/// Deliberately quiet. A big red cross beside a block someone stopped would
/// make their own history into a scoreboard, and stopping a block is ordinary —
/// people get injured and change their minds.
class _OutcomeMark extends StatelessWidget {
  const _OutcomeMark({required this.outcome});

  final PlanOutcome outcome;

  @override
  Widget build(BuildContext context) => switch (outcome) {
    PlanOutcome.raced => const Icon(
      Icons.check,
      size: 20,
      color: AppColors.textPrimary,
      semanticLabel: 'Raced',
    ),
    // Nothing at all for the rest, **including a race they did not start.**
    // An absent mark reads as "no verdict", which is the truth even now that
    // the record knows: a runner who did not race got injured, or the event
    // was cancelled, or they changed their mind, and none of those is a thing
    // to put a symbol beside on someone's own history.
    PlanOutcome.didNotRace ||
    PlanOutcome.leftEarly ||
    PlanOutcome.ended ||
    PlanOutcome.current => const SizedBox.shrink(),
  };
}

/// Personal bests.
///
/// Two kinds of record, kept visibly apart because they are read off different
/// things. The first two rows are facts about **whole runs** — the longest one, and
/// the best average pace over one. The table under them is the fastest
/// continuous 5 km, 10 km, half or full found **inside** a run, cut from the
/// trace when the run finished (ADR-0026), and beside it what that distance
/// usually takes. Putting a 10K time in the row under
/// "longest run" would invite the reading the whole design exists to refuse:
/// that a 10.18 km run's 58:28 is a 10K record. It is not; the 10K inside it
/// was about a minute quicker.
///
/// A record a runner has runs but no figure for — every run under a kilometre,
/// so no pace qualifies — is still simply not shown. That is a
/// gap in a real record, and inventing a slot for it would be reporting on a
/// thing that has not happened yet in the middle of things that have.
///
/// **The four race rows are different: they are always all there.** Somebody
/// who has never run 10 km sees the 10K row with a dash in it, and that is the
/// point — the row is naming a distance, not claiming a time. It is what makes
/// the section legible to a runner with nothing in it yet, which is the rule
/// this whole page lives by: a screen with no data states its structure, and a
/// dash is an absence where a zero would be a claim.
///
/// **Both absent is a different case**, and it is only ever the empty
/// log: anybody with one run has a longest one. So the section holds both bests
/// open instead of disappearing, because "what does this app consider a record"
/// is exactly what a runner with nothing recorded wants to know, and the answer
/// is worth more before the first run than after it.
class _Records extends StatelessWidget {
  const _Records({required this.stats, required this.unit});

  final RunnerStats stats;
  final UnitSystem unit;

  @override
  Widget build(BuildContext context) {
    final double? longest = stats.longestRunMeters;
    final double? fastest = stats.fastestPaceSecondsPerKm;
    final bool empty = longest == null && fastest == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const _Heading('Records'),
        const SizedBox(height: AppSpacing.md),
        RuledTable(
          rows: <RuledRow>[
            if (longest != null || empty)
              _row(
                'Longest run',
                longest == null
                    ? null
                    : Distance.meters(longest).format(unit, fractionDigits: 1),
              ),
            if (fastest != null || empty)
              _row(
                'Fastest pace',
                fastest == null
                    ? null
                    : Pace.secondsPerKilometer(fastest).format(unit),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        // **Both, and each named.** The best is what a runner opens Records
        // for. It is also one day, by construction the untypical one, and what
        // moves with the training is the average, so that stands beside it.
        RuledTable(
          header: RuledHeader(
            cells: <RuledCell>[
              const RuledCell(SizedBox.shrink()),
              RuledCell.end(_timeColumn, _apart(_columnName('Best'))),
              RuledCell.end(_timeColumn, _apart(_columnName('Typical'))),
            ],
          ),
          rows: <RuledRow>[
            for (final double meters in kRecordDistancesMeters)
              // The name comes from `raceName`: "Half marathon" is shorter and
              // more accurate than "21 km". Never null for these four, but the
              // fallback is a distance rather than a crash if a fifth is ever
              // added to one list and not the other.
              RuledRow(
                height: 44,
                cells: <RuledCell>[
                  RuledCell(
                    _name(
                      raceName(meters) ??
                          formatPrescribed(meters, UnitSystem.metric),
                    ),
                  ),
                  RuledCell.end(
                    _timeColumn,
                    _apart(
                      _figure(stats.bestEffortAt(meters)?.hoursMinutesSeconds),
                    ),
                  ),
                  RuledCell.end(
                    _timeColumn,
                    _apart(
                      _figure(
                        stats.averageEffortAt(meters)?.hoursMinutesSeconds,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
        // Only for the runner it could bite. A record is read off a trace, so a
        // race typed in by hand sets none, and the runner who does that is
        // looking at a marathon in their log and a dash beside "Marathon".
        if (stats.hasRecordlessRuns) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Text(
            'Read from your routes, over every unbroken stretch of each '
            'distance inside a run, and not from the runs’ own times: the '
            'fastest of them, and their average. A race counts its '
            'official time. Any other run without a route counts towards '
            'none of them.',
            style: AppType.text(14, color: AppColors.textLabel, line: 20),
          ),
        ],
      ],
    );
  }
}

/// What they are training for, if a plan exists.
class _Goal extends StatelessWidget {
  const _Goal({required this.profile, required this.unit, required this.now});

  final RunnerProfile profile;
  final UnitSystem unit;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    // Both are optional: a runner keeping a rhythm has neither a goal distance
    // nor a race day, and the table says so rather than inventing them.
    final goalMeters = profile.goalDistanceMeters;
    final event = profile.eventDate;
    final days = event == null ? null : daysBetweenDates(now, event);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const _Heading('Training for'),
        const SizedBox(height: AppSpacing.md),
        RuledTable(
          rows: <RuledRow>[
            // By its name where it has one, as the records above are: "42 km"
            // is short of a marathon, and nobody trains for "42 km".
            _row(
              'Goal',
              goalMeters == null ? null : describeGoal(goalMeters, unit),
            ),
            _row(
              days == null ? 'Race day' : (days < 0 ? 'Event was' : 'To go'),
              days == null
                  ? 'none set'
                  : (days < 0 ? '${-days} d ago' : '$days days'),
            ),
          ],
        ),
      ],
    );
  }
}

/// The shape a run takes in the log, before there is one to put in it.
///
/// Two rows rather than one, because one row is an item and two are a list —
/// and the list is the promise. They carry the same furniture a real
/// [RunTile] does: the route sketch on the left, the distance as the headline,
/// and the three things underneath it named rather than blanked, so the row
/// reads as a legend for what a run is going to say about itself.
///
/// **No chevron, and nothing to tap.** A real row opens the run behind it; a
/// placeholder with an arrow on it is a control that does nothing, which is a
/// worse first impression than an empty page. The card that used to be the
/// whole empty state — "No runs yet" over its invitation — is gone from here on
/// purpose: its one useful sentence moved up into the lifetime card, where it
/// captions the figures it was always talking about, and the headline over it
/// was the sentence that made the screen read as broken.
class _LogPlaceholder extends StatelessWidget {
  const _LogPlaceholder();

  static const int _rows = 2;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (int i = 0; i < _rows; i++)
          RunRow(
            // The real thumbnail, given the route it does not have. It draws
            // its own "no route" state, the one a treadmill run gets.
            thumbnail: const RouteThumbnail(points: <RunPoint>[]),
            last: i == _rows - 1,
            // The quietest grey text may be. The second row was faded under
            // it, to 3.4 to 1.
            detail: Text(
              'Date  ·  time  ·  pace',
              style: AppType.text(15, color: AppColors.textLabel),
            ),
            figure: _figure(null),
          ),
      ],
    );
  }
}
