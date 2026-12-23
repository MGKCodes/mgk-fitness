import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../domain/coach_off.dart';
import '../domain/drawn_week.dart';
import '../domain/session_status.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import 'session_brief_sheet.dart';
import '../../recording/domain/run_summary.dart';
import '../domain/pace_model.dart';
import '../domain/race_day.dart';
import 'column_text.dart';
import 'plan_coach_line.dart';
import 'plan_volume_line.dart';
import 'plan_words.dart';
import 'week_list.dart';

/// How far ahead the plan is shown as actual sessions.
///
/// Weeks are generated one ahead (docs/architecture/plan-generation.md) and each
/// one is shaped by how the previous went — an adaptation, a missed long run, a
/// niggle. Printing a fixed session for three weeks' time would present a guess
/// as a commitment. Beyond the horizon there is only the *shape* of the block,
/// which is the part that really is decided — drawn on `PlanBlockScreen`, a tap
/// away on the goal, rather than on this tab under a heading of its own.
const int kPlannedWeekHorizon = 2;

/// The Plan tab: what the plan is for, its shape, and this week with what was
/// planned beside what was run.
///
/// **The week is the plan.** The race and the line at the top are the
/// background to it, and the way into the whole of it: "Week 6 of 12" is what
/// raises the question about the other eleven.
///
/// The conversation has a tab of its own. What is here is one line from the
/// coach about the week ([PlanCoachLine]).
class PlanScreen extends StatelessWidget {
  const PlanScreen({
    super.key,
    this.plan,
    this.weeks = const <int, TrainingWeek>{},
    this.now,
    this.statusFor,
    this.onOpenWeek,
    this.onBuildPlan,
    this.onReplacePlan,
    this.onOpenBlock,
    this.onOpenCalendar,
    this.paces,
    this.onAskAboutSession,
    this.onPutToCoach,
    this.coachLine,
    this.coachIsOff = false,
    this.onAdjustWeek,
    this.runs = const <RunSummary>[],
    this.unit = UnitSystem.metric,
    this.subscribed = true,
  });

  final StoredPlan? plan;

  /// Whether the coach is paid for. Read only where there is no plan: a runner
  /// without it is not told to go and ask the coach.
  final bool subscribed;

  /// The loaded sessions for each week index inside the horizon. Passed in
  /// rather than derived here: the store owns weeks, and a screen that built
  /// its own would show something different from what was saved.
  final Map<int, TrainingWeek> weeks;

  /// Injected so "this week" is testable.
  final DateTime? now;

  /// A recorded status for a weekday of the current week.
  final SessionStatus? Function(int weekday)? statusFor;

  /// Opens a week at the day that was tapped (1=Mon..7=Sun).
  ///
  /// The weekday is part of the callback because the calendar's seven cells are
  /// seven different targets. Dropping it — which this screen used to do — made
  /// every cell in the row do the same thing, so the calendar looked like a
  /// control and behaved like a single button.
  final void Function(SkeletonWeek slot, int weekday)? onOpenWeek;
  final VoidCallback? onBuildPlan;
  final VoidCallback? onReplacePlan;

  /// Opens the week-by-week view of the whole block.
  ///
  /// **It hangs off the goal, not off a section of its own.** A card headed
  /// "The whole block" sitting under the week read as a second, competing plan
  /// — two things on one screen both claiming to be what the runner is doing.
  /// The week *is* the plan; the block is background to it, and the line that
  /// already says "week 3 of 9" is the one place a runner is asking about the
  /// block when they read it.
  final VoidCallback? onOpenBlock;

  /// Opens the scrollable calendar of every week.
  final VoidCallback? onOpenCalendar;

  /// Target paces, for a session's brief. Null when the profile has no time
  /// trial to derive them from.
  final TrainingPaces? paces;

  /// The run log: what was run beside what was asked for, and how often a
  /// rhythm's runner has turned up, which is the only state a rhythm has.
  final List<RunSummary> runs;

