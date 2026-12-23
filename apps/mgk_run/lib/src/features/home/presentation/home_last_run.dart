import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../coaching/domain/coach_access.dart';
import '../../coaching/domain/prescribed_distance.dart';
import '../../coaching/domain/training_plan.dart';
import '../../coaching/presentation/session_labels.dart';
import '../../history/presentation/run_tile.dart' show shortRunDate;
import '../../recording/domain/run_summary.dart';
import 'home_section.dart';

/// What the coach asked for on the day of a run, so the run can be read against
/// it.
///
/// Assembled by the shell rather than here, because working out *which* session
/// a run answers needs the plan and the log together and this widget has only
/// one of them.
class PlannedAgainst {
  const PlannedAgainst({required this.session, this.targetPace});

  final PlannedSession session;

  /// The pace the session was asking for, or null when the profile has no time
  /// trial to derive one from. Null draws no pace row rather than a guessed one.
  final Pace? targetPace;
}

/// The most recent run, and — for a runner who pays for a coach — what it was
/// measured against.
///
/// **This replaced four lifetime tiles.** Home used to carry Longest run,
/// Fastest pace and Runs logged: facts about a career, on the screen a runner
/// opens to find out about a day. They live on Profile, which is the page about
/// the runner rather than the week, and Home is left with the two things it is
/// actually for — the plan, and what just happened.
///
/// **The free product is whole here.** Distance, pace and time are the runner's
/// own numbers and are never gated; a tracker that hides your own pace behind a
/// paywall is not a tracker. What is bought is the coach's reading — the
/// comparison against what was asked for — which only exists at all when there
/// is a plan to be asked by.
class LastRunCard extends StatelessWidget {
  const LastRunCard({
    super.key,
    required this.run,
    required this.unit,
    this.against,
    this.access = CoachAccess.free,
    this.onOpenRun,
    this.onUpgrade,
  });

  final RunSummary? run;
  final UnitSystem unit;

  /// The session this run answers, when it answers one. Null for an unplanned
  /// run, for a runner with no plan, and for a run that matched nothing — and
  /// in all three cases there is simply no comparison to draw, paid or not.
  final PlannedAgainst? against;

  final CoachAccess access;
  final void Function(RunSummary run)? onOpenRun;
  final VoidCallback? onUpgrade;

  @override
  Widget build(BuildContext context) {
    final last = run;
    return HomeSection(
      title: 'Last run',
      onTap: last == null || onOpenRun == null ? null : () => onOpenRun!(last),
      child: last == null
          ? RuledTable(
              inset: AppSpacing.screen,
              rows: <RuledRow>[
                wordsRow('Your latest run lands here, with how it went.'),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _figures(last),
                if (against != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  if (access.isSubscribed)
                    _AgainstThePlan(against: against!, run: last, unit: unit)
                  else
                    _Locked(onUpgrade: onUpgrade),
                ],
              ],
            ),
    );
  }

  Widget _figures(RunSummary last) => RuledTable(
    inset: AppSpacing.screen,
    rows: <RuledRow>[
      // Named the way a run is named once it has happened and its hour is
      // known — "Morning run" — which is the half of the naming rule a
      // planned Thursday cannot have.
      RuledRow(
        height: 44,
        cells: <RuledCell>[
          RuledCell(
            Text(
              runName(last.startedAt),
              style: AppType.text(16, weight: FontWeight.w600),
            ),
          ),
          RuledCell.fit(
            Text(
              shortRunDate(last.startedAt),
              style: AppType.text(15, color: AppColors.textQuiet),
            ),
          ),
        ],
      ),
      // Earned precision. A distance somebody actually covered keeps its
      // decimal — prescriptions round, achievements do not.
      factRow(
        'Distance',
        Distance.meters(last.distanceMeters).format(unit, fractionDigits: 1),
      ),
      factRow(
        'Pace',
        last.avgPaceSecondsPerKm == null
            ? '—'
            : Pace.secondsPerKilometer(last.avgPaceSecondsPerKm!).format(unit),
      ),
      factRow('Time', last.duration.hoursMinutesSeconds),
    ],
  );
}

/// What was asked for, beside what was done.
///
/// The ask first, then the run. A runner reading their own effort should meet
/// the standard before the mark, or the mark reads as a grade.
///
/// **Nothing here calls a run good or bad.** `fulfils` already knows whether a
/// session was answered — a ±12% band with a floor — and that is used to say
/// *done* or *off the session*, which is a fact about the session rather than
/// a judgement of the runner. The interpretation is the coach's job and it has
/// a conversation to do it in.
class _AgainstThePlan extends StatelessWidget {
  const _AgainstThePlan({
    required this.against,
    required this.run,
    required this.unit,
  });

