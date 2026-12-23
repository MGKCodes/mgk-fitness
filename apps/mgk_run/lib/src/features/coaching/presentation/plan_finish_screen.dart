import 'dart:async';

import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../../recording/domain/run_point.dart';
import '../../recording/domain/run_summary.dart';
import '../../recording/presentation/finished_page.dart';
import '../../recording/presentation/finished_pieces.dart';
import '../../recording/presentation/finished_words.dart';
import '../domain/prescribed_distance.dart';
import '../domain/race_day.dart';
import '../domain/stored_plan.dart';
import 'block_arc.dart';

/// The end of a block: what they ran, what it took, and what the coach makes
/// of it.
///
/// **Sixteen weeks deserve more than a status change**, and until this existed
/// that was all there was — the plan quietly stopped being active the next time
/// somebody built another one (ADR-0027). This is the one screen in the app
/// that is about a period of time rather than about a day.
///
/// **Assembled out of what already existed, deliberately.** It is the page a
/// finished run stands on, with the same headline, a quiet label over one large
/// figure,
/// because a runner has been reading that screen for sixteen weeks and knows
/// where to look. What changes is which figure: a run's headline is its
/// distance, and here the distance was decided in January and the *time* is the
/// news. [BlockArc] is drawn at the end of its own progression rather than
/// partway along it. The coach's line is
/// derived in Dart like every other thing the coach says about a number
/// (`RunNote`, `CoachNote`), and the way past it is the conversation, which is
/// where anything needing judgement has always gone. Nothing here is a new
/// visual language and nothing here is a new coach mechanism.
///
/// **It is shown for a runner who did not race, too.** They trained for eleven
/// weeks and then could not start, and a screen that went quiet on them would
/// be the app agreeing that only the race counted.
class PlanFinishScreen extends StatelessWidget {
  const PlanFinishScreen({
    super.key,
    required this.plan,
    required this.runs,
    this.result,
    this.unit = UnitSystem.metric,
    this.onAskCoach,
    this.onDone,
  });

  /// The block that just ended. Still the full stored plan — the arc is the
  /// point of the screen, so this is one of the few places that wants it.
  final StoredPlan plan;

  /// The runner's log. Filtered to the plan's own window here, because a third
  /// marathon sits on top of years of running and totalling the lot would be
  /// reporting their life rather than the thing that just ended.
  final List<RunSummary> runs;

  /// What they ran, or null for a runner who did not race.
  final RaceResult? result;

  final UnitSystem unit;

  /// Opens the conversation with an opener already written. Null in a build
  /// with no coach behind it, and then the offer is simply absent rather than
  /// inert — the same rule `RunSummaryScreen.onAskCoach` follows.
  final void Function(String opener)? onAskCoach;

  final VoidCallback? onDone;

  /// Between one section and the next, as on a finished run.
  static const double _gap = 28;

