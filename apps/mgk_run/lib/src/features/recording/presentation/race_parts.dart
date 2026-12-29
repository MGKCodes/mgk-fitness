import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../../auth/presentation/form_pieces.dart' show QuietButton;
import '../../coaching/domain/race_day.dart' show midSentenceRaceName;
import '../../coaching/domain/race_finish.dart';
import '../domain/race_breakdown.dart';
import '../domain/run_race.dart';
import '../domain/run_summary.dart';
import 'finished_pieces.dart';
import 'finished_words.dart';

/// The pieces of a race screen that a training run does not have.
///
/// Kept apart from `RunSummaryScreen` so the screen reads as a list of what is
/// on it rather than as eight hundred lines of how each thing is drawn. Every
/// piece takes plain values and draws them; deciding what to say lives in
/// `race_finish.dart` and `race_breakdown.dart`.

/// Which time is the headline, and what the phone made of it.
///
/// **Both figures, where they differ, and said plainly.** A chip time and a
/// phone time seventeen seconds apart is the ordinary outcome of a big race:
/// the phone starts in the pen and stops past the line. Leaving the runner to
/// notice that their own phone disagrees with the number above it would look
/// like a fault, so the line says what each one is.
///
/// Without an official time the headline *is* the phone's, and the line is the
/// way to add one — the moment that matters, because the result comes out a
/// few hours after the race, when the runner opens the run to look at it again.
class RaceTimeLine extends StatelessWidget {
  const RaceTimeLine({
    super.key,
    required this.run,
    required this.race,
    required this.unit,
    this.onEdit,
  });

  final RunSummary run;
  final RunRace race;
  final UnitSystem unit;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final official = race.officialTime;
    final phone = run.duration.hoursMinutesSeconds;
    final phoneDistance = Distance.meters(
      run.distanceMeters,
    ).format(unit, fractionDigits: 2);

    final text = official == null
        ? 'This is your phone’s time, over $phoneDistance. Add your '
              'official time when the results are out.'
        : 'Official time. Your phone had $phone over $phoneDistance, which is '
              'normal for a race: it starts before the mat and picks up the '
              'weaving.';

    // Under the words and named for what it changes. Beside them it floated
    // against four lines, and a bare "Edit" read as the pencil over again.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(text, style: AppType.body),
        if (onEdit != null)
          Semantics(
            button: true,
            label: official == null
                ? 'Add your official time'
                : 'Edit your official time',
            onTap: onEdit,
            excludeSemantics: true,
            child: QuietButton(
              label: official == null ? 'Add time' : 'Edit time',
              padding: const EdgeInsets.only(right: AppSpacing.lg),
              onPressed: onEdit,
            ),
          ),
      ],
    );
  }
}

/// How the race was run: the two halves side by side, then every checkpoint.
///
/// **Paces, not checkpoint times.** The sections are placed proportionally along
/// the phone's trace (`raceBreakdownFor`), which is accurate to a few seconds a
/// kilometre and not to the second at a mat. A pace says what that accuracy
/// supports; a "15K at 1:23:16" beside the results page's 1:23:37 would invite
/// exactly the comparison it cannot win.
class RaceBreakdownSection extends StatelessWidget {
  const RaceBreakdownSection({
    super.key,
    required this.breakdown,
    required this.unit,
  });

  final RaceBreakdown breakdown;
  final UnitSystem unit;

