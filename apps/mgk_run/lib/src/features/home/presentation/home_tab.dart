import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../../coaching/data/plan_repository.dart';
import '../../coaching/domain/stored_plan.dart' show daysBetweenDates, mondayOf;
import '../../coaching/domain/training_history.dart';
import '../../coaching/domain/week_progress.dart';
import '../../coaching/domain/training_plan.dart';
import '../../coaching/presentation/session_labels.dart';
import '../../profile/domain/runner_stats.dart';
import '../../onboarding/domain/walkthrough_script.dart' show TourSpot;
import '../../recording/domain/run_summary.dart';
import '../../coaching/domain/race_day.dart';
import 'home_section.dart';
import 'home_today_tile.dart';
import 'home_week_strip.dart';
import 'home_week_tile.dart';
import '../../coaching/domain/coach_access.dart';
import 'home_last_run.dart';
import 'today_coach_line.dart';
import 'training_charts.dart';

/// The Today tab: what is on today over a photograph, and under it where the
/// week stands, the last run and the weeks behind it.
///
/// **The first screen answers one question.** The date, the day's session with
/// its steps, the button that starts it, the coach's line and the week at a
/// glance fill it. Everything else is a scroll away.
///
/// ## What decides whether a section exists
///
/// **A section earns its place by being true for every runner every day.**
/// Today is always a day, the week is always a week, and a runner always has a
/// log, even an empty one. None of them needs a plan to have an answer
/// ([ADR-0019](../../../../docs/decisions/0019-onboarding-is-two-moments.md)).
/// What is about something a runner may never have stays conditional: a missed
/// session needs a plan to have missed anything, and the chart needs a history
/// to plot.
///
/// Nothing administrative appears here. An email address and a sign-out button
/// are settings.
class HomeTab extends StatelessWidget {
  const HomeTab({
    super.key,
    required this.onRecord,
    this.onStartSession,
    required this.onOpenPlan,
    this.today,
    this.thisWeek,
    this.outcomes = const <int, DayOutcome>{},
    this.volumes = const <WeekVolume>[],
    this.consistency = const <List<RunDay>>[],
    this.lastRunAgainst,
    this.access = CoachAccess.free,
    this.onUpgrade,
    this.standing,
    this.stats = RunnerStats.empty,
    this.lastRun,
    this.ranMeters = const <int, double>{},
    this.daysToRace,
    this.hasRuns = false,
    this.missed,
    this.onAskCoach,
    this.onPutToCoach,
    this.coachIsOff = false,
    this.coachLine,
    this.onAddTreadmillRun,
    this.onCloseRace,
    this.onOpenRun,
    this.unit = UnitSystem.metric,
    this.now,
  });

  /// Starts tracking a run — the one input that cannot be a sentence, and so
  /// the only physical action left on this screen (ADR-0017).
  final VoidCallback onRecord;

  /// Switches to the Plan tab.
  final VoidCallback onOpenPlan;

  /// Today's prescribed session, when a plan exists.
  final TodayView? today;

  /// This week's sessions, drawn as a ribbon inside the week tile so the runner
  /// can see where in the week they are without leaving Home.
  final TrainingWeek? thisWeek;

  /// What became of each prescribed day this week, derived from the run log.
  final Map<int, DayOutcome> outcomes;

  /// Weekly distance for the volume chart, oldest first.
  final List<WeekVolume> volumes;

  /// Starts today's prescribed session, with the prescription attached so the
  /// in-run screen can count down what is left of it.
  ///
  /// Null falls back to [onRecord], which is right for every caller that has no
  /// plan to start: a free run and "the session" are the same run when there is
  /// no session.
  final VoidCallback? onStartSession;

  /// What the coach asked for on the day of [lastRun], when it answered a
  /// session. Null for an unplanned run, for a runner with no plan, and for a
  /// run that matched nothing — and all three mean the same thing here: there
  /// is no comparison to draw, bought or not.
  final PlannedAgainst? lastRunAgainst;

  /// Whether the coach's reading of a run is paid for.
  ///
  /// Defaults to [CoachAccess.free] because that is the direction a mistake
  /// has to fall (ADR-0014), and because nothing sets the other value yet.
  final CoachAccess access;

  /// Opens whatever explains what a coach adds. Null hides the offer rather
  /// than showing a control that does nothing.
  final VoidCallback? onUpgrade;

