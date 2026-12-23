/// What the screens that set a plan up are built from, and `mgk_ui` has no form
/// of yet.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../auth/presentation/photo_page.dart';
import '../../home/presentation/tab_photo_ground.dart';
import '../domain/intake_slots.dart';
import '../domain/shape_question.dart';
import 'coach_page.dart' show CoachFade;
import 'onboarding_controller.dart';
import 'plan_answers.dart';

/// A page of plan setup: the Coach tab's ground and title, with a way out where
/// the tab has its C.
///
/// `CoachPage` for a page that is pushed over the tabs. It keeps to
/// [PageColumn] on a phone on its side, which the tab does not.
class PlanSetupPage extends StatelessWidget {
  const PlanSetupPage({
    super.key,
    this.leading,
    this.under,
    required this.body,
    this.foot,
  });

  /// The way out. Null on a page with nowhere to go, which only a preview has.
  final Widget? leading;

  /// Under the title: how far along this is.
  final Widget? under;

  /// Given the margins its scrolling content has to leave, so that a phone on
  /// its side still scrolls from its edges.
  final Widget Function(BuildContext context, EdgeInsets margins) body;

  /// Stays at the bottom, clear of the keyboard and the home indicator.
  final Widget? foot;

  /// The margins that make [PageColumn]'s column.
  static EdgeInsets _margins(BuildContext context, double width) {
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    final double spare = math.max(
      0,
      (width - safe.horizontal - PageColumn.width - 2 * AppSpacing.screen) / 2,
    );
    return CoachFade.padding +
        EdgeInsets.only(left: safe.left + spare, right: safe.right + spare);
  }

