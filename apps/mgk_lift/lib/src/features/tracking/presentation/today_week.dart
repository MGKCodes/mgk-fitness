import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../../planning/domain/plan_week.dart';
import '../../planning/domain/standing_plan.dart';
import '../../stats/domain/training_stats.dart';
import '../domain/session.dart';
import 'today_words.dart';

/// A part of the page under a heading in capitals. Pressed as a whole when it
/// leads somewhere, with an arrow to say so.
class _Section extends StatelessWidget {
  const _Section({required this.label, required this.child, this.onTap});

  final String label;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(child: CapLabel(label)),
            if (onTap != null)
              const Icon(
                Icons.chevron_right,
                size: 20,
                color: AppColors.textLabel,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        child,
      ],
    );
    if (onTap == null) return body;
    return Semantics(
      container: true,
      button: true,
      child: PressScale(
        onTap: onTap,
        // Clear, so the room between the parts takes the press as well.
        child: ColoredBox(color: Colors.transparent, child: body),
      ),
    );
  }
}

/// The week: which days, at what time, and how long in all (TR4).
///
/// **When, not how much.** Volume says nothing across a leg day and an arm
/// day; the hour a lifter was in the gym is the same kind of fact every day.
/// Streak, volume and the rest stay on You.
class TodayWeek extends StatelessWidget {
  const TodayWeek({
    super.key,
    required this.now,
    required this.finished,
    required this.plan,
    required this.showNext,
    required this.onOpenPlan,
  });

  final DateTime now;

  /// Finished sessions, newest first.
  final List<Session> finished;

  final StandingPlan? plan;

  /// Whether to say what is next. Not on a rest day, which has said it.
  final bool showNext;
  final VoidCallback? onOpenPlan;

  @override
  Widget build(BuildContext context) {
    final plan = this.plan;
    final monday = TrainingStats.startOfWeek(now);
    final week = <Session>[
      for (final s in finished)
        if (!TrainingStats.startOfWeek(s.startedAt).isBefore(monday)) s,
    ];
    final time = week.fold<Duration>(
      Duration.zero,
      (sum, s) => sum + lengthOf(s),
    );
    // The plan's own sessions of how many, by the count Plan gives. An extra
    // one still has its square and its time.
    final ofPlan = plan == null ? null : PlanWeek(plan, finished, now);
    final next = plan == null || !showNext
        ? null
        : nextPlanned(plan, now.weekday);

    return _Section(
      label: 'This week',
      onTap: plan == null ? null : onOpenPlan,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (var weekday = 1; weekday <= 7; weekday++) ...<Widget>[
                if (weekday > 1) const SizedBox(width: 6),
                Expanded(
                  child: _DaySquare(
                    weekday: weekday,
                    // Oldest first, so the time shown is the day's first.
                    sessions: <Session>[
                      for (final s in week.reversed)
                        if (s.startedAt.weekday == weekday) s,
                    ],
                    planned: plan?.weekdays.contains(weekday) ?? false,
                    isToday: weekday == now.weekday,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: <Widget>[
              Expanded(
                child: FigureTile(
                  label: 'Sessions',
                  // Zero is a fact when the plan gives it a denominator: "0
                  // of 4" says there are four to do. Without one an empty
                  // week has no count to report.
                  figure: ofPlan != null
                      ? '${ofPlan.done} of ${ofPlan.planned}'
                      : week.isEmpty
                      ? 'None'
                      : '${week.length}',
                  semanticsLabel: ofPlan == null && week.isEmpty
                      ? 'Sessions, none yet'
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: FigureTile(
                  label: 'Time',
                  figure: week.isEmpty ? 'None' : spanOf(time),
                  semanticsLabel: week.isEmpty ? 'Time, none yet' : null,
                ),
              ),
            ],
          ),
          if (next != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Text(
              'Next: ${next.day} on ${kWeekdays[next.weekday - 1]}.',
              style: LiftType.text(15, color: AppColors.textBody, height: 1.35),
            ),
          ],
        ],
      ),
    );
  }
}

/// The next day the plan trains on after [weekday], looking a week ahead.
({String day, int weekday})? nextPlanned(StandingPlan plan, int weekday) {
  for (var step = 1; step <= 7; step++) {
    final candidate = (weekday - 1 + step) % 7 + 1;
    final i = plan.weekdays.indexOf(candidate);
    if (i >= 0 && i < plan.dayOrder.length) {
      return (day: plan.dayOrder[i], weekday: candidate);
    }
  }
  return null;
}

/// One day of the week as a square: white when lifted, outlined when the plan
/// trains on it, ringed when it is today, and dim otherwise. The time the
/// first session started is under it.
///
/// **A day without a session is a gap, not a cross.** Most days of most weeks
/// are that, by design, and a row of marks for them would turn a fact into a
/// scorecard.
class _DaySquare extends StatelessWidget {
  const _DaySquare({
    required this.weekday,
    required this.sessions,
    required this.planned,
    required this.isToday,
  });