  /// Opens the conversation with an opener already written — the hand-off from
  /// a session brief to the coach, which is where anything needing judgement
  /// goes.
  final void Function(String opener)? onAskAboutSession;

  /// Opens the coach with a question written and not sent: what the coach's
  /// line does. Null draws no line.
  final void Function(String question)? onPutToCoach;

  /// What the coach wrote about this week, in place of what the app works out
  /// ([planCoachLine]). Null while there is nothing, and it needs the app's own
  /// to stand in for: a week with no line has none from the coach either.
  final String? coachLine;

  /// Whether the coach is off for want of the runner's yes, which its line then
  /// says instead.
  final bool coachIsOff;

  /// Opens the way to bend this week: ill, sore, behind, out of time. Null
  /// when there is no coach to bend it, or nothing left of the week to bend.
  final VoidCallback? onAdjustWeek;
  final UnitSystem unit;

  @override
  Widget build(BuildContext context) {
    final DateTime today = now ?? DateTime.now();
    final StoredPlan? current = plan;
    return _PlanPage(
      within: current == null ? 0 : _Goal.above,
      children: current == null
          ? <Widget>[
              Entrance(
                child: _NoPlan(
                  subscribed: subscribed,
                  onBuildPlan: onBuildPlan,
                ),
              ),
              const SizedBox(height: 36),
              const Entrance(index: 1, child: _NewHere()),
            ]
          : _planSections(context, current, today),
    );
  }

  List<Widget> _planSections(
    BuildContext context,
    StoredPlan plan,
    DateTime today,
  ) {
    // **Before the plan starts, the week shown is the one it starts with**
    // (ADR-0034), anchored on its own first day rather than on today: a
    // rhythm's index wraps for a date before the start, and its dates would
    // come from the cycle before. Nothing in it is today, so nothing is lit.
    final bool started = plan.hasStartedBy(today);
    final DateTime anchor = started ? today : plan.startDate;
    final int currentIndex = plan.weekIndexOn(anchor);
    final SkeletonWeek slot = plan.skeleton.weeks[currentIndex - 1];
    final TrainingWeek? week = weeks[currentIndex];
    final DateTime monday = plan.dateFor(
      weekIndex: currentIndex,
      weekday: 1,
      on: anchor,
    );
    final DateTime? race = currentIndex == plan.skeleton.weeks.length
        ? raceAfterPlan(plan)
        : null;
    final own = onPutToCoach == null
        ? null
        : planCoachLine(plan, week: week, today: today, runs: runs, unit: unit);
    final says = own == null
        ? null
        : (
            line: coachIsOff ? CoachOff.line : coachLine ?? own.line,
            question: own.question,
          );
    final VoidCallback? adjust = started ? onAdjustWeek : null;

    return <Widget>[
      Entrance(
        child: _Goal(
          plan: plan,
          weeks: weeks,
          today: today,
          currentIndex: started ? currentIndex : null,
          unit: unit,
          runs: runs,
          onOpenBlock: onOpenBlock,
          onReplacePlan: onReplacePlan,
        ),
      ),
      const SizedBox(height: 14),
      // Only the week the runner is in. Next week is one tap away in the
      // calendar, and nobody can act on it for days.
      Entrance(
        index: 1,
        child: WeekList(
          week: week,
          weekStart: monday,
          heading: <String>[
            // The heading has to share its line with two columns.
            if (isTight(context)) shortWeekSpan(monday) else weekSpan(monday),
            ?weekKind(plan, slot),
          ].join(' · '),
          now: started ? today : null,
          runs: runs,
          statusFor: started && isInWeekOf(monday, today) ? statusFor : null,
          unit: unit,
          // A tapped day opens the brief on that session, not the week. The
          // runner tapped one row, and seven would answer a question they did
          // not ask.
          onTapDay: (weekday) => SessionBriefSheet.show(
            context,
            session: week?.sessionOn(weekday),
            date: addDays(monday, weekday - 1),
            paces: paces,
            unit: unit,
            onAskCoach: onAskAboutSession,
          ),
          raceDay: raceDayIn(plan, slot),
        ),
      ),
      if (race != null) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        _inset(Text(raceAfterPlanLine(race, today), style: AppType.body)),
      ],
      if (says != null) ...<Widget>[
        const SizedBox(height: 18),
        Entrance(
          index: 2,
          child: _inset(
            PlanCoachLine(
              says: says,
              onTap: onPutToCoach!,
              isWritten: coachLine != null && !coachIsOff,
            ),
          ),
        ),
      ],
      if (adjust != null || onOpenCalendar != null) ...<Widget>[
        const SizedBox(height: 18),
        Entrance(
          index: 3,
          child: _inset(
            _Actions(onAdjustWeek: adjust, onOpenCalendar: onOpenCalendar),
          ),
        ),
      ],
    ];
  }
}

