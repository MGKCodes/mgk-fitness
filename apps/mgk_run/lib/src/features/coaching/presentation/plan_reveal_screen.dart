import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../../auth/presentation/form_pieces.dart'
    show QuietButton, statementTitle;
import '../../auth/presentation/photo_page.dart';
import '../../auth/presentation/sign_in_screen.dart' show nightRoad;
import '../data/plan_store.dart';
import '../domain/drawn_week.dart';
import '../domain/goal_draft.dart';
import '../domain/plan_build_step.dart';
import '../domain/plan_shape.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import 'plan_progress_line.dart';
import 'plan_words.dart';

/// The end of the plan flow: the wait, and then the plan.
///
/// ## Why this exists
///
/// Onboarding used to finish by `pop`-ing a profile back to the tab that
/// launched it. The runner answered four questions about themselves, tapped
/// confirm, watched the Plan tab show a spinner, and then a plan was simply
/// *there*. Nothing marked the moment, because structurally there was no moment
/// to mark: the flow had already ended and the plan arrived afterwards, in a
/// different screen, owned by something else.
///
/// So the flow does not end until the plan exists. This screen owns the wait
/// and the arrival, and `PlanRepository.create` already describes that wait as
/// "the one place a wait is honest: the runner has just tapped Build my plan
/// and is watching a spinner that says so". This is that spinner, finally
/// saying so.
///
/// ## What it shows
///
/// Computed facts only: the heading the Plan tab writes ([planTitle]), and numbers
/// read straight off the skeleton. Nothing here is generated prose, so there is
/// nothing here that can be confidently wrong at the exact moment a runner is
/// deciding whether to trust the thing (ADR-0003).
///
/// The numbers are gated on the shape. A block and a horizon climb toward
/// something, so a peak week is the plan's argument for itself; a rhythm does
/// not go anywhere, and telling somebody who runs parkrun every Saturday that
/// they "peak in week 12" would be the app deciding their habit was a project
/// ([ADR-0011](../../../../../docs/decisions/0011-a-plan-has-a-shape.md)).
class PlanRevealScreen extends StatefulWidget {
  const PlanRevealScreen({
    super.key,
    required this.build,
    required this.onDone,
    this.onChangeDetails,
    this.progress,
    this.shape = PlanShape.block,
    this.unit = UnitSystem.metric,
    this.now = DateTime.now,
  });

  /// Builds and persists the plan. Called once on open, and again on a retry.
  final Future<StoredPlan> Function() build;

  /// Which of [build]'s steps last finished, where whoever builds says so
  /// (`PlanRepository.building`). Without it the wait draws its line and
  /// counts nothing, since there would be nothing true to count.
  final ValueListenable<PlanBuildStep?>? progress;

  /// The kind of plan being made, which is the shape the wait's line takes.
  final PlanShape shape;

  /// Called with the plan once the runner has seen it, or with null when the
  /// build failed and they backed out.
  final void Function(StoredPlan? plan) onDone;

  /// Back to the summary, for a build the validator refused: the
  /// details are what has to change, so asking again with the same ones would
  /// fail the same way. Null offers only [onDone]'s way out.
  final VoidCallback? onChangeDetails;

  final UnitSystem unit;
  final DateTime Function() now;

  @override
  State<PlanRevealScreen> createState() => _PlanRevealScreenState();
}

class _PlanRevealScreenState extends State<PlanRevealScreen> {
  StoredPlan? _plan;
  PlanBuildFailure? _failure;

  @override
  void initState() {
    super.initState();
    _build();
  }

