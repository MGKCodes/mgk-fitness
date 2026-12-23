import 'dart:async';

import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../../auth/presentation/form_pieces.dart' show statementTitle;
import '../domain/intake_slots.dart';
import '../domain/plan_shape.dart';
import '../domain/runner_profile.dart';
import 'answer_sheets.dart';
import 'onboarding_controller.dart';
import 'plan_answers.dart';
import 'plan_setup_pieces.dart';

/// The end of the questions: what the plan will be built from, and one button
/// (ADR-0056).
///
/// Not a form. Every answer was shown as it was given, so this is read once and
/// not filled in again. Each line opens that one answer to be changed.
///
/// A page of its own rather than the foot of the conversation, because the
/// coach's last words send the runner here: "review the details on the next
/// screen", in the server's instructions to it.
class PlanSummaryScreen extends StatefulWidget {
  const PlanSummaryScreen({
    super.key,
    required this.controller,
    required this.onBuild,
    this.onBack,
    this.unit = UnitSystem.metric,
    this.now = DateTime.now,
  });

  /// Holds the answers. The same one the conversation was had with, so going
  /// back to it loses nothing.
  final OnboardingController controller;

  final void Function(RunnerProfile profile) onBuild;

  /// Back to the conversation. Null draws no way back, for a preview.
  final VoidCallback? onBack;

  final UnitSystem unit;
  final DateTime Function() now;

  @override
  State<PlanSummaryScreen> createState() => _PlanSummaryScreenState();
}

class _PlanSummaryScreenState extends State<PlanSummaryScreen> {
  OnboardingController get controller => widget.controller;
  UnitSystem get unit => widget.unit;
  DateTime Function() get now => widget.now;

  /// On the first line that needs something.
  final GlobalKey _wrong = GlobalKey();
  PlanAnswer? _shown;

  /// Scrolls just far enough for that line to be read. The buttons say what to
  /// do about it, and on a small phone it is under them.
  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final BuildContext? line = _wrong.currentContext;
    if (line == null || !line.mounted) return;
    unawaited(
      Scrollable.ensureVisible(
        line,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: AppMotion.base,
        curve: AppMotion.entrance,
      ),
    );
  });

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: controller, builder: _page);

  Widget _page(BuildContext context, Widget? _) {
    final DateTime at = now();
    // As the plan is built from them, so a line and the plan cannot differ.
    final IntakeSlots slots = asBuilt(controller.slots);
    final PlanAnswer? corrected = controller.lastCorrected;
    final bool tooClose = raceIsTooClose(slots, at);
    final List<PlanAnswer> answers = answersFor(
      slots,
      raceRemoved: controller.raceRemoved,
    );
    final PlanAnswer? wrong = answers
        .where(
          (a) =>
              answerProblem(a, slots, at, unit: unit) != null ||
              slots.missingRequired.contains(a.slot),
        )
        .firstOrNull;
    if (wrong != _shown) {
      _shown = wrong;
      if (wrong != null) _show();
    }

    void fix(PlanAnswer answer) => unawaited(
      fixAnswer(
        context,
        controller: controller,
        answer: answer,
        unit: unit,
        now: now,
      ),
    );

    return PlanSetupPage(
      leading: widget.onBack == null
          ? null
          : BackButton(color: AppColors.textPrimary, onPressed: widget.onBack),
      body: (context, margins) => SingleChildScrollView(
        padding: margins,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text("Here's what I heard", style: statementTitle),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Your plan is built from this. Tap a line to change it.',
              style: AppType.text(16, color: AppColors.textBody, line: 24),
            ),
            const SizedBox(height: AppSpacing.lg),
            RuledTable(
              rows: <RuledRow>[
                for (final PlanAnswer answer in answers)
                  answerRow(
                    answer,
                    slots,
                    controller: controller,
                    now: at,
                    unit: unit,
                    key: answer == wrong ? _wrong : null,
                    onTap: () => fix(answer),
                  ),
              ],
            ),
          ],
        ),
      ),
      foot: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (corrected != null)
            SaidAloud(answerSpoken(corrected, slots, at, unit: unit)),
          // Both ways on from a race too close, where the button they stand in
          // for would only be dark.
          if (tooClose)
            AnswerPair(
              first: PillButton(
                label: 'Change the race',
                onPressed: () => fix(PlanAnswer.race),
              ),
              second: PillButton(
                label: 'Build without a race',
                kind: PillButtonKind.quietOnPhoto,
                onPressed: controller.removeRace,
              ),
            )
          else ...<Widget>[
            if (!slots.isComplete(at)) ...<Widget>[
              Text(
                slots.missingRequired.isEmpty
                    ? 'Put right the line marked above first.'
                    : 'Fill in what is still needed first.',
                style: AppType.text(15, color: AppColors.textBody, line: 22),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            PillButton(
              // With no plan to build, what it does is let them get on with it.
              label:
                  slots.missingRequired.isEmpty &&
                      shapeAsAnswered(slots) == PlanShape.log
                  ? 'Start without a plan'
                  : 'Build my plan',
              onPressed: canBuildFrom(slots, at)
                  ? () => widget.onBuild(profileFrom(slots))
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}
