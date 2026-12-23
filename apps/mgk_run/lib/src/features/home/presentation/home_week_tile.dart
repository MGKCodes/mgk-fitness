import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../../coaching/domain/prescribed_distance.dart';
import '../../coaching/domain/training_history.dart';
import '../../coaching/domain/training_plan.dart';
import '../../coaching/presentation/session_labels.dart';
import 'home_section.dart';

/// Where the week stands: two figures, what is next, and a way to add a run
/// the phone could not track. The days themselves are [HomeWeekStrip], on the
/// first screen.
///
/// The same section with and without a plan. With one the first figure counts
/// sessions; without one it counts **runs**. A runner who never buys a plan
/// does not get this emptied out
/// ([ADR-0019](../../../../docs/decisions/0019-onboarding-is-two-moments.md)).
class HomeWeekTile extends StatelessWidget {
  const HomeWeekTile({
    super.key,
    required this.now,
    required this.unit,
    this.week,
    this.standing,
    this.runDays = const <RunDay>[],
    this.onOpenPlan,
    this.onAddTreadmillRun,
  });

  final DateTime now;
  final UnitSystem unit;

  /// This week's prescribed sessions, when a plan exists.
  final TrainingWeek? week;

  /// Where the week stands. Null only for a caller that has not worked one out
  /// — every runner has a week, and a runner with no plan still has the
  /// distance half of it.
  final WeekStanding? standing;

  /// Monday to Sunday of the current week, off the run log. The last row of the
  /// consistency grid Home already builds, so this costs no new derivation.
  final List<RunDay> runDays;

  /// Opens the Plan tab. Only wired when there is a plan to open onto: sending
  /// a runner who has not bought one to the tab that sells it, from a tile
  /// about their own week, would be an advert wearing a fact's clothes.
  final VoidCallback? onOpenPlan;

  /// Opens the add-a-run form, already set to Treadmill. Null hides the row:
  /// a build with nowhere to write a run has nothing to offer here.
  ///
  /// **On this tile because this tile is where the run will show up.** A
  /// treadmill run is a run the phone did not see, added to the week by hand,
  /// and the week is what changes when it is: a dot on its day and its
  /// distance in the total. It was a lone button on the today card for one
  /// build, which is the card about the run the phone *can* record.
  final VoidCallback? onAddTreadmillRun;

  @override
  Widget build(BuildContext context) {
    final plan = week;
    final ran = standing?.ranMeters ?? 0;
    final next = plan == null ? null : nextRunAfter(plan, now.weekday);

    return HomeSection(
      title: 'This week',
      onTap: plan == null ? null : onOpenPlan,
      child: RuledTable(
        inset: AppSpacing.screen,
        rows: <RuledRow>[
          if (plan == null)
            // A dash, not a zero. A week nothing has happened in has no count
            // to report.
            factRow('Runs', _ranDays == 0 ? '—' : '$_ranDays')
          else
            // Zero *is* a fact here, because the denominator gives it one.
            factRow(
              'Sessions',
              standing == null
                  ? '—'
                  : '${standing!.done} of ${standing!.sessions}',
            ),
          factRow(
            'Distance',
            // The distance a runner actually covered, to a decimal.
            // Prescriptions round; achievements do not.
            ran <= 0
                ? '—'
                : Distance.meters(ran).format(unit, fractionDigits: 1),
          ),
          if (next != null)
            wordsRow(
              // No time of day: a session later in the week has no hour
              // attached to it, and inventing one is what [sessionNameAt] and
              // [sessionName] exist to keep apart.
              'Next · ${sessionName(next).toLowerCase()} '
              '${formatPrescribed(next.distanceMeters, unit)}'
              ' on ${weekdayLongName(next.weekday)}',
            ),
          if (onAddTreadmillRun != null) _addRun(onAddTreadmillRun!),
        ],
      ),
    );
  }

  int get _ranDays => runDays.where((d) => d == RunDay.ran).length;

  /// The whole row is the target.
  RuledRow _addRun(VoidCallback onTap) => RuledRow(
    height: 62,
    onTap: onTap,
    cells: <RuledCell>[
      RuledCell(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Add a treadmill run',
              style: AppType.text(16, weight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            Text(
              'For a run the phone could not track',
              style: AppType.text(14, color: AppColors.textLabel),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
      const RuledCell.fit(
        Padding(
          padding: EdgeInsets.only(left: AppSpacing.md),
          child: Icon(Icons.add, size: 24, color: AppColors.textPrimary),
        ),
      ),
    ],
  );
}