  /// Did-you-run, by day, for the week strip. Its **last row is the
  /// current week**, which is what the week tile draws for a runner with no
  /// plan — the same derivation serving both, rather than a second one that
  /// could disagree with the grid a few hundred pixels below it.
  final List<List<RunDay>> consistency;

  /// Where this week stands against what was asked.
  final WeekStanding? standing;

  /// Lifetime totals and bests, for the tiles that hold them open.
  final RunnerStats stats;

  /// The newest run on record. Drives "have they run today" and the last-run
  /// tile; null for a runner who has not recorded one.
  final RunSummary? lastRun;

  /// What was run on each weekday of this week, for the days that have a run.
  final Map<int, double> ranMeters;

  /// Whole days until the race the plan is aimed at. Null for a plan with no
  /// race, and for a runner with no plan.
  final int? daysToRace;

  /// Whether the runner has ever recorded a run. Decides whether they are new
  /// enough to want the explainer, and whether the charts have anything to
  /// plot.
  final bool hasRuns;

  /// What to raise about days that went by without a run, if anything.
  final MissedPrompt? missed;

  /// Puts a sentence to the coach on the runner's behalf. Every answer Home
  /// offers to a missed day goes through here rather than writing anything
  /// itself.
  final void Function(String opener)? onAskCoach;

  /// Opens the coach with a question written and not sent: what the coach's
  /// line does. Null draws no line.
  final void Function(String question)? onPutToCoach;

  /// See [TodayCoachLine.isOff].
  final bool coachIsOff;

  /// What the coach wrote about today, in place of the session's own purpose.
  /// Null while there is nothing. The one line a rest day can have.
  final String? coachLine;

  /// Opens the add-a-run form, already set to Treadmill. Null when there is
  /// nowhere to write a run.
  final VoidCallback? onAddTreadmillRun;

  /// Opens the flow that records what they ran on race day and ends the plan.
  /// Null when the plan is not aimed at a date, or the race is not in view.
  final VoidCallback? onCloseRace;

  /// Opens a recorded run. Null hides the tap on the last-run tile rather than
  /// offering a target that does nothing.
  final void Function(RunSummary run)? onOpenRun;

  final UnitSystem unit;

  /// The clock, injectable so a test can pin the hour.
  ///
  /// One reading of it for the whole page, for the reason the shell gives about
  /// its own: an eyebrow and a session name that disagree about the time of day
  /// are worse than either being absent, and this page holds three surfaces
  /// that each used to call `DateTime.now()` for themselves.
  final DateTime? now;

  /// Whether today's tile is already showing [run].
  ///
  /// True only with no plan and a run recorded today, which is exactly when
  /// [HomeTodayTile] falls back to the log to answer the day.
  bool _todayAlreadyShows(RunSummary? run, DateTime at) {
    if (today != null || run == null) return false;
    final d = run.startedAt;
    return d.year == at.year && d.month == at.month && d.day == at.day;
  }

  /// The race the headline is about, when its day is one of this week's.
  RaceOutlook? _raceThisWeek(DateTime at) {
    final race = today?.race;
    if (race == null) return null;
    final day = daysBetweenDates(mondayOf(at), race.date);
    return day >= 0 && day < 7 ? race : null;
  }

