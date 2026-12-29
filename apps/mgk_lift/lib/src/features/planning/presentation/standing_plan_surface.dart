import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../core/ago.dart';
import '../../../design/design.dart';
import '../../stats/domain/training_stats.dart';
import '../../tracking/domain/progression.dart';
import '../../tracking/domain/session.dart';
import '../../tracking/domain/template_movement.dart';
import '../../tracking/presentation/today_opening.dart';
import '../../tracking/presentation/today_words.dart';
import '../domain/plan_shape.dart';
import '../domain/plan_week.dart';
import '../domain/standing_plan.dart';
import 'plan_day.dart';
import 'plan_week_sheet.dart';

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
/// can take in at once, then detail for the thing you pointed at. The week is a
/// sheet ([PlanWeekSheet]), a row to a day and a square to a lift, with rest
/// days on it because rest is part of the shape of a week. Pressing a day opens
/// it underneath ([PlanDay]), and only one is ever open.
///
/// ## What is deliberately absent
///
/// No week number, no "week 3 of 12", no countdown. Those are marathon ideas
/// and they only mean something when there is a race to count toward. What is
/// here instead is what a lifter opens this screen for on the way to the gym:
/// what am I doing today, what did I lift last time, and is anything going
/// stale.
///
/// **And no Start (R8).** Today's session starts from Today, which is where
/// every session starts; this screen said "Start today's workout" too, and the
/// same session had two front doors that could disagree. Any other day offers
/// *Do it today*, which puts that session on Today.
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
    this.log = const <Session>[],
    this.opensWith,
    this.coachIsOff = false,
    this.onOpenCoach,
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

  /// Goes to Today, where today's session starts.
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

  /// The log, for what has been done of this week. Counted by [PlanWeek], as
  /// Today counts it.
  final List<Session> log;

  /// What a day's session opens with: the same answer Today shows and the
  /// session is started from. Null shows the plan's sets with no weights.
  final List<OpeningLift> Function(String day)? opensWith;

  /// Whether the lifter switched the coach off. What the app worked out about
  /// the week is still said, and not in the coach's name.
  final bool coachIsOff;

  /// Opens the conversation, from one of the coach's notes. The notes ask
  /// nothing, so nothing is asked. Null leaves them as something said.
  final VoidCallback? onOpenCoach;

  @override
  State<StandingPlanSurface> createState() => _StandingPlanSurfaceState();
}

class _StandingPlanSurfaceState extends State<StandingPlanSurface> {
  /// Opens on today, which is the day somebody came here about.
  late int _open = widget.today.weekday;

  final GlobalKey _day = GlobalKey();

  @override
  void didUpdateWidget(StandingPlanSurface old) {
    super.didUpdateWidget(old);
    // The tab is kept alive past midnight. Left on today, it stays on today.
    if (old.today.weekday != widget.today.weekday &&
        _open == old.today.weekday) {
      _open = widget.today.weekday;
    }
  }

  void _choose(int weekday) {
    setState(() => _open = weekday);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  /// Brings the top of the chosen day into view when it is under the tabs, so
  /// a press on a small phone is seen to do something. Never scrolls back up.
  void _reveal() {
    final target = _day.currentContext;
    if (!mounted || target == null) return;
    final scroll = Scrollable.of(target).position;
    final box = target.findRenderObject()! as RenderBox;
    final foot =
        MediaQuery.sizeOf(context).height -
        MediaQuery.paddingOf(context).bottom;
    final short = box.localToGlobal(Offset.zero).dy + _shown - foot;
    if (short <= 0) return;
    final to = (scroll.pixels + short).clamp(
      scroll.minScrollExtent,
      scroll.maxScrollExtent,
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      scroll.jumpTo(to);
    } else {
      scroll.animateTo(to, duration: AppMotion.base, curve: AppMotion.standard);
    }
  }

  /// How much of the chosen day is brought into view: its name and a lift or
  /// two.
  static const double _shown = 200;

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final week = PlanWeek(plan, widget.log, widget.today);
    // A day the plan no longer has was brought forward from another plan.
    final moved = plan.dayOrder.contains(widget.movedDay)
        ? widget.movedDay
        : null;
    final todayIs = moved ?? plan.dayFor(widget.today);
    final openDay = plan.week.firstWhere((d) => d.weekday == _open).day;
    final times = PlanShape.timesAWeek(plan);
    final synced = _synced();

    const side = AppSpacing.screen;
    Widget part(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: side),
      child: child,
    );

