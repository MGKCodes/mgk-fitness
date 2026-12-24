import 'package:flutter/material.dart';
import 'package:mgk_units/mgk_units.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../core/ago.dart';
import '../domain/plan_shape.dart';
import '../domain/planned_movement.dart';
import '../domain/standing_plan.dart';

/// The plan: the week at a glance, and one day open at a time.
///
/// ## Overview first, details on demand
///
/// The first version of this listed every movement of every day — twelve rows,
/// twelve role labels and twelve swap icons on a four-day plan — so the one
/// question it exists to answer, *what does my week look like*, could only be
/// answered by scrolling and remembering. It also printed today's session twice,
/// once in the Today card and again in the day card underneath it.
///
/// This follows the ordinary information-design answer instead: an overview you
/// can take in at once, then detail for the thing you pointed at. The week strip
/// is seven days including rest, because rest is part of the shape of a week and
/// leaving it out was why Wednesday did not exist. Tapping a day opens it; only
/// one is ever open, so the screen has a fixed size no matter how many movements
/// a day holds.
///
/// ## What is deliberately absent
///
/// No week number, no "week 3 of 12", no countdown. Those are marathon ideas
/// and they only mean something when there is a race to count toward. What is
/// here instead is what a lifter opens this screen for on the way to the gym:
/// what am I doing today, what did I lift last time, and is anything going
/// stale.
///
/// **And no Start (R8).** Today's session starts from Track, which is where
/// every session starts; this screen said "Start today's workout" too, and the
/// same session had two front doors that could disagree. Today links to Track.
/// Any other day offers *Do it today*, which puts that session on Track for
/// today, and leads with the calendar rather than a Today card above it.
class StandingPlanSurface extends StatefulWidget {
  const StandingPlanSurface({
    super.key,
    required this.plan,
    required this.today,
    this.checkedAt,
    this.offline = false,
    this.massUnit = MassUnit.kilograms,
    this.onGoToTrack,
    this.onDoToday,
    this.movedDay,
    this.onSwap,
    this.onChangeSplit,
    this.onEditDay,
    this.onEditWeek,
    this.isBuilding = false,
  });

  final StandingPlan plan;
  final DateTime today;

  /// When the server last gave this plan. Null says nothing: a preview, or a
  /// plan that never came from a server.
  final DateTime? checkedAt;

  /// The latest attempt to reach the server failed, so this is the copy saved
  /// on the phone (#2). Said under the name, because a week read at the gym
  /// with no signal should not pass for one just checked.
  final bool offline;

  final MassUnit massUnit;

  /// Goes to Track, where today's session starts.
  final VoidCallback? onGoToTrack;

  /// Brings another day's session forward to today (R8, O4). A choice on this
  /// phone for one day; the plan is not edited.
  final ValueChanged<String>? onDoToday;

  /// The day already brought forward to today, if one is.
  final String? movedDay;

  /// "I have no cable machine." The same mechanism SwapSheet already runs for a
  /// live session, reached from the plan instead.
  final void Function(MovementSlot)? onSwap;

  /// **A plan can be replaced whenever somebody wants.** It never expires on
  /// them; it changes when they ask. Those are different things, and the second
  /// one needs a door.
  final VoidCallback? onChangeSplit;

  /// Opens a day's workout to be edited, by the day's name. A day is a saved
  /// workout, so this is the workout's own editor; a day a coach built
  /// becomes a workout on the way in. Null hides it.
  final ValueChanged<String>? onEditDay;

  /// Opens the week to be rearranged: which workout falls on which day.
  final VoidCallback? onEditWeek;

  /// A replacement is being built. The door stays on screen and says so,
  /// rather than vanishing for the minute the coach takes.
  final bool isBuilding;

  @override
  State<StandingPlanSurface> createState() => _StandingPlanSurfaceState();
}

class _StandingPlanSurfaceState extends State<StandingPlanSurface> {
  /// Opens on today, which is the day somebody came here about.
  late int _open = widget.today.weekday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plan = widget.plan;
    final todayName = plan.dayFor(widget.today);
    final openDay = plan.week.firstWhere((d) => d.weekday == _open).day;
    final openSlots = openDay == null
        ? const <MovementSlot>[]
        : plan.slots[openDay] ?? const <MovementSlot>[];

