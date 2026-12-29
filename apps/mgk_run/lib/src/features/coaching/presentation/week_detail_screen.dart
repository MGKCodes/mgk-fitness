import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../data/adaptation_service.dart';
import '../domain/pace_model.dart';
import '../domain/prescribed_distance.dart';
import '../domain/race_day.dart';
import '../domain/runner_profile.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import 'column_text.dart';
import 'plan_page_bar.dart';
import 'plan_words.dart';
import 'session_labels.dart';
import 'session_steps_table.dart';
import 'week_adjust_sheet.dart';

/// One week's sessions, Monday to Sunday, each with its steps and their
/// **deterministic** paces (derived in Dart from the runner's time trial, never
/// by the model). Off days read as rest. A provisional week (filled from the
/// skeleton) says so.
class WeekDetailScreen extends StatefulWidget {
  const WeekDetailScreen({
    super.key,
    required this.week,
    required this.slot,
    required this.paces,
    this.focusedWeekday,
    this.adaptation,
    this.profile,
    this.onRevised,
    this.unit = UnitSystem.metric,
    this.beforeAdjust,
    this.raceDay,
    this.weekStart,
  });

  final TrainingWeek week;
  final SkeletonWeek slot;
  final TrainingPaces paces;

  /// The race, when it falls in this week.
  final RaceDayEntry? raceDay;

  /// The Monday this week begins on, so each day carries its date as it does
  /// on the Plan tab. Null draws the weekdays alone, which is right for a
  /// preview of a week that has no dates yet.
  final DateTime? weekStart;

  /// The day the runner arrived on (1=Mon..7=Sun), when they opened the week by
  /// tapping one. That day is scrolled into view and lifted.
  ///
  /// Optional: opening the week as a whole — from the plan arc, or a preview —
  /// passes nothing and every day reads the same, which is correct. Out-of-range
  /// values are ignored rather than asserted; a bad weekday should cost the
  /// emphasis, not the screen.
  final int? focusedWeekday;

  /// When both are provided, an "Adjust" action lets the runner revise the week
  /// from a natural-language request. Null hides it (e.g. a static preview).
  final AdaptationService? adaptation;
  final RunnerProfile? profile;

  /// Persists an approved revision. Without it the revised week lives only in
  /// this route's state and dies when the runner closes the screen, so the
  /// revision is awaited before the screen claims the week was updated.
  final Future<void> Function(TrainingWeek revised)? onRevised;

  final UnitSystem unit;

  /// Asked before the adjust sheet opens, which it does only on a yes.
  ///
  /// What is typed into that sheet goes to the coach with the week and the
  /// profile, so this is one of the ways into the coach and asks what the
  /// others ask. Null asks nothing, which is what a test of this screen alone
  /// wants.
  final Future<bool> Function()? beforeAdjust;

  @override
  State<WeekDetailScreen> createState() => _WeekDetailScreenState();
}

class _WeekDetailScreenState extends State<WeekDetailScreen> {
  late TrainingWeek _week = widget.week;

  /// Marks the focused row so it can be scrolled to. Held for the life of the
  /// state: the focus is where the runner came *from* and does not move.
  final GlobalKey _focusedKey = GlobalKey();

  bool get _canAdjust => widget.adaptation != null && widget.profile != null;

  /// The focused weekday, or null when there isn't a valid one.
  int? get _focused {
    final day = widget.focusedWeekday;
    return day != null && day >= DateTime.monday && day <= DateTime.sunday
        ? day
        : null;
  }