    return Material(
      color: AppColors.ground,
      child: SafeArea(
        // The page runs on behind the tabs and clears them at its end.
        bottom: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            top: AppSpacing.lg,
            bottom: AppSpacing.xxl + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              part(_head(week, synced)),
              const SizedBox(height: AppSpacing.xl),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: side - PlanWeekSheet.bleed,
                ),
                child: PlanWeekSheet(
                  days: _days(week, moved),
                  today: widget.today.weekday,
                  chosen: _open,
                  onChoose: _choose,
                ),
              ),

              // ---- Detail, for the day pointed at ------------------------
              const SizedBox(height: AppSpacing.xxl),
              part(
                PlanDay(
                  key: _day,
                  weekday: _open,
                  day: openDay,
                  slots: openDay == null
                      ? const <MovementSlot>[]
                      : plan.slots[openDay] ?? const <MovementSlot>[],
                  opens: openDay == null
                      ? const <OpeningLift>[]
                      : widget.opensWith?.call(openDay) ??
                            const <OpeningLift>[],
                  massUnit: widget.massUnit,
                  isToday: _open == widget.today.weekday,
                  todayIs: todayIs,
                  todayDone: todayIs != null && week.isDoneToday(todayIs),
                  movedDay: moved,
                  onSwap: widget.onSwap,
                  onGoToTrack: widget.onGoToTrack,
                  onDoToday: widget.onDoToday,
                  onEdit: openDay == null || widget.onEditDay == null
                      ? null
                      : () => widget.onEditDay!(openDay),
                ),
              ),

