import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../../onboarding/domain/walkthrough_spot.dart';
import '../../planning/domain/standing_plan.dart';
import '../../stats/domain/training_stats.dart';
import '../../tracking/domain/session.dart';
import '../../tracking/presentation/today_words.dart';
import 'you_rows.dart';
import 'you_weeks.dart';
import 'you_words.dart';

/// **You** — the long view, and where settings live.
///
/// **Rebuilt for 3.0.0 in Lift's own look** (decision 0012). It leads with the
/// weight lifted in all, then the last four weeks as squares with the year
/// behind them, the figures that sum the log up as tiles, the way to progress
/// photos, and the rest as rows: records, the lifts trained most, the recent
/// sessions.
///
/// Everything here is a fold over the log rather than a stored counter. Nothing
/// to migrate, nothing to get out of step, and deleting a session corrects every
/// figure at once.
///
/// **An empty log does not empty the screen.** Every heading is there either
/// way, with words where a figure has no value yet and one sentence saying
/// what will build there. The labels are the point: they say what this becomes.
class ProfileSurface extends StatelessWidget {
  const ProfileSurface({
    super.key,
    this.log = const <Session>[],
    this.plan,
    this.massUnit = MassUnit.kilograms,
    this.now,
    this.onOpenSettings,
    this.onOpenPhotos,
    this.onOpenSession,
    this.onOpenHistory,
    this.onOpenMovement,
  });

  /// Opens a movement's stats from the most-trained rows, which is where its
  /// best lives. Null leaves the rows as text.
  final ValueChanged<String>? onOpenMovement;

  /// Opens a session from the log — to read it, edit it, delete it.
  final ValueChanged<Session>? onOpenSession;

  /// Every session, grouped by week (F16). Null hides *See all*.
  final VoidCallback? onOpenHistory;

  /// Finished sessions, newest first.
  final List<Session> log;

  /// The plan Today and Plan show, so the days it has left are on the weeks
  /// here. Null marks none.
  final StandingPlan? plan;

  /// What the lifter works in. Every figure here honours it, so this tab and
  /// the session screen cannot report the same training in two units.
  final MassUnit massUnit;

  /// Injected so a test can pin the clock: the streak and the weeks both have
  /// a today-shaped edge.
  final DateTime? now;

  final VoidCallback? onOpenSettings;

  /// Opens progress photos. Null hides the button rather than showing an inert
  /// one.
  final VoidCallback? onOpenPhotos;

  /// How many sessions the log shows before *See all*, which has a screen of
  /// its own for every session, grouped by week.
  static const int recent = 5;