  @override
  void initState() {
    super.initState();
    if (_focused != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealFocusedDay());
    }
  }

  /// Brings the tapped day into view. Sunday sits below the fold on a small
  /// phone, so without this the screen would open on Monday and the runner
  /// would have to hunt for the day they just tapped.
  void _revealFocusedDay() {
    final target = _focusedKey.currentContext;
    if (!mounted || target == null) return;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    Scrollable.ensureVisible(
      target,
      duration: still ? Duration.zero : AppMotion.base,
      curve: AppMotion.entrance,
      // Above centre: the tapped day, and enough of the days around it to keep
      // the runner's place in the week.
      alignment: 0.3,
    );
  }

  Future<void> _openAdjust() async {
    final gate = widget.beforeAdjust;
    if (gate != null && !await gate()) return;
    if (!mounted) return;
    final revised = await WeekAdjustSheet.show(
      context,
      adaptation: widget.adaptation!,
      week: _week,
      slot: widget.slot,
      profile: widget.profile!,
      unit: widget.unit,
    );
    if (revised == null || !mounted) return;

    // Persist before showing the revision, so the screen never displays — or
    // confirms — a change that isn't on disk.
    final persist = widget.onRevised;
    if (persist != null) {
      try {
        await persist(revised);
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Couldn’t save that change. The week is unchanged.'),
          ),
        );
        return;
      }
      if (!mounted) return;
    }

    setState(() => _week = revised);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Week updated.')));
  }

  @override
  Widget build(BuildContext context) {
    final int? focused = _focused;
    return Scaffold(
      backgroundColor: AppColors.ground,
      appBar: planPageBar(
        'Week ${widget.slot.index} · '
        '${widget.raceDay != null ? 'Race week' : phaseLabel(widget.slot.phase)}',
        actions: <Widget>[
          if (_canAdjust)
            AppIconButton(
              icon: Icons.tune,
              tooltip: 'Adjust this week',
              onPressed: _openAdjust,
            ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        // A Column rather than a ListView: seven days are cheap to build at
        // once, and a lazy list leaves the off-screen one unbuilt, so the one
        // day that most needs scrolling to would have no context to scroll to.
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            top: AppSpacing.sm,
            bottom: AppSpacing.xxl + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_week.provisional)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    0,
                    AppSpacing.screen,
                    AppSpacing.md,
                  ),
                  child: Text(
                    'Provisional week, filled from your plan. It will refine '
                    'as your coach catches up.',
                    style: AppType.body,
                  ),
                ),
              // The week assembles a day at a time.
              for (int day = 1; day <= 7; day++)
                Entrance(
                  index: day - 1,
                  child: _Day(
                    key: day == focused ? _focusedKey : null,
                    weekday: day,
                    date: widget.weekStart == null
                        ? null
                        : addDays(widget.weekStart!, day - 1),
                    // The day's strength session too: it is not a rest day.
                    session: _week.sessionOn(day),
                    race: widget.raceDay?.weekday == day
                        ? widget.raceDay
                        : null,
                    paces: widget.paces,
                    unit: widget.unit,
                    focused: day == focused,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One day: its name, what is on it and how far, and the steps under it.
class _Day extends StatelessWidget {
  const _Day({
    super.key,
    required this.weekday,
    required this.session,
    required this.race,
    required this.paces,
    required this.unit,
    required this.focused,
    this.date,
  });

  final int weekday;
  final DateTime? date;
  final PlannedSession? session;

  /// The race, when this is its day: the one day that is not a prescription.
  final RaceDayEntry? race;
  final TrainingPaces paces;
  final UnitSystem unit;

  /// The day the runner tapped to get here. See
  /// [WeekDetailScreen.focusedWeekday].
  final bool focused;

  @override
  Widget build(BuildContext context) {
    final RaceDayEntry? race = this.race;
    final PlannedSession? run = race == null ? session : null;
    final bool isRest = run == null && race == null;

    final String name = race != null
        ? 'Race day'
        : run != null
        ? sessionName(run)
        : 'Rest';
    final String distance = race != null
        ? race.distanceLabel(unit)
        : run != null && run.kind.isRun
        ? formatPrescribed(run.distanceMeters, unit)
        : '';
    final String under = race != null
        ? raceLines(race, after: ', on your time trial') ?? ''
        : run != null && run.steps.isEmpty
        // No steps to say it: a day already run before sessions had them.
        ? _target(run.kind)
        : '';

    final Widget day = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: <Widget>[
              RuledCell.label(
                // The width the Plan tab gives the same words.
                date == null ? 48 : 66,
                ColumnText(
                  Text(
                    date == null
                        ? weekdayName(weekday)
                        : '${weekdayName(weekday)} ${date!.day}',
                    style: AppType.text(
                      15,
                      weight: focused ? FontWeight.w600 : FontWeight.w500,
                      color: focused
                          ? AppColors.textPrimary
                          : AppColors.textLabel,
                    ),
                  ),
                ),
              ),
              RuledCell(
                Text(
                  name,
                  style: AppType.text(
                    17,
                    weight: isRest ? FontWeight.w500 : FontWeight.w600,
                    color: isRest ? AppColors.textLabel : AppColors.textPrimary,
                  ),
                ),
              ),
              RuledCell.end(
                76,
                Text(
                  distance,
                  style: AppType.text(17, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        if (under.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Text(under, style: AppType.body),
          ),
        if (run != null && run.steps.isNotEmpty) ...<Widget>[
          SessionStepsTable(session: run, unit: unit),
          const SizedBox(height: AppSpacing.md),
        ],
      ],
    );

    // Lifted out of the page as the table's own highlighted row is: a soft
    // fill, wider than the rest so its text still lines up with theirs.
    final Widget placed = Container(
      margin: EdgeInsets.fromLTRB(
        AppSpacing.screen - RuledTable.bleed,
        0,
        AppSpacing.screen - RuledTable.bleed,
        AppSpacing.xs,
      ),
      padding: const EdgeInsets.symmetric(horizontal: RuledTable.bleed),
      decoration: focused
          ? const BoxDecoration(
              color: AppColors.rowHighlight,
              borderRadius: AppRadius.controlAll,
            )
          : null,
      child: day,
    );
    if (!focused) return placed;
    // Emphasis that only exists in pixels is emphasis a screen reader never
    // hears. Merged so the day is announced as one thing that is selected.
    return MergeSemantics(child: Semantics(selected: true, child: placed));
  }

  String _target(SessionKind kind) {
    final Pace? pace = paceFor(kind, paces);
    return pace == null ? '' : 'target ${pace.format(unit)}';
  }
}