  @override
  Widget build(BuildContext context) {
    final at = now ?? DateTime.now();
    final thisWeeksDays = consistency.isEmpty
        ? const <RunDay>[]
        : consistency.last;
    final ask = onAskCoach;
    final put = onPutToCoach;
    final session = today?.session;
    // On the race itself and after it, the day is not a session.
    final phase = today?.race?.phase;
    final sessionDay =
        session != null && (phase == null || phase == RacePhase.approaching);

    return _TodayPage(
      // The question a runner opens the app to answer, and the button with it.
      day: _EffortOpen(
        // A new session is one whose effort has not been opened.
        key: ValueKey<Object?>(session?.kind),
        builder: (effortOpen) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // The date belongs to the day, so the tour lights the two together.
            // Lit on its own, the tile left the date half under the tour's card.
            WalkthroughTarget(
              id: TourSpot.today,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _DateLine(at: at, countdown: _countdown()),
                  const SizedBox(height: 6),
                  Entrance(
                    index: 1,
                    child: HomeTodayTile(
                      now: at,
                      unit: unit,
                      today: today,
                      lastRun: lastRun,
                      outcomes: outcomes,
                      onFreeRun: onRecord,
                      onStartSession: onStartSession ?? onRecord,
                      onCloseRace: onCloseRace,
                      effortOpen: effortOpen,
                    ),
                  ),
                ],
              ),
            ),
            // **One thing from the coach at a time.** A missed session is a
            // question that wants an answer, so it takes the place of the line
            // about today.
            if (missed != null && ask != null) ...<Widget>[
              const SizedBox(height: 18),
              Entrance(
                index: 2,
                child: _Missed(prompt: missed!, onAsk: ask),
              ),
            ] else if (put != null &&
                (sessionDay || coachLine != null)) ...<Widget>[
              Entrance(
                index: 2,
                // The line is the first sentence of what the effort says when it
                // is opened, so while that is open it would be on the screen
                // twice. A line the coach wrote, or that it is off, is not that
                // sentence and stays.
                child: ValueListenableBuilder<bool>(
                  valueListenable: effortOpen,
                  builder: (context, open, line) =>
                      open && coachLine == null && !coachIsOff
                      ? const SizedBox.shrink()
                      : line!,
                  child: Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.md),
                    child: TodayCoachLine(
                      session: session,
                      written: coachLine,
                      isOff: coachIsOff,
                      onTap: put,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Entrance(
              index: 3,
              child: WalkthroughTarget(
                id: TourSpot.week,
                child: HomeWeekStrip(
                  today: at.weekday,
                  unit: unit,
                  week: thisWeek,
                  race: _raceThisWeek(at),
                  outcomes: outcomes,
                  runDays: thisWeeksDays,
                  ranMeters: ranMeters,
                  onOpenPlan: onOpenPlan,
                ),
              ),
            ),
          ],
        ),
      ),
      below: <Widget>[
        HomeWeekTile(
          now: at,
          unit: unit,
          week: thisWeek,
          standing: standing,
          runDays: thisWeeksDays,
          onOpenPlan: onOpenPlan,
          onAddTreadmillRun: onAddTreadmillRun,
        ),
        // Skipped when the day above is already showing this run: with no
        // plan, a run recorded today *is* what today says, and drawing it
        // again is the same run twice on one screen.
        if (!_todayAlreadyShows(lastRun, at))
          LastRunCard(
            run: lastRun,
            unit: unit,
            against: lastRunAgainst,
            access: access,
            onOpenRun: onOpenRun,
            onUpgrade: onUpgrade,
          ),
        // What the app does with a run, for a runner with neither a run nor a
        // plan. The explainer itself lives on the Plan tab.
        if (today == null && !hasRuns) _FirstRun(onOpenPlan: onOpenPlan),
        // Absent until there is something to plot.
        if (hasRuns && volumes.isNotEmpty && standing != null)
          VolumeChart(weeks: volumes, standing: standing!, unit: unit),
      ],
    );
  }

  /// How long until the race, when there is one to count to.
  ///
  /// Inside the last ten days the race speaks for itself in the day below
  /// ([RaceOutlook]), and saying it here as well would be saying it twice.
  String? _countdown() {
    final days = daysToRace;
    if (days == null || days <= 1 || today?.race != null) return null;
    return '$days days to go';
  }
}

/// Keeps whether today's effort is explained, for the tile that opens it and
/// the coach's line under it, which gives way while it is open.
class _EffortOpen extends StatefulWidget {
  const _EffortOpen({super.key, required this.builder});

  final Widget Function(ValueNotifier<bool> effortOpen) builder;

  @override
  State<_EffortOpen> createState() => _EffortOpenState();
}

class _EffortOpenState extends State<_EffortOpen> {
  final ValueNotifier<bool> _open = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_open);
}

/// The tab's ground and its scroll: a photograph across the top, the day at
/// the foot of the first screen, and the rest under it.
class _TodayPage extends StatefulWidget {
  const _TodayPage({required this.day, required this.below});

  final Widget day;
  final List<Widget> below;

