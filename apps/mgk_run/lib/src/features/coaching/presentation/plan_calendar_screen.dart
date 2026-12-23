import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../domain/drawn_week.dart';
import '../domain/plan_headline.dart';
import '../domain/race_day.dart';
import '../domain/session_status.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import 'plan_page_bar.dart';
import 'plan_screen.dart' show kPlannedWeekHorizon;
import 'plan_words.dart';
import 'session_labels.dart';
import 'week_calendar.dart';

/// Every week of the block as a calendar, scrolled through.
///
/// The Plan tab shows only the week the runner is in; this is where the rest
/// lives. Opening on the current week rather than at week one, because a runner
/// eleven weeks in does not want to scroll past eleven weeks they have run.
///
/// **Weeks past the horizon are drawn back, not withheld.** Sessions firm up
/// about a week ahead, so week nine's Tuesday is a projection — the runner can
/// see it, and can see that it is provisional, which is more honest than either
/// hiding it or presenting it as settled.
///
/// **This week is where the list starts, and not somewhere it is scrolled to.**
/// The weeks already run are laid out upwards from it ([CustomScrollView]'s
/// center), so it is at the top whatever the height of a week, which changes
/// with the size of the text. It used to be guessed at 208 points, and from
/// week 13 at larger text, or week 81 at the default, the calendar opened
/// somewhere else.
///
/// Near the end of a plan there is less below this week than the screen is
/// tall, and at the top it had blank space under it and nothing to say that
/// the weeks already run are above. There it is as far down as leaves no blank:
/// the plan's last week at the foot, and earlier ones over it ([_Anchored]).
class PlanCalendarScreen extends StatelessWidget {
  const PlanCalendarScreen({
    super.key,
    required this.plan,
    required this.weeks,
    this.now,
    this.statusFor,
    this.onOpenWeek,
    this.unit = UnitSystem.metric,
  });

  final StoredPlan plan;

  /// The sessions for each week index. Weeks absent from this map are shown as
  /// their skeleton shape rather than invented on the spot.
  final Map<int, TrainingWeek> weeks;

  final DateTime? now;

  /// Status for a weekday of the *current* week.
  final SessionStatus? Function(int weekday)? statusFor;

  final void Function(SkeletonWeek slot, int weekday)? onOpenWeek;
  final UnitSystem unit;

  static const Key _fromThisWeek = ValueKey<String>('from this week');

