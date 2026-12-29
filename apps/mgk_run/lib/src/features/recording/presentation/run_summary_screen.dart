import 'dart:async';

import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../../coaching/domain/coach_off.dart';
import '../../coaching/domain/plan_history.dart';
import '../../coaching/domain/prescribed_distance.dart' show fulfils, raceName;
import '../../coaching/domain/race_finish.dart';
import '../../coaching/domain/run_note.dart';
import '../../coaching/domain/screen_words.dart';
import '../../coaching/domain/training_plan.dart';
import '../../coaching/presentation/coach_reportable.dart';
import '../../coaching/presentation/session_labels.dart' show sessionName;
import '../data/run_recovery.dart' show kRecoveredRunNote;
import '../domain/best_effort.dart';
import '../domain/race_breakdown.dart';
import '../domain/run_race.dart';
import '../domain/run_summary.dart';
import '../domain/shown_splits.dart';
import 'finished_feel.dart';
import 'finished_page.dart';
import 'finished_pieces.dart';
import 'finished_review.dart';
import 'finished_words.dart';
import 'folded_splits.dart';
import 'race_parts.dart';
import 'race_sheet.dart';
import 'run_map_screen.dart';

/// What saving a race did, so the screen can say so.
enum RaceSaveOutcome {
  /// The run's race was written.
  saved,

  /// It was written, and it was the race the active plan was aimed at, so the
  /// plan closed with it (ADR-0027, reached from the run rather than from
  /// Home's card).
  savedAndPlanFinished,
}

/// Post-run summary: the route, the headline distance, the stats that exist,
/// per-split pace, and what the coach makes of the run. Absent data (no route,
/// no HR, treadmill/manual) is simply not shown — never an error state, and the
/// coach's note is no different: a run there is nothing true to say about shows
/// nothing.
///
/// **Two arrivals at one screen, and only one of them is an arrival.** Opened
/// from the log it is a record being looked up. Reached by pressing Finish it
/// is the end of the thing the run was, and the first field test found out what
/// happens when that is not distinguished: the screen was not reached at all —
/// `_finish()` popped — so an hour of effort ended with the display going away.
/// [justFinished] is what separates the two, and it is deliberately small: the
/// title, the date line, and a Done that has somewhere to go. Everything else
/// is the same screen because it is the same run.
///
/// **A race is drawn differently, and that is the one branch on what the run
/// was** (ADR-0049). A training run leads with how far; a race was decided in
/// advance how far, so it leads with the time (the official one where the
/// runner gave it), then where it stands among their races, how it was run,
/// and the plan behind it. The splits fold away on both: twenty-two rows was
/// the bottom half of a half marathon's screen.
///
/// Stateful only for the race. Marking a run as one, or adding the chip time a
/// few hours later, redraws this screen in place rather than sending the
/// runner back to the log to open it again.
class RunSummaryScreen extends StatefulWidget {
  const RunSummaryScreen({
    super.key,
    required this.summary,
    this.unit = UnitSystem.metric,
    this.onDone,
    this.onEdit,
    this.onAskCoach,
    this.coachIsOff = false,
    this.history = const <RunSummary>[],
    this.plannedSession,
    this.justFinished = false,
    this.onSaveRace,
    this.racePlan,
    this.planFinished = false,
    this.feel,
    this.review,
  });

  final RunSummary summary;

  /// Writes the run's race (marked, corrected, or cleared with null) and
  /// answers what happened, or null when it could not be saved. Null hides
  /// every way to mark a race: a summary of seeded data has no row to write.
  final Future<RaceSaveOutcome?> Function(RunRace? race)? onSaveRace;

  /// The plan that was aimed at this run's race day, if one was. Only drawn
  /// once the run is a race; without a plan the training section is absent.
  final LabelledPlan? racePlan;

  /// The plan behind this race closed on the way here (Home's card), so the
  /// training section says the Plan tab is now clear.
  final bool planFinished;

  /// How the run felt: asked on a run just finished, and a row on any other
  /// that has it. Null where nobody could say, as on seeded data.
  final RunFeelAnswer? feel;

  /// What the coach wrote about this run, which takes the place of the app's
  /// own remark when it comes. Null where nothing could.
  final RunReview? review;

  /// Corrects this run's numbers. Null hides the action. The route is never
  /// touched — see `AppDatabase.updateRunDetails`.
  final VoidCallback? onEdit;