  @override
  Widget build(BuildContext context) {
    final sections = breakdown.sections;
    final slowest = sections
        .map((s) => s.paceSecondsPerKm)
        .fold<double>(1, (a, b) => a > b ? a : b);
    final quickest = sections
        .map((s) => s.paceSecondsPerKm)
        .fold<double>(slowest, (a, b) => a < b ? a : b);
    final range = slowest - quickest;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const FinishedHeading('How you ran it'),
        FiguresTable(<Figure>[
          _half('First half', breakdown.firstHalf),
          _half('Second half', breakdown.secondHalf),
        ]),
        const SizedBox(height: AppSpacing.xl),
        RuledTable(
          rows: <RuledRow>[
            for (final RaceSection section in sections)
              RuledRow(
                height: 40,
                semanticsLabel:
                    '${raceSectionLabel(section, unit)}, '
                    '${sayPace(_pace(section), unit)}',
                cells: <RuledCell>[
                  RuledCell.label(
                    58,
                    Text(
                      raceSectionLabel(section, unit),
                      style: AppType.text(15, color: AppColors.textLabel),
                    ),
                  ),
                  RuledCell.drawing(
                    RowBar(
                      // Across this race's own range, so a fade of half a
                      // minute a kilometre reads as one rather than as four
                      // bars of nearly the same length.
                      fraction: range <= 0
                          ? 0.7
                          : 0.35 +
                                0.65 *
                                    (section.paceSecondsPerKm - quickest) /
                                    range,
                    ),
                  ),
                  RuledCell.end(
                    // Not shrunk in larger text: the bar has the room.
                    78 * math.max(1, MediaQuery.textScalerOf(context).scale(1)),
                    rowFigure(_pace(section).format(unit)),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'From your phone, measured against the course distance.',
          style: AppType.text(13, color: AppColors.textLabel, line: 18),
        ),
      ],
    );
  }

  static Pace _pace(RaceSection section) =>
      Pace.secondsPerKilometer(section.paceSecondsPerKm);

  Figure _half(String name, RaceSection half) => (
    name: name,
    shown: _pace(half).format(unit),
    said: '$name, ${sayPace(_pace(half), unit)}',
  );
}

/// The training that led to the race, when a plan was aimed at it.
///
/// **Hidden without a plan**, at the runner's request: a race run with no plan
/// behind it has no window to total, and a section that guessed one ("your last
/// twelve weeks") would be reporting a block nobody committed to.
///
/// Distances only — runs, kilometres, the longest, the weeks. The plan's own
/// arc is drawn on the Plan tab; here the bars are what was *run*, week by
/// week, so the shape is the runner's rather than the plan's.
class RaceBuildUpSection extends StatelessWidget {
  const RaceBuildUpSection({
    super.key,
    required this.buildUp,
    required this.unit,
    this.planFinished = false,
  });

  final RaceBuildUp buildUp;
  final UnitSystem unit;

  /// The plan was closed by marking this race, so the Plan tab is about to be
  /// empty — said here, because nothing else would tell them why.
  final bool planFinished;

  @override
  Widget build(BuildContext context) {
    final weekly = buildUp.weeklyMeters;
    final peak = buildUp.peakWeekMeters;
    final longest = buildUp.longest;
    final small = AppType.text(13, color: AppColors.textLabel);
    String far(double meters, [int digits = 0]) =>
        Distance.meters(meters).format(unit, fractionDigits: digits);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const FinishedHeading('The training'),
        Text(
          '${buildUp.label} · ${buildUp.weeks} '
          '${buildUp.weeks == 1 ? 'week' : 'weeks'}',
          style: AppType.body,
        ),
        const SizedBox(height: AppSpacing.md),
        FiguresTable(<Figure>[
          (
            name: 'Runs',
            shown: '${buildUp.runs}',
            said: 'Runs, ${buildUp.runs}',
          ),
          (
            name: 'Distance',
            shown: far(buildUp.meters),
            said:
                'Distance, '
                '${sayDistance(buildUp.meters, unit, fractionDigits: 0)}',
          ),
          if (longest != null)
            (
              name: 'Longest',
              shown: far(longest.distanceMeters, 1),
              said:
                  'Longest, '
                  '${sayDistance(longest.distanceMeters, unit, fractionDigits: 1)}',
            ),
          if (peak > 0)
            (
              name: 'Biggest week',
              shown: far(peak),
              said:
                  'Biggest week, ${sayDistance(peak, unit, fractionDigits: 0)}',
            ),
        ]),
        if (weekly.isNotEmpty && peak > 0) ...<Widget>[
          const SizedBox(height: AppSpacing.xl),
          Semantics(
            label: 'Distance run each week of the plan',
            child: SizedBox(
              height: 56,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  for (var i = 0; i < weekly.length; i++)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(left: i == 0 ? 0 : 3),
                        child: Container(
                          // A week with nothing run still shows as a sliver, so
                          // a missed week is a gap in a row rather than a hole
                          // in the axis.
                          height: weekly[i] <= 0
                              ? 2
                              : 4 + 52 * weekly[i] / peak,
                          decoration: BoxDecoration(
                            color: weekly[i] <= 0
                                ? AppColors.choiceEdge
                                : AppColors.textPrimary,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text('Week 1', style: small),
              Text('Race week', style: small),
            ],
          ),
        ],
        if (planFinished) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Your plan is finished, so the Plan tab is clear. Ask the coach '
            'whenever you want to start the next one.',
            style: AppType.body,
          ),
        ],
      ],
    );
  }
}

/// "Was this a race?", on a run that looks like one.
///
/// A quiet row rather than a banner: most runs near 5 or 10 km are training,
/// and a line that shouted on every one of them would be ignored on the day it
/// was right.
class RaceOffer extends StatelessWidget {
  const RaceOffer({super.key, required this.label, required this.onTap});

  /// The race the run looks like: "Half marathon".
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const title = 'Was this a race?';
    final detail =
        'Mark it as your ${midSentenceRaceName(label)} and add your '
        'official time.';
    return RuledTable(
      rows: <RuledRow>[
        RuledRow(
          onTap: onTap,
          semanticsLabel: '$title $detail',
          cells: <RuledCell>[
            const RuledCell.fit(
              Padding(
                padding: EdgeInsets.only(right: AppSpacing.md),
                child: Icon(
                  Icons.flag_outlined,
                  size: 20,
                  color: AppColors.textLabel,
                ),
              ),
            ),
            RuledCell(
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: AppType.text(16, weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(detail, style: AppType.body),
                  ],
                ),
              ),
            ),
            const RuledCell.fit(
              Icon(Icons.chevron_right_rounded, color: AppColors.textLabel),
            ),
          ],
        ),
      ],
    );
  }
}
