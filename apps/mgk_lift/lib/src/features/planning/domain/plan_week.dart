import 'dart:math' as math;

import '../../stats/domain/training_stats.dart';
import '../../tracking/domain/session.dart';
import 'standing_plan.dart';

/// How far through a plan's week the lifter is, read off the log.
///
/// **One count for Today and Plan.** Today says "Session 3 of 4" and Plan
/// says "2 of 4", and both ask [sessions], so the two tabs cannot disagree
/// about which sessions were the plan's.
class PlanWeek {
  PlanWeek(this.plan, List<Session> log, this.now)
    : _done = sessions(plan, log, now) {
    _fill();
  }

  final StandingPlan plan;
  final DateTime now;
  final List<Session> _done;

  /// The weekdays whose session was done this week, whichever day it was done
  /// on. See [_fill].
  final Set<int> lifted = <int>{};

  /// How many sessions the plan asks for in a week.
  int get planned => plan.weekdays.length;

  /// How many of them are done. Never more than were asked for: a fifth
  /// session of a four-day plan is not "5 of 4".
  int get done => math.min(_done.length, planned);

  /// Whether [day]'s session was done today.
  bool isDoneToday(String day) => _done.any(
    (s) =>
        s.startedAt.year == now.year &&
        s.startedAt.month == now.month &&
        s.startedAt.day == now.day &&
        _isDay(s, day, plan.workoutFor(day)),
  );

  /// This week's finished sessions that are the plan's, in [log]'s order.
  ///
  /// Sessions outside the plan are not counted, so an extra one on Sunday
  /// does not make Monday's the second of four.
  static List<Session> sessions(
    StandingPlan plan,
    List<Session> log,
    DateTime now,
  ) => <Session>[
    for (final s in log)
      if (!s.isInProgress && isThisWeek(s, now) && isPlans(plan, s)) s,
  ];

  /// Whether [s] is one of the plan's: started from the workout behind one of
  /// its days, or named for one.
  static bool isPlans(StandingPlan plan, Session s) =>
      (s.templateId != null && plan.workoutIds.contains(s.templateId)) ||
      plan.dayOrder.any((d) => d.toLowerCase() == s.name.toLowerCase());

  static bool isThisWeek(Session s, DateTime now) => !TrainingStats.startOfWeek(
    s.startedAt,
  ).isBefore(TrainingStats.startOfWeek(now));

  static bool _isDay(Session s, String day, String? workout) =>
      (workout != null && s.templateId == workout) ||
      s.name.toLowerCase() == day.toLowerCase();

  /// Gives each session the day it was.
  ///
  /// The day it was done on when that is the session planned for it, and
  /// otherwise the first day of that session still to do: Friday's legs done
  /// on Thursday is Friday's done, and of two leg days one session is one.
  void _fill() {
    final days = math.min(plan.weekdays.length, plan.dayOrder.length);
    bool fits(Session s, int i) =>
        _isDay(s, plan.dayOrder[i], plan.workoutAt(i));

    final elsewhere = <Session>[];
    final inOrder = <Session>[..._done]
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    for (final s in inOrder) {
      final i = plan.weekdays.indexOf(s.startedAt.weekday);
      final onItsDay = i >= 0 && i < days && fits(s, i);
      if (!onItsDay || !lifted.add(plan.weekdays[i])) elsewhere.add(s);
    }
    for (final s in elsewhere) {
      for (var i = 0; i < days; i++) {
        if (fits(s, i) && lifted.add(plan.weekdays[i])) break;
      }
    }
  }
}