  final PlannedAgainst against;
  final RunSummary run;
  final UnitSystem unit;

  @override
  Widget build(BuildContext context) {
    final session = against.session;
    final done = fulfils(session, run.distanceMeters, unit: unit);

    return RuledTable(
      inset: AppSpacing.screen,
      header: _header(done ? 'Session done' : 'Off the session'),
      rows: <RuledRow>[
        _row(
          what: 'Asked',
          detail: sessionName(session),
          distance: formatPrescribed(session.distanceMeters, unit),
          pace: against.targetPace?.format(unit),
          weight: FontWeight.w400,
        ),
        _row(
          what: 'Ran',
          detail: runName(run.startedAt),
          distance: Distance.meters(
            run.distanceMeters,
          ).format(unit, fractionDigits: 1),
          pace: run.avgPaceSecondsPerKm == null
              ? null
              : Pace.secondsPerKilometer(run.avgPaceSecondsPerKm!).format(unit),
          weight: FontWeight.w600,
        ),
      ],
    );
  }

  static RuledRow _row({
    required String what,
    required String detail,
    required String distance,
    required String? pace,
    required FontWeight weight,
  }) => RuledRow(
    height: 56,
    semanticsLabel: <String>[what, detail, distance, ?pace].join(', '),
    cells: <RuledCell>[
      RuledCell.label(
        58,
        Text(what, style: AppType.text(15, color: AppColors.textLabel)),
      ),
      RuledCell(Text(detail, style: AppType.text(16, weight: weight))),
      // Two lines, so a mile pace beside a long name still fits the narrowest
      // phone.
      RuledCell.end(
        92,
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              distance,
              style: AppType.text(16, weight: weight, tabular: true),
            ),
            if (pace != null)
              Text(
                pace,
                style: AppType.text(
                  14,
                  color: AppColors.textQuiet,
                  tabular: true,
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

RuledHeader _header([String? verdict]) => RuledHeader(
  height: 36,
  cells: <RuledCell>[
    RuledCell(
      Text(
        'Against the plan',
        style: AppType.text(
          14,
          weight: FontWeight.w500,
          color: AppColors.textBody,
        ),
      ),
    ),
    if (verdict != null)
      RuledCell.fit(
        Text(
          verdict,
          style: AppType.text(
            14,
            weight: FontWeight.w500,
            color: AppColors.textBody,
          ),
        ),
      ),
  ],
);

/// The paid comparison, not shown.
///
/// **It says what is behind it rather than only that something is.** The rows
/// are drawn in the shape they will take, dimmed, so the upgrade is a
/// proposition rather than a mystery.
class _Locked extends StatelessWidget {
  const _Locked({this.onUpgrade});

  final VoidCallback? onUpgrade;

  static const Widget _bar = SizedBox(
    height: 9,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.elevated,
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.pill)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // The shape of the thing, at a weight that cannot be mistaken for
        // data. Only the heading is read out.
        RuledTable(
          inset: AppSpacing.screen,
          header: _header(),
          rows: <RuledRow>[
            for (final what in const <String>['Asked', 'Ran'])
              RuledRow(
                height: 36,
                cells: <RuledCell>[
                  RuledCell.label(
                    58,
                    ExcludeSemantics(
                      child: Text(
                        what,
                        style: AppType.text(15, color: AppColors.textTertiary),
                      ),
                    ),
                  ),
                  const RuledCell.drawing(_bar),
                  const RuledCell.fit(
                    Padding(
                      padding: EdgeInsets.only(left: AppSpacing.lg),
                      child: SizedBox(width: 64, child: _bar),
                    ),
                  ),
                ],
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.lg,
            AppSpacing.screen,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Upgrade to see this stat',
                style: AppType.text(16, weight: FontWeight.w600),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Your own numbers are always yours. A coach reads them '
                'against the session you were set.',
                style: AppType.body,
              ),
              if (onUpgrade != null) ...<Widget>[
                const SizedBox(height: AppSpacing.lg),
                PillButton(
                  label: 'See what a coach adds',
                  kind: PillButtonKind.quiet,
                  size: PillButtonSize.compact,
                  onPressed: onUpgrade,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