  /// Takes the run to the coach. Null in a build with no coach behind it, and
  /// then the affordance is simply absent rather than inert.
  ///
  /// **The point of a note is that there is more to ask.** `RunNote` says one
  /// true thing and stops — that is its whole design, a coach who says five
  /// things about one run is not coaching — and this is the way past that
  /// ceiling, at the moment the runner cares most about the answer.
  final VoidCallback? onAskCoach;

  /// Whether the coach is off for want of the runner's yes. Its line says so,
  /// and what the app found in the run stays, under it.
  final bool coachIsOff;

  final UnitSystem unit;
  final VoidCallback? onDone;

  /// Whether this run was finished seconds ago rather than looked up.
  final bool justFinished;

  /// The runner's other runs, which is what lets the coach say anything
  /// comparative about this one. Passing the whole history is fine — this run
  /// is filtered out of it. Empty means the note falls back to what the run
  /// says about itself, which is usually silence.
  final List<RunSummary> history;

  /// The session prescribed for the day of this run, when it fell on a planned
  /// day. Null on an unplanned day or a rest day.
  final PlannedSession? plannedSession;

  @override
  State<RunSummaryScreen> createState() => _RunSummaryScreenState();
}

class _RunSummaryScreenState extends State<RunSummaryScreen> {
  /// The run as it stands now: the summary handed in, with whatever race the
  /// runner has marked on it since.
  late RunSummary _summary = widget.summary;

  /// The plan closed because this race was marked, which the training section
  /// says so the empty Plan tab is not a surprise.
  late bool _planFinished = widget.planFinished;

  /// What went wrong the last time a race was saved, until the next try.
  String? _problem;

  /// The splits in the runner's unit. Kept, because cutting a long run into
  /// miles walks every fix in it.
  late ShownSplits _shown = shownSplits(widget.summary, widget.unit);

  @override
  void didUpdateWidget(RunSummaryScreen old) {
    super.didUpdateWidget(old);
    if (old.unit != unit) _shown = shownSplits(_summary, unit);
  }

  RunSummary get summary => _summary;
  UnitSystem get unit => widget.unit;
  List<RunSummary> get history => widget.history;
  bool get justFinished => widget.justFinished;
  VoidCallback? get onDone => widget.onDone;
  VoidCallback? get onEdit => widget.onEdit;
  VoidCallback? get onAskCoach => widget.onAskCoach;

  /// Opens the race sheet and writes what the runner says.
  ///
  /// The screen changes only once the write has succeeded: a race shown as
  /// marked over a row that never took it would be the screen and the log
  /// disagreeing about the same run, which is the failure ADR-0023 exists for.
  Future<void> _editRace() async {
    final save = widget.onSaveRace;
    if (save == null) return;
    final answer = await RaceSheet.show(context, run: _summary, unit: unit);
    if (answer == null || !mounted) return;
    if (_problem != null) setState(() => _problem = null);
    final outcome = await save(answer.race);
    if (!mounted) return;
    if (outcome == null) {
      setState(() => _problem = 'The race could not be saved. Try again.');
      return;
    }
    unawaited(AppHaptics.commit());
    setState(() {
      _summary = _summary.withRace(answer.race);
      if (outcome == RaceSaveOutcome.savedAndPlanFinished) {
        _planFinished = true;
      }
    });
  }

  /// Only where there is a row to answer into.
  bool get _asksHowItFelt => justFinished && widget.feel?.save != null;

  /// The word for how it felt, on a run that is not asking.
  String? get _felt => _asksHowItFelt ? null : widget.feel?.feel?.word;

  @override
  Widget build(BuildContext context) {
    Widget page() {
      final race = summary.race;
      return race == null ? _buildRun() : _buildRace(race);
    }

    final feel = widget.feel;
    // The question draws its own answer. The row is part of the page, and
    // changes when the run is edited from it.
    return feel == null || _asksHowItFelt
        ? page()
        : ListenableBuilder(listenable: feel, builder: (_, _) => page());
  }

  /// Between one section and the next.
  static const double _gap = 28;