  @override
  Widget build(BuildContext context) {
    final DateTime today = now ?? DateTime.now();
    final bool started = plan.hasStartedBy(today);
    // The day the calendar is read from: today once the plan has started, its
    // first day before then (ADR-0034), so a rhythm does not open on the last
    // week of a cycle it has not begun.
    final DateTime anchor = started ? today : plan.startDate;
    final int current = plan.weekIndexOn(anchor);
    final int total = plan.skeleton.weeks.length;
    final DateTime? race = raceAfterPlan(plan);

    Widget week(int index, {required int arrives}) => Entrance(
      index: arrives,
      child: _week(
        plan.skeleton.weeks[index - 1],
        current: current,
        started: started,
        anchor: anchor,
        today: today,
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.ground,
      appBar: planPageBar('Your calendar'),
      body: SafeArea(
        bottom: false,
        child: _Anchored(
          center: _fromThisWeek,
          before: <Widget>[
            // Upwards from this week: the first of these is last week.
            SliverList.builder(
              itemCount: current - 1,
              itemBuilder: (context, i) => week(current - 1 - i, arrives: 0),
            ),
          ],
          after: <Widget>[
            SliverList.builder(
              key: _fromThisWeek,
              itemCount: total - current + 1,
              itemBuilder: (context, i) => week(current + i, arrives: i),
            ),
            SliverToBoxAdapter(
              child: Container(
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: AppColors.hairline)),
                ),
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.md,
                  AppSpacing.screen,
                  AppSpacing.xxl + MediaQuery.paddingOf(context).bottom,
                ),
                child: race == null
                    ? null
                    : Text(raceAfterPlanLine(race, today), style: AppType.body),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _week(
    SkeletonWeek slot, {
    required int current,
    required bool started,
    required DateTime anchor,
    required DateTime today,
  }) {
    final DateTime monday = plan.dateFor(
      weekIndex: slot.index,
      weekday: 1,
      on: anchor,
    );
    final bool isCurrent = slot.index == current;
    // By the date: a plan that stopped the week before its race is still on
    // its last week in race week, and that week is not this one.
    final bool isThisWeek = isCurrent && started && isInWeekOf(monday, today);
    final bool beyondHorizon = slot.index > current + kPlannedWeekHorizon - 1;
    // Not yet materialised: draw the deterministic fill so a future week is
    // a shape rather than a blank. It is marked provisional, which is what
    // makes showing it honest. Race week as race week, which the plain fill
    // does not know it is.
    //
    // Worked out once, for the heading and the days under it. The heading was
    // given only a stored week, and otherwise said the plan's own round figure
    // over days that add up to another.
    final TrainingWeek week = drawnWeek(plan, slot, stored: weeks[slot.index]);

    return WeekCalendar(
      week: week,
      raceWeekday: raceWeekdayIn(plan, slot),
      weekStart: monday,
      today: isThisWeek ? today : null,
      statusFor: isThisWeek ? statusFor : null,
      dimmed: beyondHorizon,
      title: isCurrent && !started
          ? planStartsLabel(plan.startDate)
          : '${isThisWeek ? 'This week, ' : ''}${weekSpan(monday)}',
      subtitle: weekSubtitle(
        plan,
        slot,
        unit: unit,
        provisional: beyondHorizon,
        week: week,
      ),
      unit: unit,
      onTapDay: onOpenWeek == null
          ? null
          : (weekday) => onOpenWeek!(slot, weekday),
    );
  }
}

/// A [CustomScrollView] whose [center] starts at the top, or lower down when
/// there is not enough after it to fill the screen.
///
/// How tall a week is depends on the size of the text, so it is laid out first
/// and measured. That is one frame, in which the weeks have not begun to fade
/// in.
class _Anchored extends StatefulWidget {
  const _Anchored({
    required this.center,
    required this.before,
    required this.after,
  });

  /// The key of the first of [after].
  final Key center;

  /// Laid out upwards from [center].
  final List<Widget> before;
  final List<Widget> after;

  @override
  State<_Anchored> createState() => _AnchoredState();
}

class _AnchoredState extends State<_Anchored> {
  double _anchor = 0;

  /// The length of the slivers on one side, and the height of the screen they
  /// are on.
  void _measure() {
    if (!mounted) return;
    double before = 0;
    double after = 0;
    double height = 0;
    void visit(RenderObject object) {
      if (object is! RenderViewport) return object.visitChildren(visit);
      height = object.size.height;
      bool past = false;
      object.visitChildren((child) {
        if (child is! RenderSliver) return;
        past = past || child == object.center;
        final double long = child.geometry?.scrollExtent ?? 0;
        past ? after += long : before += long;
      });
    }

    context.findRenderObject()?.visitChildren(visit);
    if (height <= 0) return;
    // Never further down than the weeks before it reach: a plan shorter than
    // the screen starts at the top of it.
    final double blank = math.max(0, height - after);
    final double anchor = math.min(blank, before) / height;
    if ((anchor - _anchor).abs() * height < 0.5) return;
    setState(() => _anchor = anchor);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Asked for so that this is built again when either changes, and again
      // after a move: a side is measured in full only once all of it is on the
      // screen.
      MediaQuery.textScalerOf(context);
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
      return CustomScrollView(
        anchor: _anchor,
        center: widget.center,
        slivers: <Widget>[...widget.before, ...widget.after],
      );
    },
  );
}