/// The tab while the plan is being read off the phone.
///
/// The tab's own page with nothing on it yet, so the plan arrives into the
/// place it was going to be.
class PlanLoading extends StatelessWidget {
  const PlanLoading({super.key});

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: <Widget>[
      const _PlanPage(children: <Widget>[]),
      Center(
        child: Semantics(
          label: 'Opening your plan',
          child: const SizedBox.square(
            dimension: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.textSoft,
            ),
          ),
        ),
      ),
    ],
  );
}

/// The tab when there is a plan on the phone and it could not be read.
///
/// Not the page for a runner with no plan: the block may still be there, so
/// this must not read as "you have no plan" or offer to build another.
class PlanUnreadable extends StatelessWidget {
  const PlanUnreadable({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => _PlanPage(
    children: <Widget>[
      _inset(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              container: true,
              header: true,
              child: Text("Couldn't open your plan", style: AppType.title),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Your plan is still saved. Try again, and if it keeps failing '
              'your coach can rebuild it.',
              style: AppType.text(16, color: AppColors.textSoft, line: 24),
            ),
            const SizedBox(height: 22),
            PillButton(label: 'Try again', onPressed: onRetry),
          ],
        ),
      ),
    ],
  );
}

Widget _inset(Widget child) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
  child: child,
);

/// The tab's ground and its scroll: fog across the top, and the page over it.
class _PlanPage extends StatefulWidget {
  const _PlanPage({required this.children, this.within = 0});

  final List<Widget> children;

  /// How much of the room over the page is the first child's own.
  final double within;

  @override
  State<_PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<_PlanPage> {
  static const ImageProvider _photo = AssetImage(
    'assets/images/backgrounds/onboarding.jpg',
  );

  /// The last row stops here, clear of where the shell starts to fade the page
  /// out above its tabs.
  static const double _aboveTabs = 28;

  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The approved crop keeps 400 of the photograph on a screen 390 wide,
    // which is the fog above the runner's head. More of it puts a smudge
    // behind the week.
    final double photoHeight = MediaQuery.sizeOf(context).width * 400 / 390;

    return Material(
      color: AppColors.ground,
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
              height: photoHeight,
              opacity: 0.62,
              scrim: const <ScrimStop>[(0, 0.62), (0.45, 0.5), (1, 1)],
            ),
          ),
          ListView(
            controller: _scroll,
            padding: EdgeInsets.only(
              top:
                  math.max(MediaQuery.paddingOf(context).top + 3, 23) -
                  widget.within,
              bottom: IconTabBar.heightOf(context) + _aboveTabs,
            ),
            children: widget.children,
          ),
        ],
      ),
    );
  }
}