    return PhotoBackdrop(
      image: 'assets/images/backgrounds/hero_home.webp',
      scrim: ScrimStrength.grounded,
      child: SafeArea(
        // The list runs on behind the tabs and clears them at its end.
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xl,
            AppSpacing.lg,
            AppSpacing.xxl * 2 + MediaQuery.paddingOf(context).bottom,
          ),
          children: <Widget>[
            const SectionLabel('Your plan'),
            const SizedBox(height: 4),
            Text(plan.name, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 2),
            Text(
              // No end date, so the only honest thing to say about time is how
              // long it has been going.
              plan.startedAt == null
                  ? '${plan.weekdays.length} days a week'
                  : '${plan.weekdays.length} days a week · running since '
                        '${_month(plan.startedAt!)}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (_synced() case final synced?) ...<Widget>[
              const SizedBox(height: 2),
              Text(
                synced,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: widget.offline
                      ? AppColors.textSecondary
                      : AppColors.textTertiary,
                ),
              ),
            ],

            // ---- The week, first: this screen is the calendar --------------
            const SizedBox(height: AppSpacing.xl),
            const SectionLabel('The week'),
            const SizedBox(height: AppSpacing.sm),
            _WeekStrip(
              week: plan.week,
              today: widget.today.weekday,
              open: _open,
              onTap: (d) => setState(() => _open = d),
            ),

            // ---- Detail, for the day pointed at --------------------------
            const SizedBox(height: AppSpacing.lg),
            _DayDetail(
              weekday: _open,
              day: openDay,
              slots: openSlots,
              massUnit: widget.massUnit,
              onSwap: widget.onSwap,
              isToday: _open == widget.today.weekday,
              todayIs: widget.movedDay ?? todayName,
              movedDay: widget.movedDay,
              onGoToTrack: widget.onGoToTrack,
              onDoToday: widget.onDoToday,
              onEdit: openDay == null || widget.onEditDay == null
                  ? null
                  : () => widget.onEditDay!(openDay),
            ),

            // ---- Things to read about the plan ---------------------------
            const SizedBox(height: AppSpacing.xl),
            const SectionLabel('How it is going'),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: StatBlock(
                      label: 'a week',
                      value: '${plan.weekdays.length}',
                    ),
                  ),
                  Expanded(
                    child: StatBlock(
                      label: 'movements',
                      value: '${plan.slots.values.expand((s) => s).length}',
                    ),
                  ),
                  Expanded(
                    child: StatBlock(
                      label: 'gone stale',
                      value: '${plan.stalled.length}',
                    ),
                  ),
                ],
              ),
            ),

            // What the app would say about the week, said once and left with
            // the lifter. These refused a plan outright until the plan could
            // be somebody's own.
            if (PlanShape.notes(plan) case final notes
                when notes.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.lg),
              const SectionLabel('Worth knowing'),
              const SizedBox(height: AppSpacing.sm),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (final (i, note) in notes.indexed)
                      Padding(
                        padding: EdgeInsets.only(
                          top: i == 0 ? 0 : AppSpacing.md,
                        ),
                        child: Text(
                          note,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],

            // A week the lifter put together has no reason to give them for
            // it: they know why. Only a coach's plan says why.
            if (plan.rationale != null || !plan.hasWorkouts) ...<Widget>[
              const SizedBox(height: AppSpacing.lg),
              const SectionLabel('Why this split'),
              const SizedBox(height: AppSpacing.sm),
              AppCard(
                child: Text(
                  plan.rationale ??
                      'Built around the days you train and the kit you have.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                    height: 1.45,
                  ),
                ),
              ),
            ],

            // Two ways to change it, named for who does the changing. They
            // were one button, "Change the split", which only ever meant
            // answering the coach's questions again for a whole new plan.
            if (widget.onEditWeek != null) ...<Widget>[
              const SizedBox(height: AppSpacing.lg),
              AppOutlinedButton(
                label: 'Change your week',
                icon: Icons.calendar_today_outlined,
                onPressed: widget.isBuilding ? null : widget.onEditWeek,
              ),
            ],
            if (widget.isBuilding) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              const AppOutlinedButton(
                label: 'Building your new plan…',
                onPressed: null,
              ),
            ] else if (widget.onChangeSplit != null) ...<Widget>[
              SizedBox(
                height: widget.onEditWeek != null
                    ? AppSpacing.sm
                    : AppSpacing.lg,
              ),
              AppOutlinedButton(
                label: 'Ask the coach for a new plan',
                onPressed: widget.onChangeSplit,
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// The sync line, or null for none.
  String? _synced() {
    final at = widget.checkedAt;
    if (widget.offline) {
      return at == null
          ? 'Offline. Showing the plan saved on this phone.'
          : 'Offline. Showing the plan saved on this phone '
                '${roughlyAgo(at, widget.today)}.';
    }
    return at == null ? null : 'Synced ${roughlyAgo(at, widget.today)}';
  }

  static String _month(DateTime d) => const <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ][d.month - 1];
}