              // ---- Things to read about the plan -------------------------
              if (times.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.xxl),
                part(const CapLabel('Times a week')),
                const SizedBox(height: AppSpacing.sm),
                part(
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: <Widget>[
                      for (final MapEntry(key: muscle, value: n)
                          in times.entries)
                        _Times(muscle: muscle, times: n),
                    ],
                  ),
                ),
              ],
              ..._notes().map(part),
              const SizedBox(height: AppSpacing.xxl),
              ..._changes().map(part),
            ],
          ),
        ),
      ),
    );
  }

  /// How far through the week, what the plan is, and how fresh it is.
  Widget _head(PlanWeek week, String? synced) {
    final plan = widget.plan;
    var lifts = 0;
    var sets = 0;
    for (final day in plan.week) {
      for (final slot in plan.slots[day.day] ?? const <MovementSlot>[]) {
        lifts++;
        sets += slot.sets;
      }
    }
    final since = plan.startedAt;
    final quiet = LiftType.text(14, color: AppColors.textLabel, height: 1.35);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const CapLabel('Your week', color: AppColors.textPrimary),
        const SizedBox(height: AppSpacing.xs),
        HeroFigure(
          '${week.done} OF ${week.planned}',
          size: 64,
          semanticsLabel:
              '${week.done} of ${countOf(week.planned, 'session')} done this '
              'week',
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          plan.name,
          style: LiftType.text(
            15,
            weight: LiftType.semi,
            color: AppColors.textSoft,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          // No end date, so the only honest thing to say about time is how
          // long it has been going.
          '${countOf(lifts, 'lift')} and ${countOf(sets, 'set')} a week'
          '${since == null ? '' : ', running since ${_month(since)}'}.',
          style: quiet,
        ),
        if (synced != null)
          Text(
            synced,
            style: widget.offline
                ? quiet.copyWith(color: AppColors.textSoft)
                : quiet,
          ),
      ],
    );
  }

  List<PlanWeekDay> _days(PlanWeek week, String? moved) {
    final plan = widget.plan;
    final monday = TrainingStats.startOfWeek(widget.today);
    return <PlanWeekDay>[
      for (final d in plan.week)
        PlanWeekDay(
          date: DateTime(monday.year, monday.month, monday.day + d.weekday - 1),
          name: d.day,
          lifts: plan.slots[d.day]?.length ?? 0,
          sets: (plan.slots[d.day] ?? const <MovementSlot>[]).fold(
            0,
            (n, slot) => n + slot.sets,
          ),
          lifted: week.lifted.contains(d.weekday),
          under: _under(d.weekday, d.day, week, moved),
        ),
    ];
  }

  /// What is worth knowing about a day, before it is opened.
  List<String> _under(int weekday, String? day, PlanWeek week, String? moved) {
    final isToday = weekday == widget.today.weekday;
    final lifted = week.lifted.contains(weekday);
    final stale = (widget.plan.slots[day] ?? const <MovementSlot>[])
        .where((slot) => slot.hasStalled)
        .length;
    return <String>[
      if (isToday && moved != null && moved != day)
        '$moved brought forward'
      else if (isToday && day != null && !lifted)
        ?_rise(day)
      else if (!isToday && day != null && day == moved && !lifted)
        'On Today',
      if (stale > 0) '${countOf(stale, 'lift')} gone stale',
    ];
  }

  /// `Barbell Bench Press to 62.5 kg`, when today's session puts a lift up.
  /// Read off the openings Today shows, so it is only said when it is so.
  String? _rise(String day) {
    final up = <OpeningLift>[
      for (final lift in widget.opensWith?.call(day) ?? const <OpeningLift>[])
        if (lift.next.call == ProgressionCall.up && lift.next.weight != null)
          lift,
    ];
    return switch (up) {
      [] => null,
      [final one] =>
        '${one.movement} to ${one.next.weight!.label(widget.massUnit)}',
      _ => '${up.length} lifts go up',
    };
  }

  /// What there is to say about the plan as a whole.
  ///
  /// The note on a muscle trained once a week is the app's own sum, said by
  /// the coach as its other notes are (decisions 0009 and 0011). With the
  /// coach switched off the same words stand on their own.
  List<Widget> _notes() {
    final plan = widget.plan;
    final notes = PlanShape.notes(plan);
    Widget said(String line) => widget.coachIsOff
        ? Text(
            line,
            style: LiftType.text(15, color: AppColors.textBody, height: 1.4),
          )
        : CoachFrame(line: line, onTap: widget.onOpenCoach);
    return <Widget>[
      if (notes.isNotEmpty) ...<Widget>[
        const SizedBox(height: AppSpacing.xxl),
        const CapLabel('Worth knowing'),
        for (final note in notes) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          said(note),
        ],
      ],
      // A week the lifter put together has no reason to give them for it:
      // they know why. Only a coach's plan says why.
      if (plan.rationale != null || !plan.hasWorkouts) ...<Widget>[
        const SizedBox(height: AppSpacing.xxl),
        const CapLabel('Why this split'),
        const SizedBox(height: AppSpacing.sm),
        said(
          plan.rationale ??
              'Built around the days you train and the kit you have.',
        ),
      ],
    ];
  }

  /// Two ways to change it, named for who does the changing. They were one
  /// button, "Change the split", which only ever meant answering the coach's
  /// questions again for a whole new plan.
  List<Widget> _changes() {
    final ask = widget.onChangeSplit;
    return <Widget>[
      if (widget.onEditWeek != null)
        SlabButton(
          label: 'Edit the week',
          filled: false,
          onPressed: widget.isBuilding ? null : widget.onEditWeek,
        ),
      if (widget.isBuilding) ...<Widget>[
        const SizedBox(height: AppSpacing.lg),
        Semantics(
          liveRegion: true,
          child: Text(
            'Building your new plan…',
            textAlign: TextAlign.center,
            style: LiftType.text(
              15,
              weight: LiftType.semi,
              color: AppColors.textSoft,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        const LinearProgressIndicator(),
      ] else if (ask != null) ...<Widget>[
        const SizedBox(height: AppSpacing.xs),
        QuietAction(label: 'Ask the coach for a new plan', onPressed: ask),
      ],
    ];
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

/// A part of the body and how many days a week train it: filled when that is
/// twice or more.
class _Times extends StatelessWidget {
  const _Times({required this.muscle, required this.times});

  final String muscle;
  final int times;

  @override
  Widget build(BuildContext context) {
    final solid = times > 1;
    return Semantics(
      label: '$muscle, ${countOf(times, 'day')} a week',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: solid ? AppColors.elevated : null,
          // The same size filled or framed.
          border: Border.all(
            color: solid ? AppColors.elevated : AppColors.choiceEdge,
          ),
          borderRadius: const BorderRadius.all(Radius.circular(8)),
        ),
        child: Text(
          '$muscle $times',
          style: LiftType.text(
            13,
            weight: LiftType.semi,
            color: solid ? AppColors.textPrimary : AppColors.textSoft,
          ),
        ),
      ),
    );
  }
}