  @override
  State<_TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<_TodayPage> {
  static const ImageProvider _photo = AssetImage(
    'assets/images/backgrounds/summary.jpg',
  );

  /// The gap between the first screen's last line and the tabs. The shell
  /// fades the page out over the same distance (`ShellTabs`).
  static const double _aboveTabs = 18;

  static const double _betweenSections = 28;

  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);
    // Where the Coach tab's title row starts, so the top line does not move
    // from one tab to the next.
    final double top = math.max(MediaQuery.paddingOf(context).top - 10, 10);
    final double foot = IconTabBar.heightOf(context) + _aboveTabs;
    // The photograph at the screen's width, less the 246 in 390 of sky that
    // the approved design lifts off the top.
    final double photoHeight = screen.width * (1344 / 768 - 246 / 390);

    // Larger text puts the date's second line lower, over brighter mist, so
    // the dark behind it reaches further down.
    final double taller =
        ((MediaQuery.textScalerOf(context).scale(15) / 15 - 1) * 0.2).clamp(
          0.0,
          0.1,
        );

    return Material(
      color: AppColors.groundPhoto,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          // It goes up with the page, so words never scroll over it, and stays
          // put when the page is pulled down past its top.
          AnimatedBuilder(
            animation: _scroll,
            builder: (context, child) => Transform.translate(
              offset: Offset(
                0,
                _scroll.hasClients ? -math.max(0.0, _scroll.offset) : 0.0,
              ),
              child: child,
            ),
            child: PhotoGround(
              image: _photo,
              ground: AppColors.groundPhoto,
              height: photoHeight,
              alignment: Alignment.bottomCenter,
              scrim: <ScrimStop>[
                const (0, 0.6),
                (0.2 + taller, 0.5),
                (0.28 + taller, 0.08),
                const (0.52, 0.12),
                const (0.74, 0.86),
                const (1, 1),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.only(top: top),
            child: LayoutBuilder(
              builder: (context, box) {
                final double first = math.max(0, box.maxHeight - foot);
                return ListView(
                  controller: _scroll,
                  padding: EdgeInsets.only(bottom: foot),
                  // One child, so every section is built whether or not it is
                  // on the screen yet: there are five at most, and the tour
                  // has to find them.
                  children: <Widget>[
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        ConstrainedBox(
                          constraints: BoxConstraints(minHeight: first),
                          child: Column(
                            // The day sits at the foot of the first screen,
                            // and the photograph has the rest of it.
                            mainAxisAlignment: MainAxisAlignment.end,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              CustomPaint(
                                painter: _DayScrim(
                                  room: first,
                                  clearFrom: photoHeight * 0.6 - top,
                                  fade: photoHeight * 0.16,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    AppSpacing.screen,
                                    AppSpacing.lg,
                                    AppSpacing.screen,
                                    0,
                                  ),
                                  child: widget.day,
                                ),
                              ),
                            ],
                          ),
                        ),
                        for (final (int i, Widget section)
                            in widget.below.indexed) ...<Widget>[
                          const SizedBox(height: _betweenSections),
                          Entrance(index: 4 + i, child: section),
                        ],
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Darkens the photograph behind a day that is too tall to sit under it.
///
/// The photograph's own scrim is placed for the approved screen, where the
/// words start below the bright part. A long session, a small phone or large
/// text starts them higher, over the mist, where white text would not hold.
/// The further up they start, the stronger this is, until they stand across
/// the runner and little of the photograph is left behind them. At the
/// approved height it draws nothing.
class _DayScrim extends CustomPainter {
  const _DayScrim({
    required this.room,
    required this.clearFrom,
    required this.fade,
  });

  /// The height of the first screen the day stands at the foot of.
  final double room;

  /// How far down that screen the photograph is dark enough by itself.
  final double clearFrom;

  /// The distance above [clearFrom] at which this is [_overMist]. At twice it,
  /// the words have reached the runner and this is [_overRunner].
  final double fade;

  static const double _overMist = 0.66;
  static const double _overRunner = 0.9;
  static const double _lead = 56;

  @override
  void paint(Canvas canvas, Size size) {
    final double start = room - size.height;
    final double up = (clearFrom - start) / fade;
    final double strength =
        up.clamp(0.0, 1.0) * _overMist +
        (up - 1).clamp(0.0, 1.0) * (_overRunner - _overMist);
    if (strength == 0) return;
    final Rect area = Rect.fromLTRB(0, -_lead, size.width, size.height);
    canvas.drawRect(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            AppColors.groundPhoto.withValues(alpha: 0),
            AppColors.groundPhoto.withValues(alpha: strength),
            AppColors.groundPhoto.withValues(alpha: strength),
          ],
          stops: <double>[0, (_lead + AppSpacing.lg) / area.height, 1],
        ).createShader(area),
    );
  }

  @override
  bool shouldRepaint(_DayScrim old) =>
      old.room != room || old.clearFrom != clearFrom || old.fade != fade;
}

/// The date, and how long to the race when there is one.
///
/// **Over the session, not over the photograph.** It was two things at the top
/// corners of the screen: the date on the left and, on the right, the countdown
/// or else the time of day. On a phone they floated in the picture, belonging
/// to nothing, and "Evening" told a runner what their own window had. The date
/// is what the session is for, so it sits on it, and the photograph is left
/// alone.
class _DateLine extends StatelessWidget {
  const _DateLine({required this.at, required this.countdown});

  final DateTime at;
  final String? countdown;

  @override
  Widget build(BuildContext context) {
    final date = dayAndLongDate(at);
    final count = countdown;
    final style = AppType.text(
      14,
      weight: FontWeight.w500,
      color: AppColors.textSoft,
    );
    if (count == null) {
      return Semantics(header: true, child: Text(date, style: style));
    }
    final together = '$date  ·  $count';
    return LayoutBuilder(
      builder: (context, box) {
        // On one line with a dot between them, or on two with none: left to
        // wrap, the dot was the last thing on the first line.
        final measured = TextPainter(
          text: TextSpan(text: together, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final fits = measured.width <= box.maxWidth;
        measured.dispose();
        return Semantics(
          header: true,
          child: Text(fits ? together : '$date\n$count', style: style),
        );
      },
    );
  }
}

class _FirstRun extends StatelessWidget {
  const _FirstRun({required this.onOpenPlan});

  final VoidCallback onOpenPlan;

  @override
  Widget build(BuildContext context) => HomeSection(
    title: 'Once you run',
    child: RuledTable(
      inset: AppSpacing.screen,
      rows: <RuledRow>[
        _line(
          'Your route, pace and splits, every time',
          const Icon(Icons.route_outlined, size: 22, color: AppColors.textBody),
        ),
        _line(
          'Totals, records and your whole history in one place',
          const Icon(
            Icons.insights_outlined,
            size: 22,
            color: AppColors.textBody,
          ),
        ),
        _line(
          'A coach that answers questions about any of it',
          const CoachBadge(),
        ),
        RuledRow(
          height: 56,
          onTap: onOpenPlan,
          cells: <RuledCell>[
            RuledCell(
              Text(
                'Training for something? See how plans work',
                style: AppType.text(16, weight: FontWeight.w600, line: 22),
              ),
            ),
            const RuledCell.fit(
              Icon(Icons.chevron_right, size: 22, color: AppColors.textLabel),
            ),
          ],
        ),
      ],
    ),
  );

  static RuledRow _line(String text, Widget mark) => RuledRow(
    height: 52,
    cells: <RuledCell>[
      RuledCell.fit(
        Padding(
          padding: const EdgeInsets.only(right: AppSpacing.md),
          child: mark,
        ),
      ),
      RuledCell(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Text(
            text,
            style: AppType.text(15, color: AppColors.textBody, line: 21),
          ),
        ),
      ),
    ],
  );
}

/// A day that went by without a run, and the two things the runner can say
/// about it.
///
/// **Both answers are sentences, not writes.** It asks what a coach asks
/// first — did you actually miss it? — and hands either answer to the
/// conversation. Today changes nothing itself (ADR-0017).
class _Missed extends StatelessWidget {
  const _Missed({required this.prompt, required this.onAsk});

  final MissedPrompt prompt;
  final void Function(String opener) onAsk;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Row(
        children: <Widget>[
          const CoachBadge(),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              prompt.headline,
              style: AppType.text(16, weight: FontWeight.w500, line: 22),
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      Row(
        children: <Widget>[
          Expanded(child: _answer('I ran it', prompt.logOpener)),
          const SizedBox(width: 10),
          Expanded(child: _answer('Adjust', prompt.adjustOpener)),
        ],
      ),
    ],
  );

  /// Neither is the filled one: that is the button that starts today.
  Widget _answer(String label, String opener) => PillButton(
    label: label,
    kind: PillButtonKind.quietOnPhoto,
    size: PillButtonSize.compact,
    onPressed: () => onAsk(opener),
  );
}