/// What the plan is for, how long is left of it, and its shape.
///
/// **It is also the way into the whole block.** A runner reading "Week 6 of
/// 12" and wanting to see the other eleven presses the words, or the line,
/// that raised the question.
class _Goal extends StatelessWidget {
  const _Goal({
    required this.plan,
    required this.weeks,
    required this.today,
    required this.currentIndex,
    required this.unit,
    required this.runs,
    required this.onOpenBlock,
    required this.onReplacePlan,
  });

  final StoredPlan plan;
  final Map<int, TrainingWeek> weeks;
  final DateTime today;

  /// Null before the plan starts.
  final int? currentIndex;
  final UnitSystem unit;
  final List<RunSummary> runs;
  final VoidCallback? onOpenBlock;
  final VoidCallback? onReplacePlan;

  /// The button in the corner is bigger than its icon, and reaches this far
  /// over the title and this far past the text's margin for the icon to line
  /// up with both. The room is inside this widget: a press outside a [Stack]
  /// does not reach what is drawn there.
  static const double above = 4;
  static const double _beside = 12;

  @override
  Widget build(BuildContext context) {
    final title = planTitle(plan, today, unit: unit, runs: runs);

    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Padding(
          // Room for the button that stands over the corner.
          padding: EdgeInsets.only(right: onReplacePlan == null ? 0 : 40),
          // A cell for how it treats large text: it wraps between words, and
          // shrinks before it breaks one.
          child: Row(
            children: <Widget>[
              RuledCell(Text(title.goal, style: AppType.title)),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Row(
          children: <Widget>[
            Expanded(
              // A line each when they do not fit on one, so that a line never
              // ends "Week 6 of".
              child: Wrap(
                spacing: 5,
                children: <Widget>[
                  for (final String part in title.position)
                    Text(
                      part,
                      style: AppType.text(16, color: AppColors.textSoft),
                    ),
                ],
              ),
            ),
            if (onOpenBlock != null)
              const Icon(
                Icons.chevron_right,
                size: 22,
                color: AppColors.textBody,
              ),
          ],
        ),
        const SizedBox(height: 18),
        PlanVolumeLine(
          weeks: weeksAsDrawn(plan, stored: weeks, unit: unit),
          currentIndex: currentIndex,
          unit: unit,
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.screen,
        right: AppSpacing.screen - _beside,
      ),
      child: Stack(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: above, right: _beside),
            child: MergeSemantics(
              child: Semantics(
                header: true,
                button: onOpenBlock != null ? true : null,
                hint: onOpenBlock != null ? 'Opens every week of it' : null,
                child: onOpenBlock == null
                    ? words
                    : PressScale(
                        haptic: false,
                        scale: 0.99,
                        onTap: onOpenBlock,
                        focusInset: const EdgeInsets.symmetric(horizontal: -10),
                        child: ColoredBox(
                          color: Colors.transparent,
                          child: words,
                        ),
                      ),
              ),
            ),
          ),
          if (onReplacePlan != null)
            Positioned(
              right: 0,
              top: 0,
              child: AppIconButton(
                icon: Icons.autorenew,
                tooltip: 'Start a new plan',
                color: AppColors.textSoft,
                onPressed: onReplacePlan,
              ),
            ),
        ],
      ),
    );
  }
}

/// Under the week: the way to change it, and the way to the others.
class _Actions extends StatelessWidget {
  const _Actions({required this.onAdjustWeek, required this.onOpenCalendar});

  final VoidCallback? onAdjustWeek;
  final VoidCallback? onOpenCalendar;

  @override
  Widget build(BuildContext context) {
    final List<Widget> buttons = <Widget>[
      if (onAdjustWeek != null) _button('Adjust this week', onAdjustWeek),
      if (onOpenCalendar != null) _button('Calendar', onOpenCalendar),
    ];
    // Side by side while the longer of them stays on one line.
    final bool stacked =
        MediaQuery.textScalerOf(context).scale(17) *
            (MediaQuery.sizeOf(context).width < 360 ? 1.2 : 1) >
        17 * 1.15;
    if (buttons.length == 1) return buttons.single;
    if (stacked) {
      return Column(
        children: <Widget>[
          buttons.first,
          const SizedBox(height: 10),
          buttons.last,
        ],
      );
    }
    return Row(
      children: <Widget>[
        Expanded(flex: 3, child: buttons.first),
        const SizedBox(width: 10),
        Expanded(flex: 2, child: buttons.last),
      ],
    );
  }