/// Seven days, rest included, in one row.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.week,
    required this.today,
    required this.open,
    required this.onTap,
  });

  final List<({int weekday, String? day})> week;
  final int today;
  final int open;
  final ValueChanged<int> onTap;

  static const List<String> _initials = <String>[
    'M',
    'T',
    'W',
    'T',
    'F',
    'S',
    'S',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: <Widget>[
        for (final d in week)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: PressScale(
                scale: 0.94,
                child: InkWell(
                  onTap: () => onTap(d.weekday),
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      color: d.weekday == open
                          ? AppColors.elevated
                          : Colors.transparent,
                      // Today is outlined even when another day is open, so
                      // pointing at Friday never loses where you actually are.
                      border: Border.all(
                        color: d.weekday == today
                            ? AppColors.textSecondary
                            : Colors.transparent,
                      ),
                    ),
                    child: Column(
                      children: <Widget>[
                        Text(
                          _initials[d.weekday - 1],
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.textTertiary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        // A dot for rest, an initial for a training day. The
                        // shape of the week is readable without reading a word.
                        Text(
                          d.day == null ? '·' : d.day![0],
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: d.day == null
                                ? AppColors.textTertiary
                                : AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// One day, opened.
class _DayDetail extends StatelessWidget {
  const _DayDetail({
    required this.weekday,
    required this.day,
    required this.slots,
    required this.massUnit,
    required this.onSwap,
    required this.isToday,
    required this.todayIs,
    required this.movedDay,
    required this.onGoToTrack,
    required this.onDoToday,
    this.onEdit,
  });

  /// Opens this day's workout to be edited. Null hides it.
  final VoidCallback? onEdit;

  final int weekday;
  final String? day;
  final List<MovementSlot> slots;
  final MassUnit massUnit;
  final void Function(MovementSlot)? onSwap;

  /// Whether this is today's column.
  final bool isToday;

  /// The session that is today's, by the calendar or brought forward.
  final String? todayIs;

  final String? movedDay;
  final VoidCallback? onGoToTrack;
  final ValueChanged<String>? onDoToday;

  static const List<String> _names = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                isToday ? 'Today' : _names[weekday - 1],
                style: theme.textTheme.titleMedium,
              ),
              const Spacer(),
              Text(
                day ?? 'Rest',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          ..._action(context),
          if (day == null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                'No session on this day.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.textTertiary,
                ),
              ),
            ),
          for (final s in slots)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(s.movement, style: theme.textTheme.bodyLarge),
                        const SizedBox(height: 2),
                        Text(
                          _under(s),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: s.hasStalled
                                ? AppColors.textSecondary
                                : AppColors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // The prescription, in the one rendering it has anywhere
                  // (design.md 4). It was on the session and not here, so the
                  // plan could not say how much of anything it asked for until
                  // a session had been started from it.
                  Padding(
                    padding: const EdgeInsets.only(left: AppSpacing.md),
                    child: Text(
                      PlannedMovement(
                        name: s.movement,
                        sets: s.sets,
                        reps: s.reps,
                      ).render(massUnit),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                  // Only where it is worth offering. Twelve swap icons made a
                  // rare corrective action the loudest thing on the screen; one
                  // on the slot that has actually gone stale is a
                  // recommendation.
                  if (onSwap != null && s.hasStalled)
                    AppTextButton(
                      label: 'Swap',
                      onPressed: () => onSwap!(s),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.textPrimary,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                ],
              ),
            ),
          // Under the movements, because it is them it changes.
          if (onEdit != null && day != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: Align(
                alignment: Alignment.centerLeft,
                child: AppTextButton(
                  label: 'Edit $day',
                  icon: Icons.edit_outlined,
                  onPressed: onEdit,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// What this day offers, under its name: nothing starts here (R8).
  List<Widget> _action(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: AppColors.textSecondary,
    );
    Widget link(String label, VoidCallback? onTap) => Align(
      alignment: Alignment.centerLeft,
      child: AppTextButton(
        label: label,
        icon: Icons.arrow_forward,
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
        ),
      ),
    );

    if (isToday) {
      final todays = todayIs;
      if (todays == null) {
        return <Widget>[
          const SizedBox(height: AppSpacing.xs),
          // A rest day is an answer: nothing is owed and nothing is behind.
          Text(
            'Nothing scheduled, and nothing owed. Log something anyway if you '
            'feel like it.',
            style: quiet,
          ),
        ];
      }
      return <Widget>[
        const SizedBox(height: AppSpacing.xs),
        Text(
          movedDay != null && movedDay != day
              ? '$todays is on Today, brought forward.'
              : '$todays is on Today, ready to start.',
          style: quiet,
        ),
        if (onGoToTrack != null) link('Go to Today', onGoToTrack),
      ];
    }
    final d = day;
    if (d == null) return const <Widget>[];
    if (d == movedDay) {
      return <Widget>[
        const SizedBox(height: AppSpacing.xs),
        Text('On Today.', style: quiet),
        if (onGoToTrack != null) link('Go to Today', onGoToTrack),
      ];
    }
    if (onDoToday == null) return const <Widget>[];
    return <Widget>[
      const SizedBox(height: AppSpacing.sm),
      Align(
        alignment: Alignment.centerLeft,
        child: AppOutlinedButton(
          label: 'Do it today',
          icon: Icons.today_outlined,
          onPressed: () => onDoToday!(d),
        ),
      ),
    ];
  }

  /// Last time's top set, or why there is not one. The role is only named when
  /// the slot is in trouble, where it explains what the replacement has to do;
  /// under every movement it was twelve lines of jargon nobody reads.
  String _under(MovementSlot s) {
    if (s.hasStalled) {
      return '${s.role} · not moved in ${s.sessionsAtSameTop} sessions';
    }
    if (!s.hasHistory) return 'first time';
    final top = Mass.kilograms(s.lastTopKg!).label(massUnit);
    return 'last time $top × ${s.lastTopReps}';
  }
}