  /// The page with [sections] down it, the first closest to the figures.
  ///
  /// **The one screen in the app that has earned an entrance.** It arrives the
  /// instant a run ends, at the one moment somebody is certainly looking at the
  /// phone, and every figure on it is a fact they just went and made. The order
  /// they come in is the order they matter in.
  Widget _page({
    required String title,
    required Widget headline,
    required List<Widget> sections,
  }) => FinishedPage(
    title: title,
    points: summary.points,
    justFinished: justFinished,
    problem: _problem,
    onEdit: onEdit,
    // Only when there is somewhere to go. A run opened from the log is left by
    // the way back, and its Done was a dead control at the foot of every run.
    onDone: onDone == null
        ? null
        : () {
            // Closing a finished run is the end of the thing the run was, so
            // it is felt rather than merely acted on.
            unawaited(AppHaptics.commit());
            onDone!();
          },
    children: <Widget>[
      Entrance(child: headline),
      for (final (int i, Widget section) in sections.indexed) ...<Widget>[
        SizedBox(height: i == 0 ? 18 : _gap),
        Entrance(index: i + 1, child: section),
      ],
    ],
  );

  /// The coach's read of the run: what it wrote, or until then what the app
  /// found by itself ([headline], [detail]). Null when there is neither and
  /// nowhere to ask.
  Widget? _coachSays({
    required String? headline,
    required String? detail,
    required String askLabel,
  }) {
    if (widget.coachIsOff && onAskCoach != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          CoachBar(line: CoachOff.line, onTap: onAskCoach),
          if (headline != null || detail != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            if (headline != null && detail != null)
              FinishedFinding(headline: headline, detail: detail)
            else
              Text(
                headline ?? detail!,
                style: headline != null ? AppType.finding : AppType.body,
              ),
          ],
        ],
      );
    }
    Widget says(ScreenWords? written) {
      final said = FinishedCoach(
        headline: written?.headline ?? headline,
        detail: written?.text ?? detail,
        askLabel: askLabel,
        onAsk: onAskCoach,
        isNews: written != null,
      );
      // A model wrote it, so it can be reported where it is read.
      return CoachReportable(
        reply: written == null ? null : '${written.headline}\n${written.text}',
        child: said,
      );
    }

    final review = widget.review;
    if (review == null) {
      return headline == null && onAskCoach == null ? null : says(null);
    }
    return ListenableBuilder(
      listenable: review,
      builder: (context, _) {
        final written = review.words;
        final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
        final duration = still ? Duration.zero : AppMotion.base;
        // It may arrive while the app's own words are being read, so it takes
        // their place gently and the page below moves with it.
        return AnimatedSize(
          duration: duration,
          curve: AppMotion.entrance,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: duration,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: <Widget>[...previous, ?current],
            ),
            child: KeyedSubtree(
              key: ValueKey<ScreenWords?>(written),
              child: says(written),
            ),
          ),
        );
      },
    );
  }

  /// A training run leads with how far. Then the coach's read of it, a record
  /// where one was set, the rest of the figures, and the route and the splits.
  Widget _buildRun() {
    final note = RunNote.forRun(
      summary,
      history: history,
      planned: widget.plannedSession,
      unit: unit,
    );
    final offer = widget.onSaveRace == null
        ? null
        : suggestedRaceDistance(summary);
    final figures = _figures();
    return _page(
      // "Run complete", not "Run summary", when the run finished seconds ago.
      // A summary is something you go and look at; this is the thing arriving.
      title: justFinished ? 'Run complete' : 'Run summary',
      headline: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          FinishedNumeral(
            over: '$_when  ·  $_what',
            value: summary.distanceMeters,
            format: (m) =>
                Distance.meters(m).inDisplayUnit(unit).toStringAsFixed(2),
            unit: unit.distanceSuffix,
            said: 'Distance, ${sayDistance(summary.distanceMeters, unit)}',
            countUp: justFinished,
          ),
          FigureLine(<Figure>[
            (
              name: 'Time',
              shown: summary.duration.hoursMinutesSeconds,
              said: 'Time, ${sayDuration(summary.duration)}',
            ),
            if (_avgPace() case final Pace pace)
              (
                name: 'Average pace',
                shown: pace.format(unit),
                said: 'Average pace, ${sayPace(pace, unit)}',
              ),
            ?_heartRate(),
          ]),
        ],
      ),
      sections: <Widget>[
        // Present when there is a note, and also when there is only a way in.
        // Silence is a normal output of [RunNote], but a runner who wants to
        // know what their coach makes of an ordinary run should not have to go
        // and find the conversation to ask.
        ?_coachSays(
          headline: note?.headline,
          detail: note?.detail,
          askLabel: 'Ask your coach about this run',
        ),
        if (_asksHowItFelt) FinishedFeel(widget.feel!),
        // A record set, said once. Not saying it meant a runner could set
        // their fastest 10K and find out by opening a different tab.
        ?_RecordSection.of(_records()),
        // Only on a run near a race distance, so it is not on every Tuesday.
        if (offer != null)
          RaceOffer(
            label: raceLabel(offer, unit),
            onTap: () => unawaited(_editRace()),
          ),
        if (figures.isNotEmpty) FiguresTable(figures),
        ..._written(),
        ..._route(),
        ..._splits(),
        // Any run can be marked, not only one near a named distance: a 15 km
        // race or a 10-miler is still a race. Quiet and at the foot, because on
        // most runs it is the wrong question.
        if (offer == null &&
            widget.onSaveRace != null &&
            summary.type != 'treadmill')
          FinishedAction(
            label: 'Mark as a race',
            icon: Icons.flag_outlined,
            onPressed: () => unawaited(_editRace()),
          ),
      ],
    );
  }

  /// A race leads with the time, then what it means, how it was run, the plan
  /// behind it, and the run's own figures underneath.
  ///
  /// **The order is the order a runner asks the questions in** after a race:
  /// what was my time, is that good, where did it go right or wrong, what got
  /// me here. The measures a training run leads with (distance, pace) are
  /// answered by the headline already.
  Widget _buildRace(RunRace race) {
    final breakdown = raceBreakdownFor(
      summary.splits,
      race.distanceMeters,
      splitMeters: splitMetersFor(unit),
    );
    final standing = raceStandingFor(summary, history, unit: unit);
    final raceNote = breakdown == null
        ? null
        : raceNoteFor(breakdown, unit: unit);
    // Without a breakdown (no splits, or a recording too far from the course
    // to measure against), the run's own note is still true and still said.
    final runNote = raceNote == null
        ? RunNote.forRun(summary, history: history, unit: unit)
        : null;
    final plan = widget.racePlan;
    final figures = _figures();
    // The official time where the runner gave it and the phone's otherwise,
    // and the pace over the race distance rather than the trace's, so 2:00:30
    // over a half marathon reads 5:43 /km whatever the phone measured.
    final time = race.timeFor(summary.duration);
    final pace = Pace.secondsPerKilometer(
      time.inSeconds / (race.distanceMeters / 1000),
    );
    final label = raceLabel(race.distanceMeters, unit);

    return _page(
      title: justFinished ? 'Race complete' : 'Race summary',
      headline: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          FinishedNumeral(
            over: '$_when  ·  ${race.name ?? 'Race'}',
            value: time.inSeconds.toDouble(),
            format: (s) => Duration(seconds: s.round()).hoursMinutesSeconds,
            said: 'Race time, ${sayDuration(time)}',
            countUp: justFinished,
          ),
          FigureLine(<Figure>[
            (name: 'Race', shown: label, said: label),
            (
              name: 'Average pace',
              shown: pace.format(unit),
              said: 'Average pace, ${sayPace(pace, unit)}',
            ),
            ?_heartRate(),
          ]),
          const SizedBox(height: AppSpacing.md),
          RaceTimeLine(
            run: summary,
            race: race,
            unit: unit,
            onEdit: widget.onSaveRace == null
                ? null
                : () => unawaited(_editRace()),
          ),
        ],
      ),
      sections: <Widget>[
        ?_coachSays(
          headline: raceNote?.headline ?? runNote?.headline,
          detail: raceNote?.detail ?? runNote?.detail,
          askLabel: 'Ask your coach about this race',
        ),
        if (_asksHowItFelt) FinishedFeel(widget.feel!),
        if (standing != null)
          FinishedFinding(headline: standing.headline, detail: standing.detail),
        ?_RecordSection.of(recordsInsideRace(_records(), race)),
        if (breakdown != null)
          RaceBreakdownSection(breakdown: breakdown, unit: unit),
        if (plan != null)
          RaceBuildUpSection(
            buildUp: buildUpFor(plan, history),
            unit: unit,
            planFinished: _planFinished,
          ),
        if (figures.isNotEmpty) FiguresTable(figures),
        ..._written(),
        ..._route(),
        ..._splits(),
      ],
    );
  }

  /// "Just now" on a run that has this second stopped, and the date otherwise.
  ///
  /// Stamping `24 Aug 2026, 15:00` on a run somebody finished thirty seconds
  /// ago is filing it before they have looked at it.
  String get _when =>
      justFinished ? 'Just now' : _formatDate(summary.startedAt);

  /// What the run was: the day's session by its name where this run was it,
  /// and how it was recorded otherwise.
  ///
  /// Somebody who has just run "Threshold run, 4 × 1 km" was told "Outdoor run"
  /// by the page that followed. Only for a run that [fulfils] the session, and
  /// only outdoors: a jog on a threshold day is not the threshold run, and
  /// "Treadmill" and "Manual entry" say something the name would hide.
  String get _what {
    final PlannedSession? planned = widget.plannedSession;
    final String recorded = _typeLabel(summary.type);
    if (planned == null || recorded != _typeLabel('')) return recorded;
    return fulfils(planned, summary.distanceMeters, unit: unit)
        ? sessionName(planned)
        : recorded;
  }

  /// What is written on the run: the runner's own note, or the app's where it
  /// finished the run itself ("Recovered automatically").
  List<Widget> _written() {
    final text = summary.notes?.trim();
    if (text == null || text.isEmpty) return const <Widget>[];
    // The app's own note is saved with a dash in it, and older runs have it.
    final shown = text == kRecoveredRunNote
        ? 'Recovered automatically. The app closed before you pressed Finish, '
              'so recording stopped there.'
        : text;
    return <Widget>[
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const FinishedHeading('Notes'),
          Text(shown, style: AppType.body),
        ],
      ),
    ];
  }

  List<Widget> _route() => <Widget>[
    if (summary.hasRoute)
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const FinishedHeading('Route'),
          RunMapPreview(
            points: summary.points,
            // Derived here rather than stored: the trace carries every
            // crossing, and the splits below come from the same walk, so the
            // pin on the map and the row in the list can never disagree about
            // the fourth.
            markers: _shown.markers,
            unit: unit,
          ),
        ],
      ),
  ];

  List<Widget> _splits() => <Widget>[
    if (_shown.splits.isNotEmpty)
      FoldedSplits(
        splits: _shown.splits,
        unit: unit,
        heartRates: _shown.heartRates,
      ),
  ];

  /// The distances this run set a personal best over.
  ///
  /// **Strictly faster than everything before it, and never on a tie.** A
  /// repeat of a time already held is not a new record, and saying it is
  /// devalues the banner the one time it matters.
  ///
  /// Compared against [history] rather than a stored best, because the log is
  /// what Profile reads a moment later and two sources would eventually
  /// disagree. A run sharing this one's id is skipped: the log usually already
  /// contains the run being shown, and a run cannot beat itself.
  List<BestEffort> _records() {
    if (summary.bestEfforts.isEmpty) return const <BestEffort>[];
    final others = <RunSummary>[
      for (final run in history)
        if (run.id == null || run.id != summary.id) run,
    ];
    // The other runs as Profile counts them: a race at its own time rather
    // than the stretch inside it (ADR-0049), so a training run is not denied
    // a "fastest half" by a GPS figure the runner never ran.
    return <BestEffort>[
      for (final effort in summary.bestEfforts)
        if (others.every(
          (run) => run.recordEfforts.every(
            (prior) =>
                prior.distanceMeters != effort.distanceMeters ||
                prior.duration > effort.duration,
          ),
        ))
          effort,
    ];
  }

  /// The average heart rate, beside the time and the pace.
  ///
  /// A figure the runner typed on the edit form is theirs and wins over the one
  /// that was measured: a correction that did not show would look like a save
  /// that failed.
  Figure? _heartRate() {
    final bpm = summary.avgHr ?? summary.heart?.averageBpm;
    return bpm == null
        ? null
        : (
            name: 'Average heart rate',
            shown: '$bpm bpm',
            said: 'Average heart rate, ${sayHeartRate(bpm)}',
          );
  }

  /// The figures by name, from what this run actually has.
  ///
  /// **Absence is the common case, not the broken one.** Heart rate, energy and
  /// steps come from Health, where a denied read is indistinguishable from no
  /// data. Every one of them that is missing is a missing row: never a zero,
  /// which would be a claim, and never an error, which would scold a runner for
  /// a permission they were entitled to withhold (CLAUDE.md rule 6).
  List<Figure> _figures() {
    final heart = summary.heart;
    final maximum = summary.avgHr == null ? heart?.maximumBpm : null;
    final active = heart?.activeKilocalories?.round() ?? 0;
    final estimate = summary.caloriesEst?.round() ?? 0;
    final gain = summary.elevationGainMeters;
    final highest = summary.elevationMaxMeters;
    final steps = summary.steps;
    // Derived rather than sourced: cadence is steps over time, both of which
    // are already here. Elapsed rather than moving time, because moving time is
    // not recorded, so a long pause drags it down.
    final cadence = steps == null || summary.duration.inSeconds == 0
        ? null
        : (steps / (summary.duration.inSeconds / 60)).round();
    return <Figure>[
      if (_felt case final String felt)
        (name: 'How it felt', shown: felt, said: 'How it felt, $felt'),
      if (maximum != null)
        (
          name: 'Max heart rate',
          shown: '$maximum bpm',
          said: 'Max heart rate, ${sayHeartRate(maximum)}',
        ),
      // Active energy is not all the energy the body used, so it is named.
      if (active > 0)
        (
          name: 'Active energy',
          shown: '${_grouped(active)} kcal',
          said: 'Active energy, $active kilocalories',
        )
      else if (estimate > 0)
        (
          name: 'Calories (estimate)',
          shown: '${_grouped(estimate)} kcal',
          said: 'Calories, about $estimate kilocalories',
        ),
      // Two elevation figures, named apart: 167 m of gain over a 111 m maximum
      // is a pair of numbers that has to say which is which.
      if (gain != null)
        (
          name: 'Elevation gain',
          shown: Elevation.metres(gain).label(unit),
          said: 'Elevation gain, ${sayElevation(gain, unit)}',
        ),
      if (highest != null)
        (
          name: 'Max elevation',
          shown: Elevation.metres(highest).label(unit),
          said: 'Max elevation, ${sayElevation(highest, unit)}',
        ),
      if (steps != null)
        (name: 'Steps', shown: _grouped(steps), said: 'Steps, $steps'),
      if (cadence != null)
        (
          name: 'Average cadence',
          shown: '$cadence spm',
          said: 'Average cadence, $cadence steps per minute',
        ),
    ];
  }

  Pace? _avgPace() {
    if (summary.avgPaceSecondsPerKm != null) {
      return Pace.secondsPerKilometer(summary.avgPaceSecondsPerKm!);
    }
    if (summary.distanceMeters > 0) {
      return Pace.from(
        Distance.meters(summary.distanceMeters),
        summary.duration,
      );
    }
    return null;
  }
}