  @override
  Widget build(BuildContext context) {
    // Read above the scaffold, which hides the keyboard from its body.
    final double room = MediaQuery.viewInsetsOf(context).bottom > 0
        ? AppSpacing.md
        : screenFoot(context);

    return Scaffold(
      backgroundColor: AppColors.ground,
      body: TabPhotoGround(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            PageBar(
              child: Padding(
                padding: EdgeInsets.only(
                  left: leading == null ? AppSpacing.screen : 4,
                  right: AppSpacing.screen,
                ),
                child: Row(
                  children: <Widget>[
                    ?leading,
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          'Your coach',
                          style: AppType.text(18, weight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (under case final Widget under)
              PageColumn(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    AppSpacing.xs,
                    AppSpacing.screen,
                    0,
                  ),
                  child: under,
                ),
              ),
            Expanded(
              child: CoachFade(
                child: LayoutBuilder(
                  builder: (context, box) =>
                      body(context, _margins(context, box.maxWidth)),
                ),
              ),
            ),
            if (foot case final Widget foot)
              PageColumn(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    0,
                    AppSpacing.screen,
                    room,
                  ),
                  child: foot,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One answer, and that it can be changed.
///
/// The same row in the conversation, where it says what was just understood,
/// and in the summary, where it says what the plan is built from.
RuledRow answerRow(
  PlanAnswer answer,
  IntakeSlots slots, {
  required OnboardingController controller,
  required DateTime now,
  required UnitSystem unit,
  required VoidCallback onTap,
  Key? key,
}) {
  final String? value = answerValue(answer, slots, unit: unit);
  final bool noRace = answer == PlanAnswer.race && controller.raceRemoved;
  final bool needed =
      value == null && !noRace && slots.missingRequired.contains(answer.slot);
  // Half an answer is one that is still needed.
  final bool half =
      value != null && slots.missingRequired.contains(answer.slot);
  final String? problem = answerProblem(answer, slots, now, unit: unit);
  final String shown =
      value ??
      (noRace
          ? 'No race'
          : needed
          ? 'Still needed'
          : answer == PlanAnswer.injuries
          ? 'None'
          : 'Not given');
  final String? note =
      problem ??
      (noRace
          ? 'The plan builds toward the distance instead. Pick a date to add '
                'a race back.'
          : half
          ? 'Still needs the rest.'
          : answer == PlanAnswer.race
          ? farRaceLine(slots, now)
          : null) ??
      (controller.wasCorrected(answer) ? 'You changed this.' : null);
  final bool wrong = problem != null || needed || half;

  return RuledRow(
    height: 52,
    onTap: onTap,
    semanticsLabel: <String>[
      '${answer.label}, ${shown.replaceAll('\n', '. ')}.',
      ?note,
      'Change.',
    ].join(' '),
    cells: <RuledCell>[
      RuledCell.drawing(
        Padding(
          key: key,
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: AppSpacing.lg,
                runSpacing: 2,
                children: <Widget>[
                  Text(
                    answer.label,
                    style: AppType.text(
                      16,
                      color: AppColors.textBody,
                      line: 24,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (wrong) ...<Widget>[
                        // The red is on the mark: red words on this ground are
                        // under the 4.5 to 1 that text needs.
                        const Icon(
                          Icons.error_outline,
                          size: 18,
                          color: AppColors.danger,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          shown,
                          style: AppType.text(
                            16,
                            weight: value == null
                                ? FontWeight.w400
                                : FontWeight.w600,
                            color: value == null
                                ? AppColors.textQuiet
                                : AppColors.textPrimary,
                            line: 24,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (note != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    note,
                    style: problem == null
                        ? AppType.text(14, color: AppColors.textLabel, line: 20)
                        : AppType.text(15, line: 22),
                  ),
                ),
            ],
          ),
        ),
      ),
      const RuledCell.fit(
        Padding(
          padding: EdgeInsets.only(left: AppSpacing.md),
          child: Icon(
            Icons.edit_outlined,
            size: 18,
            color: AppColors.textLabel,
          ),
        ),
      ),
    ],
  );
}

/// One kind of plan, and what it means, as a row of a table.
class ShapeOptionWords extends StatelessWidget {
  const ShapeOptionWords(this.option, {super.key});

  final ShapeOption option;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          option.label,
          style: AppType.text(16, weight: FontWeight.w600, line: 22),
        ),
        Text(
          option.detail,
          style: AppType.text(14, color: AppColors.textLabel, line: 20),
        ),
      ],
    ),
  );
}

/// Two answers to one question, always on screen together: one over the other,
/// or side by side on a phone on its side, where one over the other would leave
/// the question no room.
class AnswerPair extends StatelessWidget {
  const AnswerPair({super.key, required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).height < 480) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(child: first),
          const SizedBox(width: 10),
          Expanded(child: second),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[first, const SizedBox(height: 10), second],
    );
  }
}

/// Short answers in rows of [across]: how many days, and which.
///
/// `ChoicePills` is for up to four, side by side. Seven across a small phone
/// are 36 points each, under the 44 a finger needs.
class PillGrid extends StatelessWidget {
  const PillGrid({
    super.key,
    required this.labels,
    required this.chosen,
    required this.onTap,
    this.sayAs,
    this.many = false,
    this.across = 4,
  });

  final List<String> labels;

  /// By index.
  final Set<int> chosen;
  final ValueChanged<int> onTap;

  /// What a screen reader says for each, where the label is short.
  final List<String>? sayAs;

  /// Whether more than one can be chosen.
  final bool many;

  /// How many to a row.
  final int across;

  static const double height = 44;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final double width =
          (box.maxWidth - (across - 1) * AppSpacing.sm) / across;
      return Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: <Widget>[
          for (int i = 0; i < labels.length; i++)
            SizedBox(width: width.floorToDouble(), child: _pill(i)),
        ],
      );
    },
  );

  Widget _pill(int i) {
    final bool on = chosen.contains(i);
    return Semantics(
      button: true,
      enabled: true,
      selected: on,
      inMutuallyExclusiveGroup: !many,
      label: sayAs?[i] ?? labels[i],
      onTap: () => onTap(i),
      excludeSemantics: true,
      child: PressScale(
        onTap: () => onTap(i),
        focusRadius: BorderRadius.circular(height / 2),
        child: Container(
          constraints: const BoxConstraints(minHeight: height),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? AppColors.textPrimary : null,
            border: Border.all(
              color: on ? AppColors.textPrimary : AppColors.textTertiary,
            ),
            borderRadius: BorderRadius.circular(height / 2),
          ),
          child: Text(
            labels[i],
            maxLines: 1,
            softWrap: false,
            style: AppType.text(
              15,
              weight: FontWeight.w600,
              color: on ? AppColors.onPrimary : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Said aloud as [words] change, and not drawn: a line that has changed further
/// up the page is seen by somebody looking and heard by nobody.
class SaidAloud extends StatelessWidget {
  const SaidAloud(this.words, {super.key});

  final String words;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    label: words,
    child: const SizedBox(width: double.infinity, height: 1),
  );
}
