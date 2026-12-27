import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../../planning/domain/standing_plan.dart';
import '../../planning/presentation/standing_plan_surface.dart';
import '../../purchases/presentation/restore_button.dart';
import '../../tracking/domain/session.dart';
import '../../tracking/domain/template_movement.dart';
import '../../tracking/presentation/today_opening.dart';

/// **Plan** — what the coach has you working toward. The paid surface.
///
/// Unlike Today, this one **needs a connection and says so**. Plan generation
/// and every coach turn are model calls, so there is no honest offline story
/// here: the last plan can be read from disk, but building one
/// cannot happen without a network.
///
/// ## What this screen is for
///
/// The first version was a headline, a paragraph, and a disabled button with
/// nine hundred pixels of nothing between them. It occupied a third of the
/// app's navigation and sold nothing.
///
/// Shown to somebody who has not paid, it says what Plan is for, briefly, and
/// has one button: the sales screen (R6), which every door to paying opens.
/// It used to carry the whole pitch and a price table of its own, and the
/// pitch promised two things nothing ships — moving Thursday's session, and a
/// coach that sees your running. It does **not** hide tracking behind a lock:
/// tracking is free and complete, and it says so.
class PlanSurface extends StatelessWidget {
  const PlanSurface({
    super.key,
    this.onBuildPlan,
    this.isBuilding = false,
    this.coachIsOff = false,
    this.onSubscribe,
    this.onRestore,
    this.isEntitled = false,
    this.plan,
    this.planCheckedAt,
    this.planOffline = false,
    this.unit = MassUnit.kilograms,
    this.today,
    this.onGoToTrack,
    this.onDoToday,
    this.movedDay,
    this.onSwapSlot,
    this.onEditDay,
    this.onEditWeek,
    this.log = const <Session>[],
    this.opensWith,
    this.onOpenCoach,
  });

  /// Starts the coach conversation that produces a plan. Null when the coach is
  /// unreachable — no backend wired up, or no connection.
  final VoidCallback? onBuildPlan;

  /// A plan is being built right now: the intake is done and the coach is
  /// writing the week.
  ///
  /// **Said, not inferred from a null button.** The button is disabled while
  /// a build runs, and this surface used to read every disabled button as
  /// "your coach needs a connection" — so for the minute a plan took, the
  /// lifter was told their signal had failed while it was working perfectly.
  final bool isBuilding;

  /// Why [onBuildPlan] is null, when the reason is the lifter rather than
  /// the network.
  ///
  /// Building a plan is an AI request, so the coach switch turns it off
  /// along with everything else — and without this the screen would go on
  /// blaming the connection for a choice somebody made on purpose. A note
  /// that is wrong about the cause is worse than no note: it sends a lifter
  /// to check their signal over a setting.
  final bool coachIsOff;

  /// Opens the sales screen. Null when this build cannot sell.
  final VoidCallback? onSubscribe;

  /// Restore purchases, required of any app selling a subscription
  /// (Guideline 3.1.1) and the only route back for somebody reinstalling.
  /// Null hides the affordance rather than disabling it.
  final Future<void> Function()? onRestore;

  /// Whether this account has the paid tier for Lift. Entitlements are per-app
  /// and client-read-only; the server decides.
  final bool isEntitled;

  /// The live block. Null is a real state for a paid lifter who has not built
  /// one yet, and it is what the offer-shaped "no plan" copy is for.
  final StandingPlan? plan;

  /// When the server last gave [plan], and whether the latest attempt to ask
  /// it failed. See [StandingPlanSurface.checkedAt].
  final DateTime? planCheckedAt;
  final bool planOffline;

  /// How weights are shown. The plan stores kilograms and converts at display,
  /// like everything else.
  final MassUnit unit;

  /// Injected so a preview can sit on a fixed day of the block, and so the
  /// "what is today" logic is testable without waiting for Thursday.
  final DateTime? today;

  /// Goes to Today, where today's session starts (R8: nothing starts here).
  final VoidCallback? onGoToTrack;

  /// Brings another day's session forward to today — *Do it today*.
  final ValueChanged<String>? onDoToday;

  /// The day already brought forward to today, if one is.
  final String? movedDay;

  /// "I have no cable machine." Reaches SwapSheet from the plan rather than
  /// from a session already underway.
  final void Function(MovementSlot)? onSwapSlot;