/// Thousands separated, because a step count is the one figure on this screen
/// that runs to five digits and `12468` is not a number anybody reads at a
/// glance. Written out rather than pulled from `intl`: the app carries no
/// locale machinery, and inventing one for a single comma would be a
/// dependency for a punctuation mark.
String _grouped(int value) {
  final digits = value.abs().toString();
  final out = StringBuffer(value < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

const List<String> _months = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _formatDate(DateTime at) {
  final hh = at.hour.toString().padLeft(2, '0');
  final mm = at.minute.toString().padLeft(2, '0');
  return '${at.day} ${_months[at.month - 1]} ${at.year}, $hh:$mm';
}

String _typeLabel(String type) => switch (type) {
  'treadmill' => 'Treadmill',
  'manual' => 'Manual entry',
  _ => 'Outdoor run',
};

/// "Fastest 10K yet", on the screen where it happened.
///
/// One section rather than one per distance: a long run can set three at once,
/// since 5K, 10K and half all fall inside a marathon, and three of these would
/// bury the run under its own confetti. Listed shortest first, which is the
/// order they were run through.
class _RecordSection extends StatelessWidget {
  const _RecordSection._(this.records);

  /// Null when none of [records] is at a distance with a name.
  static _RecordSection? of(List<BestEffort> records) {
    final named = <BestEffort>[
      for (final r in records)
        if (raceName(r.distanceMeters) != null) r,
    ];
    return named.isEmpty ? null : _RecordSection._(named);
  }

  final List<BestEffort> records;

  @override
  Widget build(BuildContext context) {
    final names = <String>[
      for (final r in records) raceName(r.distanceMeters)!,
    ];
    final what = names.length == 1
        ? names.single
        : '${names.take(names.length - 1).join(', ')} and ${names.last}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        FinishedFinding(
          headline: 'Fastest $what yet',
          // States the rule rather than only the result. A record set inside a
          // longer run is otherwise surprising: somebody who ran 12 km is not
          // expecting to be told about a 10K.
          detail: names.length == 1
              ? 'Your fastest unbroken stretch of it, in any run so far.'
              : 'Your fastest unbroken stretch of each, in any run so far.',
        ),
        const SizedBox(height: AppSpacing.md),
        // Every record beside its own time, or the one time reads against the
        // wrong name.
        FiguresTable(<Figure>[
          for (final r in records)
            (
              name: raceName(r.distanceMeters)!,
              shown: r.duration.hoursMinutesSeconds,
              said: '${raceName(r.distanceMeters)}, ${sayDuration(r.duration)}',
            ),
        ]),
      ],
    );
  }
}