  final int weekday;
  final List<Session> sessions;
  final bool planned;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final name = kWeekdays[weekday - 1];
    final lifted = sessions.isNotEmpty;
    final first = lifted ? sessions.first.startedAt : null;

    return Semantics(
      label: <String>[
        name,
        if (isToday) 'today',
        if (first != null)
          sessions.length == 1
              ? 'trained at ${clockOf(context, first)}'
              : '${sessions.length} sessions, the first at '
                    '${clockOf(context, first)}'
        else if (planned)
          'planned',
      ].join(', '),
      excludeSemantics: true,
      // Not scaled with the phone's text size: seven of these share one row,
      // and all of it is in the label above for a reader.
      child: MediaQuery.withNoTextScaling(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              name.substring(0, 1),
              style: LiftType.text(
                13,
                weight: isToday ? LiftType.heavy : LiftType.bold,
                color: isToday ? AppColors.textPrimary : AppColors.textLabel,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: lifted
                    ? AppColors.textPrimary
                    : planned
                    ? null
                    : AppColors.surface,
                border: lifted
                    ? null
                    : isToday
                    ? Border.all(color: AppColors.textPrimary, width: 2.5)
                    : planned
                    ? Border.all(color: AppColors.choiceEdge)
                    : null,
                borderRadius: const BorderRadius.all(Radius.circular(8)),
              ),
              // Two sessions in a day are said as two.
              child: sessions.length < 2
                  ? null
                  : Text(
                      '${sessions.length}',
                      style: LiftType.text(
                        16,
                        weight: LiftType.heavy,
                        color: AppColors.onPrimary,
                      ),
                    ),
            ),
            if (first != null) ...<Widget>[
              const SizedBox(height: 5),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  // The am or pm on a line of its own: beside the time it is
                  // wider than the square on every phone.
                  clockOf(context, first, between: '\n'),
                  textAlign: TextAlign.center,
                  style: LiftType.text(
                    13,
                    weight: LiftType.medium,
                    color: AppColors.textLabel,
                    spacing: -0.4,
                    height: 1.15,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The last session: what it was, when, and how long it took (TR6). The
/// lifter's own numbers, so none of it is gated.
class TodayLastSession extends StatelessWidget {
  const TodayLastSession({
    super.key,
    required this.session,
    required this.onOpen,
  });

  final Session? session;
  final ValueChanged<Session>? onOpen;

  @override
  Widget build(BuildContext context) {
    final last = session;
    final open = onOpen;
    return _Section(
      label: 'Last session',
      onTap: last == null || open == null ? null : () => open(last),
      child: last == null
          ? Text(
              'Your latest session lands here, with how long it took.',
              style: LiftType.text(15, color: AppColors.textBody, height: 1.35),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  last.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: LiftType.text(
                    22,
                    weight: LiftType.heavy,
                    spacing: -0.4,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${shortDate(last.startedAt)}, '
                  '${clockOf(context, last.startedAt)}',
                  style: LiftType.text(15, color: AppColors.textLabel),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: <Widget>[
                    Expanded(
                      // "Length", not "Time": the week above has a Time of
                      // its own, and that one is a total.
                      child: FigureTile(
                        label: 'Length',
                        figure: spanOf(lengthOf(last)),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: FigureTile(
                        label: 'Sets',
                        figure: '${last.completedSets}',
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: FigureTile(
                        label: 'Lifts',
                        figure: '${last.exercises.length}',
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