  /// Opens a day's workout to be edited, by the day's name. See
  /// [StandingPlanSurface.onEditDay].
  final ValueChanged<String>? onEditDay;

  /// Opens the week: which saved workout falls on which day. With a plan it
  /// rearranges it; with none it is the way to a plan without the coach.
  final VoidCallback? onEditWeek;

  /// The log, and what a day's session opens with: what Today is given, so
  /// the two tabs agree. See [StandingPlanSurface.log].
  final List<Session> log;
  final List<OpeningLift> Function(String day)? opensWith;

  /// Opens the conversation, from a coach's note on the plan. See
  /// [StandingPlanSurface.onOpenCoach].
  final VoidCallback? onOpenCoach;

  /// No price on the button: it opens the sales screen, where both tiers are
  /// priced by the store and either can be chosen.
  ///
  /// It read `Start coaching — £1/mo` as a constant until 2026-09-02 (wrong
  /// outside the UK), then named Coach's store price until 2026-09-29, when it
  /// still bought only Coach while the table above it offered Premium Coach.
  static const String _buyLabel = 'Start coaching';

  @override
  Widget build(BuildContext context) {
    // **A live plan is a different screen, not a different branch.**
    //
    // This surface is the paywall and the invitation: photography, a pitch, a
    // price. Once somebody has a plan, none of that is what they came for —
    // they want to know what they are doing today and whether it is ready.
    // StandingPlanSurface answers exactly that, so the live case hands over to
    // it whole rather than trying to render a week inside a sales page.
    final live = plan;
    if (isEntitled && live != null) {
      return StandingPlanSurface(
        plan: live,
        checkedAt: planCheckedAt,
        offline: planOffline,
        today: today ?? DateTime.now(),
        massUnit: unit,
        onGoToTrack: onGoToTrack,
        onDoToday: onDoToday,
        movedDay: movedDay,
        onSwap: onSwapSlot,
        onEditDay: onEditDay,
        onEditWeek: onEditWeek,
        onChangeSplit: onBuildPlan,
        isBuilding: isBuilding,
        log: log,
        opensWith: opensWith,
        coachIsOff: coachIsOff,
        onOpenCoach: onOpenCoach,
      );
    }

    final inset = MediaQuery.paddingOf(context).bottom;
    const top = AppSpacing.xl;
    final foot = AppSpacing.xxl + inset;
    return PhotoGround(
      // With no accent colour, this photography is the brand (ADR-0009), and
      // the surface asking for money is the last place to throw it away. It
      // is present behind the title and gone under the words.
      image: const AssetImage('assets/images/backgrounds/hero_paywall.webp'),
      height: MediaQuery.sizeOf(context).height * 0.62,
      scrim: const <ScrimStop>[(0, 0.3), (0.3, 0.45), (0.75, 0.93), (1, 1)],
      child: SafeArea(
        bottom: false,
        // Low on the screen, by the thumb, and scrolling when large text or a
        // short phone makes it taller than that.
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.screen,
              top,
              AppSpacing.screen,
              foot,
            ),
            child: ConstrainedBox(
              // Never below zero. Before the first real layout, with the tab
              // built offstage in the shell's stack, the height can be less
              // than the padding, and a negative minimum threw on every
              // launch.
              constraints: BoxConstraints(
                minHeight: box.hasBoundedHeight
                    ? (box.maxHeight - top - foot).clamp(0, double.infinity)
                    : 0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.end,
                // Only two states reach here: the live plan returns above.
                children: isEntitled ? _entitled() : _offer(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Paid, but no plan yet (16): what happens next, in three steps, and one
  /// button. "Build a plan" alone was an instruction with no picture of what
  /// followed it.
  List<Widget> _entitled() {
    final own = onEditWeek;
    return <Widget>[
      const _Title('No plan yet'),
      const _Lead(
        'Have the coach build one, or put the workouts you already do on '
        'the days you do them.',
      ),
      const SizedBox(height: AppSpacing.xl),
      const _Point(
        mark: _Number(1),
        title: 'Tell the coach your goal and your days',
        body: 'What you are training for, and when you can get to the gym.',
      ),
      const _Point(
        mark: _Number(2),
        title: 'It builds your week',
        body:
            'A split for your days, with sets and reps for each movement. It '
            'runs until you change it.',
      ),
      const _Point(
        mark: _Number(3),
        title: 'Your session appears on Today',
        body: 'Started from there, like any other. Plan is the calendar.',
      ),
      const SizedBox(height: AppSpacing.sm),
      if (isBuilding) ...<Widget>[
        Semantics(
          liveRegion: true,
          child: Text(
            'Building your plan…',
            style: LiftType.text(17, weight: LiftType.heavy),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        const LinearProgressIndicator(),
        const SizedBox(height: AppSpacing.md),
        const _Note(
          'Your coach is putting the week together. It can take a '
          'minute, and you can carry on using the app.',
        ),
      ] else ...<Widget>[
        SlabButton(label: 'Build a plan', onPressed: onBuildPlan),
        if (onBuildPlan == null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          _Note(
            coachIsOff
                // Says where the switch is, because a note that only states
                // the state leaves somebody hunting for what changes it.
                ? 'The AI coach is off. Turn it back on in Settings to build '
                      'a plan. Building one sends your answers to an AI '
                      'provider.'
                : 'Your coach needs a connection. Tracking carries on without '
                      'one.',
          ),
        ],
        // The other way in, and the one for somebody who already has a
        // routine: no questions, no AI request, their own workouts.
        if (own != null) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          QuietAction(label: 'Use my own workouts', onPressed: own),
        ],
      ],
    ];
  }

  /// Not paid: what Plan is for, and the way to the sales screen.
  List<Widget> _offer() => <Widget>[
    const _Title('Train with a coach'),
    const _Lead(
      'Plan is where your week lives: a split built around your goal and '
      'the days you can train. It comes with a subscription.',
    ),
    const SizedBox(height: AppSpacing.xl),
    // Two things, both of which ship: lift_plan builds the week, and a
    // session opens on what the last one earned (`Progression`).
    const _Point(
      mark: Icon(
        Icons.calendar_month_outlined,
        size: 22,
        color: AppColors.textSoft,
      ),
      title: 'A week, not a list',
      body:
          'A split for what you are training for, on the days you said '
          'you can train. It runs until you change it.',
    ),
    const _Point(
      mark: Icon(Icons.trending_up, size: 22, color: AppColors.textSoft),
      title: 'Numbers from your numbers',
      body:
          'Targets come from what you have actually lifted, read off '
          'your log and not from a table.',
    ),
    const SizedBox(height: AppSpacing.sm),
    SlabButton(label: _buyLabel, onPressed: onSubscribe),
    RestorePurchasesButton(onRestore: onRestore),
    const SizedBox(height: AppSpacing.md),
    const _Note(
      'Tracking stays free, whatever you choose. Cancel whenever; your '
      'log stays yours.',
    ),
  ];
}

/// The screen's name for itself, under a small *Plan*.
class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      const CapLabel('Plan', color: AppColors.textPrimary),
      const SizedBox(height: AppSpacing.sm),
      Semantics(header: true, child: DayName(text)),
      const SizedBox(height: AppSpacing.md),
    ],
  );
}

class _Lead extends StatelessWidget {
  const _Lead(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: LiftType.text(17, color: AppColors.textBody, height: 1.4),
  );
}

/// A quiet aside. Used for the honest caveats rather than the sales copy.
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: LiftType.text(14, color: AppColors.textLabel, height: 1.4),
  );
}

/// One of the three steps to a plan, in a square as a set is.
class _Number extends StatelessWidget {
  const _Number(this.n);

  final int n;

  @override
  Widget build(BuildContext context) => Container(
    width: 28,
    height: 28,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      border: Border.all(color: AppColors.choiceEdge),
      borderRadius: const BorderRadius.all(Radius.circular(8)),
    ),
    child: Text(
      '$n',
      textScaler: TextScaler.noScaling,
      style: LiftType.text(15, weight: LiftType.heavy),
    ),
  );
}

/// A mark, a claim, and the concrete version of it. A bare claim is
/// marketing; the example is what makes it credible.
class _Point extends StatelessWidget {
  const _Point({required this.mark, required this.title, required this.body});

  final Widget mark;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.lg),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(width: 28, child: Center(heightFactor: 1, child: mark)),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: LiftType.text(16, weight: LiftType.semi, height: 1.3),
              ),
              const SizedBox(height: 2),
              Text(
                body,
                style: LiftType.text(
                  15,
                  color: AppColors.textBody,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