  static Widget _button(String label, VoidCallback? onPressed) => PillButton(
    label: label,
    kind: PillButtonKind.quiet,
    size: PillButtonSize.compact,
    onPressed: onPressed,
  );
}

class _NoPlan extends StatelessWidget {
  const _NoPlan({required this.subscribed, this.onBuildPlan});

  final bool subscribed;
  final VoidCallback? onBuildPlan;

  @override
  Widget build(BuildContext context) => _inset(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          container: true,
          header: true,
          child: Text('No plan, and that is fine', style: AppType.title),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          subscribed
              ? 'Log runs and ask the coach about them whenever you like. If '
                    'you get a race in mind, it can build a block around it.'
              : 'Log runs whenever you like. Plans and the coach come with the '
                    'subscription. If you get a race in mind, the coach can '
                    'build a block around it.',
          style: AppType.text(16, color: AppColors.textSoft, line: 24),
        ),
        if (onBuildPlan != null) ...<Widget>[
          const SizedBox(height: 22),
          // The action this screen exists for, so it carries the weight:
          // principle 10 in docs/design.md.
          PillButton(label: 'Build a plan', onPressed: onBuildPlan),
        ],
      ],
    ),
  );
}

/// How the app works, for the runner who has not used it yet.
///
/// **Mechanics, not promises.** Each row says what actually happens — the coach
/// asks and then builds, a week bends when you say you are not up to it, the
/// run is written to the phone before anywhere else. A new runner's real
/// question is "what is this going to do", and three concrete answers beat an
/// empty half-screen and a slogan.
///
/// It sits under the empty state on **this** tab rather than on Home, which is
/// where it started. A runner with no plan comes here to get one, so this is
/// where the question "what is this going to do for me" is actually being
/// asked — It disappears the moment there is a plan.
///
/// **It carries no button of its own.** Explaining is its whole job, and
/// "Build a plan" is already in the card above it.
class _NewHere extends StatelessWidget {
  const _NewHere();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      _inset(
        Semantics(
          container: true,
          header: true,
          child: Text(
            'How this works',
            style: AppType.text(19, weight: FontWeight.w600),
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      RuledTable(
        inset: AppSpacing.screen,
        rows: <RuledRow>[
          _how(
            icon: Icons.route_outlined,
            title: 'A plan built round your week',
            detail:
                'Tell the coach what you are training for and which days you '
                'can actually run. It proposes the block. You approve it '
                'before it becomes yours.',
          ),
          _how(
            icon: Icons.forum_outlined,
            title: 'A week that bends',
            detail:
                'Ill, sore, or short on time? Say so and the coach rewrites '
                'what is left. You see every change before it lands.',
          ),
          _how(
            icon: Icons.phone_iphone,
            title: 'Recorded on this phone first',
            // Not "none of it leaves the phone": the coach sends a summary of
            // recent runs to the AI provider when it is used, backup or not.
            // What is true is who decides each.
            detail:
                'Runs are written to the device as they happen, so a lost '
                'signal costs nothing. They are backed up only if you turn '
                'backup on, and the coach asks before it sends anything.',
          ),
        ],
      ),
    ],
  );

  static RuledRow _how({
    required IconData icon,
    required String title,
    required String detail,
  }) => RuledRow(
    cells: <RuledCell>[
      RuledCell(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(icon, size: 22, color: AppColors.textBody),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: AppType.text(16, weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 3),
                    Text(detail, style: AppType.body),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