  Future<void> _build() async {
    setState(() => _failure = null);
    try {
      final plan = await widget.build();
      if (!mounted) return;
      setState(() => _plan = plan);
    } catch (e) {
      if (!mounted) return;
      setState(() => _failure = PlanBuildFailure.from(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return PopScope<void>(
      // There is nothing to go back *to*: the conversation behind this has been
      // answered and the profile is spent. Leaving is a decision made with the
      // buttons, which say what leaving means.
      canPop: false,
      child: PhotoPage(
        photo: nightRoad(context),
        children: _failure != null
            ? _failed(_failure!)
            : plan == null
            ? _building()
            : _revealed(plan),
      ),
    );
  }

  void _leave() => widget.onDone(null);

  /// The wait. It can be slow, so it shows how far the work has got rather
  /// than breathing silently: the plan's own line, and which step is being
  /// done ([PlanProgressLine]).
  List<Widget> _building() => <Widget>[
    PlanProgressLine(progress: widget.progress, shape: widget.shape),
    const SizedBox(height: AppSpacing.lg),
    _said('Right. Give me a moment to put your weeks together.'),
  ];

  /// The coach's line, spoken as it changes: nobody asked for this page, it
  /// arrives.
  Widget _said(String words) => Semantics(
    liveRegion: true,
    header: true,
    child: Text(words, style: statementTitle),
  );

  /// The plan could not be built. Never a dead end: there is always a way off
  /// the screen, and a second attempt is offered only where one could work.
  List<Widget> _failed(PlanBuildFailure failure) {
    final String? change = failure.changeLabel;
    // The first button is whatever can actually move things on. With nothing
    // to retry and nowhere to go back to, leaving is it.
    final Widget? first = failure.canRetry
        ? PillButton(label: 'Try again', onPressed: _build)
        : change != null && widget.onChangeDetails != null
        ? PillButton(label: change, onPressed: widget.onChangeDetails)
        : null;
    return <Widget>[
      _said(failure.said),
      if (failure.detail case final String detail) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        Text(
          detail,
          style: AppType.text(16, color: AppColors.textBody, line: 24),
        ),
      ],
      const SizedBox(height: AppSpacing.xl),
      if (first == null)
        PillButton(label: 'Not now', onPressed: _leave)
      else ...<Widget>[
        first,
        const SizedBox(height: AppSpacing.sm),
        Center(
          child: QuietButton(label: 'Not now', onPressed: _leave),
        ),
      ],
    ];
  }

  /// The plan, the moment it exists.
  ///
  /// The coach says here it is, then the thing itself, then what shape it is,
  /// because that is the order it is read in. Each arrives a little after the
  /// one above, and none waits to be asked for: somebody who has already waited
  /// for a plan is not made to wait twice.
  List<Widget> _revealed(StoredPlan plan) {
    final title = planTitle(plan, widget.now(), unit: widget.unit);
    // The days added up, as the Plan tab and the calendar say them.
    final List<SkeletonWeek> drawn = weeksAsDrawn(plan, unit: widget.unit);
    final int base = plan.skeleton.weeks.where((w) => w.easyOnly).length;
    String most(double Function(SkeletonWeek) of) => Distance.meters(
      drawn.map(of).reduce((a, b) => a > b ? a : b),
    ).format(widget.unit, fractionDigits: 0);

    final bool progresses = shapeOf(plan.profile).progresses;
    // On its side, or small with large text, the figure would push the goal off
    // the top, so the weeks are a line like the rest.
    final bool tight =
        MediaQuery.sizeOf(context).height <
        480 * MediaQuery.textScalerOf(context).scale(16) / 16;

    return <Widget>[
      Entrance(
        child: Semantics(
          liveRegion: true,
          child: Text(
            'Here it is.',
            style: AppType.text(17, color: AppColors.textBody, line: 24),
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      Entrance(
        index: 1,
        child: Semantics(
          header: true,
          child: Text(title.goal, style: statementTitle),
        ),
      ),
      const SizedBox(height: AppSpacing.xs),
      Entrance(
        index: 2,
        child: Text(
          title.position.join(tight ? ' ' : '\n'),
          style: AppType.text(16, color: AppColors.textBody, line: 24),
        ),
      ),
      // Only where the plan climbs toward something. A rhythm has no peak to
      // quote, and inventing one would describe a habit as a project.
      if (progresses) ...<Widget>[
        if (!tight) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          Entrance(
            index: 3,
            child: ThinNumeral('${drawn.length}', unit: 'weeks'),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Entrance(
          index: 4,
          child: RuledTable(
            rows: <RuledRow>[
              if (tight) _fact('Weeks', '${drawn.length}'),
              if (base > 0) _fact('Easy base weeks first', '$base'),
              _fact('Biggest week', most((w) => w.volumeMeters)),
              _fact('Longest run', most((w) => w.longRunMeters)),
            ],
          ),
        ),
      ],
      SizedBox(height: tight ? AppSpacing.lg : AppSpacing.xl),
      PillButton(label: 'See my week', onPressed: () => widget.onDone(plan)),
    ];
  }

  /// One line of the plan's shape: what it is, and the number.
  static RuledRow _fact(String label, String value) => RuledRow(
    cells: <RuledCell>[
      RuledCell(
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 8, AppSpacing.md, 8),
          child: Text(
            label,
            style: AppType.text(16, color: AppColors.textBody, line: 24),
          ),
        ),
      ),
      RuledCell.fit(
        Text(value, style: AppType.text(16, weight: FontWeight.w600, line: 24)),
      ),
    ],
  );
}

/// What a failed build says to the runner, and what it can offer them.
///
/// **Never the error's own text.** This used to print whatever followed the
/// first colon of the exception, on the theory that a `PlanStoreException`
/// carried a runner-readable message. None of them does, and the one a runner
/// actually met was the validator's: "refusing to store a skeleton the
/// validator rejects: [race_day_outside_final_week] race day falls in week 3
/// of 6", under an apology and over a Try again that could only fail the same
/// way (screen board G7). So the error is read for what it *is*, and the words
/// are written here.
class PlanBuildFailure {
  const PlanBuildFailure._({
    required this.said,
    this.detail,
    required this.canRetry,
    this.changeLabel,
  });

  factory PlanBuildFailure.from(Object error) {
    if (error is PlanRejectedException) {
      // The summary stops a race this close before it gets here,
      // with the same words; this is the builder's copy of the same rule, for
      // anything that reaches it another way.
      //
      // `plan_length` comes with it when the race left room for a plan and the
      // plan was the wrong length. That race is not too close, and may be too
      // far, so it gets the plain line below.
      if (error.has('race_day_outside_final_week') &&
          !error.has('plan_length')) {
        return const PlanBuildFailure._(
          said: kRaceTooCloseMessage,
          canRetry: false,
          changeLabel: 'Change the race',
        );
      }
      // Any other refusal is about the details too, so they are what to
      // change, and asking again with the same ones cannot help.
      return const PlanBuildFailure._(
        said:
            'I could not build a plan that holds together from those details.',
        detail: 'Check them and change anything that looks wrong.',
        canRetry: false,
        changeLabel: 'Check the details',
      );
    }
    // A network, a store or a coach that did not answer: worth another go.
    return const PlanBuildFailure._(
      said: 'That did not work, and it is on me rather than on you.',
      detail: 'The plan could not be built. Please try again.',
      canRetry: true,
    );
  }

  /// The coach's line.
  final String said;

  /// A plainer line under it, when there is more to say.
  final String? detail;

  /// Whether the same request could succeed a second time.
  final bool canRetry;

  /// What going back to the details is called, when that is the fix.
  final String? changeLabel;
}