  @override
  Widget build(BuildContext context) {
    final clock = now ?? DateTime.now();
    final finished = <Session>[
      for (final s in log)
        if (!s.isInProgress) s,
    ];
    final stats = TrainingStats.from(finished, now: clock);
    final photos = onOpenPhotos;

    return Material(
      color: AppColors.ground,
      child: SafeArea(
        // The page runs on behind the tabs and clears them at its end.
        bottom: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.xs,
            AppSpacing.screen,
            AppSpacing.xxl + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _Title(onOpenSettings: onOpenSettings),
              Entrance(
                child: _Lead(stats: stats, unit: massUnit),
              ),
              const SizedBox(height: AppSpacing.xl),
              Entrance(
                index: 1,
                child: YouWeeks(
                  sessions: finished,
                  now: clock,
                  unit: massUnit,
                  plan: plan,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Entrance(index: 2, child: _Tiles(stats: stats)),
              if (photos != null) ...<Widget>[
                const SizedBox(height: AppSpacing.lg),
                Entrance(
                  index: 3,
                  child: SlabButton(
                    label: 'Progress photos',
                    filled: false,
                    onPressed: photos,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'One a week, same spot, same light.',
                  textAlign: TextAlign.center,
                  style: LiftType.text(
                    14,
                    color: AppColors.textLabel,
                    height: 1.35,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xxl),
              Entrance(
                index: 4,
                child: YouRecords(sessions: finished, unit: massUnit),
              ),
              const SizedBox(height: AppSpacing.xxl),
              Entrance(
                index: 5,
                child: YouMostTrained(
                  rows: TrainingStats.byFrequency(finished).take(5).toList(),
                  onOpen: onOpenMovement,
                ),
              ),
              const SizedBox(height: AppSpacing.xxl),
              Entrance(
                index: 6,
                child: YouLog(
                  sessions: finished,
                  shown: recent,
                  unit: massUnit,
                  onOpen: onOpenSession,
                  onSeeAll: onOpenHistory,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The tab's name, and the way to settings.
class _Title extends StatelessWidget {
  const _Title({required this.onOpenSettings});

  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              child: const CapLabel('You', color: AppColors.textPrimary),
            ),
          ),
          if (onOpenSettings != null)
            // Where the walkthrough says sessions are backed up from. Moved
            // out by the button's own padding, so the gear meets the margin.
            Transform.translate(
              offset: const Offset(12, 0),
              child: WalkthroughTarget(
                id: WalkthroughSpot.settings,
                child: AppIconButton(
                  icon: Icons.settings_outlined,
                  tooltip: 'Settings',
                  color: AppColors.textSoft,
                  onPressed: onOpenSettings,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The figure the tab leads with: the weight lifted in all.
///
/// The one figure here that only ever goes up and is not said again lower
/// down. It counts up, because it is the number the screen is about.
///
/// Somebody whose every set is body weight has lifted no weight the app can
/// count, and leads with their sessions instead: a zero would call that
/// training nothing.
class _Lead extends StatelessWidget {
  const _Lead({required this.stats, required this.unit});

  final TrainingStats stats;
  final MassUnit unit;

  static const double _size = 88;

  @override
  Widget build(BuildContext context) {
    final sessions = stats.sessions;
    final volume = stats.totalVolume.inDisplayUnit(unit);

    final (Widget figure, String line) = switch ((sessions, volume)) {
      (0, _) => (
        const HeroFigure(
          'NOTHING YET',
          size: _size,
          semanticsLabel: 'Nothing logged yet',
        ),
        'Log your first session and your totals, records and streak will '
            'build here.',
      ),
      (_, <= 0) => (
        HeroFigure(
          '$sessions',
          size: _size,
          unit: sessions == 1 ? 'SESSION' : 'SESSIONS',
          semanticsLabel: countOf(sessions, 'session'),
        ),
        'Logged in all.',
      ),
      _ => (
        CountUp(
          value: volume,
          format: (v) => volumeFigure(v, unit).figure,
          builder: (text, _) => HeroFigure(
            text,
            size: _size,
            unit: _written(volume).toUpperCase(),
            // The whole of it from the start, not the count on its way.
            semanticsLabel:
                '${volumeFigure(volume, unit).figure} ${_said(volume)}',
          ),
        ),
        'Lifted in all.',
      ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        figure,
        const SizedBox(height: AppSpacing.sm),
        Text(
          line,
          style: LiftType.text(
            15,
            weight: LiftType.semi,
            color: AppColors.textSoft,
            height: 1.35,
          ),
        ),
      ],
    );
  }

  /// `tonnes` in full: a T on its own, in capitals, is not a unit anybody
  /// reads.
  String _written(double volume) =>
      volumeFigure(volume, unit).tonnes ? 'tonnes' : unit.suffix;

  String _said(double volume) => volumeFigure(volume, unit).tonnes
      ? 'tonnes'
      : unit == MassUnit.pounds
      ? 'pounds'
      : 'kilograms';
}

/// Sessions, time and streak, over the whole log.
class _Tiles extends StatelessWidget {
  const _Tiles({required this.stats});

  final TrainingStats stats;

  @override
  Widget build(BuildContext context) {
    final empty = stats.sessions == 0;
    final weeks = stats.currentWeekStreak;
    final time = stats.totalTime;

    final sessions = FigureTile(
      label: 'Sessions',
      figure: empty ? 'None' : '${stats.sessions}',
      semanticsLabel: empty ? 'Sessions, none yet' : null,
    );
    // `305 h`, or `47:20` under an hour. The unit is set apart from it.
    final total = time.totalHours.split(' ');
    final length = FigureTile(
      label: 'Time',
      figure: empty ? 'None' : total.first,
      unit: empty || total.length < 2 ? null : total.last,
      semanticsLabel: empty
          ? 'Time, none yet'
          : 'Time, ${time.inHours > 0 ? countOf(time.inHours, 'hour') : countOf(time.inMinutes, 'minute')}',
    );
    final streak = FigureTile(
      label: 'Streak',
      figure: weeks <= 0 ? 'None' : '$weeks',
      unit: weeks <= 0 ? null : 'wk',
      semanticsLabel: weeks <= 0
          ? 'Streak, none'
          : 'Streak, ${countOf(weeks, 'week')}',
    );

    Widget row(List<Widget> tiles) => Row(
      children: <Widget>[
        for (final (i, tile) in tiles.indexed) ...<Widget>[
          if (i > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(child: tile),
        ],
      ],
    );

    // Three across would shrink large text back to the size it was.
    if (isLargeText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          row(<Widget>[sessions, length]),
          const SizedBox(height: AppSpacing.sm),
          streak,
        ],
      );
    }
    return row(<Widget>[sessions, length, streak]);
  }
}