  @override
  Widget build(BuildContext context) {
    final ran = runsDuring(plan, runs);
    final verdict = raceVerdict(
      plan: plan,
      result: result,
      runs: runs,
      unit: unit,
    );
    final meters = ran.fold<double>(0, (sum, r) => sum + r.distanceMeters);
    final int weeks = plan.skeleton.weeks.length;
    final VoidCallback? done = onDone;

    final List<Widget> sections = <Widget>[
      FinishedCoach(
        headline: verdict.headline,
        detail: verdict.detail,
        askLabel: verdict.headline,
        onAsk: onAskCoach == null
            ? null
            : () => onAskCoach!(
                raceChatOpener(
                  profile: plan.profile,
                  result: result,
                  unit: unit,
                ),
              ),
      ),
      // What it took. The arc at the end of itself rather than partway along:
      // the marker sits on the last week, which is the one time this shape has
      // ever been drawn complete.
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const FinishedHeading('The training'),
          ExcludeSemantics(
            child: BlockArc(
              weeks: plan.skeleton.weeks,
              currentIndex: weeks,
              height: 72,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FiguresTable(<Figure>[
            (name: 'Weeks', shown: '$weeks', said: 'Weeks, $weeks'),
            (name: 'Runs', shown: '${ran.length}', said: 'Runs, ${ran.length}'),
            (
              name: 'Distance',
              // Rounded to the kilometre: this is a season's total and the last
              // decimal of it is noise, not precision.
              shown: Distance.meters(meters).format(unit, fractionDigits: 0),
              said: 'Distance, ${sayDistance(meters, unit, fractionDigits: 0)}',
            ),
          ]),
        ],
      ),
      Text(
        // Said plainly rather than left to be discovered. The Plan tab is about
        // to be empty, and a runner who does not know why would reasonably
        // think something had gone wrong.
        'Your plan is finished, so the Plan tab is clear. Ask the coach '
        'whenever you want to start the next one.',
        style: AppType.body,
      ),
    ];

    return FinishedPage(
      // Flat and factual, so it does not compete with the verdict below it, and
      // so it reads the same to a runner who did not start. "Complete" would be
      // a judgement about them; "finished" is a statement about the plan, which
      // is the only thing this screen is entitled to close.
      title: 'Plan finished',
      points: const <RunPoint>[],
      justFinished: true,
      // The plan is closed on disk by the time this is pushed, so there is
      // nothing behind it to return to: going "back" would land on a Home that
      // has already moved on, which reads as the app having lost the thing it
      // just showed them.
      wayOut: false,
      onEdit: null,
      onDone: done == null
          ? null
          : () {
              unawaited(AppHaptics.commit());
              done();
            },
      children: <Widget>[
        // The result leads, and it is the largest thing on the screen. It is
        // the number they will still know in five years.
        Entrance(
          child: _Result(result: result, unit: unit, plan: plan),
        ),
        for (final (int i, Widget section) in sections.indexed) ...<Widget>[
          SizedBox(height: i == 0 ? 18 : _gap),
          Entrance(index: i + 1, child: section),
        ],
      ],
    );
  }
}

/// The finish time, or its absence.
class _Result extends StatelessWidget {
  const _Result({required this.result, required this.unit, required this.plan});

  final RaceResult? result;
  final UnitSystem unit;
  final StoredPlan plan;

  @override
  Widget build(BuildContext context) {
    final r = result;

    if (r == null) {
      return Text(
        // Not "You did not race". That is true and it is also the least useful
        // sentence available, because it names the one part of the block that
        // did not happen and none of the parts that did. The number is the
        // plan's own arc rather than a figure of speech: a screen that said
        // "sixteen weeks" over a nine-week block would be the app being warm
        // and wrong at the same time.
        '${plan.skeleton.weeks.length} weeks of running do not stop '
        'counting because a race did not happen.',
        style: AppType.title,
      );
    }

    final Pace pace = Pace.secondsPerKilometer(r.paceSecondsPerKm);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        FinishedNumeral(
          over: describeGoal(r.distanceMeters, unit),
          value: r.time.inSeconds.toDouble(),
          format: (s) => Duration(seconds: s.round()).hoursMinutesSeconds,
          said: 'Race time, ${sayDuration(r.time)}',
          countUp: true,
        ),
        FigureLine(<Figure>[
          (
            name: 'Average pace',
            shown: pace.format(unit),
            said: 'Average pace, ${sayPace(pace, unit)}',
          ),
        ]),
        // **Both figures, where they differ.** A chip time and a watch time a
        // minute apart is the ordinary outcome of a big race, and hiding the
        // one the runner did not confirm would leave them looking at a number
        // their own phone disagrees with and nothing to explain it.
        if (r.disagrees) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Text(
            'Your phone had ${r.watchTime!.hoursMinutesSeconds}'
            '${r.watchDistanceMeters == null ? '' : ' over ${Distance.meters(r.watchDistanceMeters!).format(unit, fractionDigits: 2)}'}'
            '. The time above is the one you gave me.',
            style: AppType.body,
          ),
        ],
      ],
    );
  }
}
