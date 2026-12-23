import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../../auth/presentation/form_pieces.dart' show QuietButton;
import '../../auth/presentation/photo_page.dart' show PageColumn;
import '../../recording/presentation/finished_pieces.dart';
import '../../recording/presentation/finished_words.dart';
import '../domain/race_day.dart';

/// What the runner answers when their race has been and gone: the time they
/// ran, or that they did not run it.
///
/// **The log answers first, and the runner corrects it.** A run recorded on the
/// day arrives here already filled in — its time on the drums, its distance
/// beside it — because completion is observed rather than asserted
/// ([ADR-0017](../../../../../docs/decisions/0017-the-coach-is-the-entry-point.md))
/// and a runner who tracked their own marathon should not have to type it in
/// again. What they can do is change the number, and that is the whole point of
/// the screen: in a chip-timed race the watch starts in the pen and stops at
/// the barrier, so the phone's time and the certificate's time are routinely a
/// minute apart. **Neither is wrong.** The sheet says so in as many words,
/// because a runner shown two different times for the same race will otherwise
/// assume the app has a bug.
///
/// The confirmed figure is what gets stored (ADR-0027). Storing what was
/// *confirmed* rather than re-deriving it later is deliberate: it is the same
/// argument `RunEditor` makes about refusing to repair a draft — a silent fix
/// would make the button the runner pressed a description of something other
/// than what got written — and it is what lets a GPS run be corrected or
/// deleted afterwards without rewriting a marathon time they will quote for
/// years.
///
/// A runner who did not race gets an answer of their own, and it is not tucked
/// away. Injury, a cancelled event, an entry never made: all ordinary, all
/// common, and every one of them leaves a plan active forever if there is no
/// way to say so.
class RaceResultSheet extends StatefulWidget {
  const RaceResultSheet({
    super.key,
    required this.race,
    this.observed,
    this.unit = UnitSystem.metric,
  });

  /// The race being closed out, already resolved for the plan's shape.
  final RaceOutlook race;

  /// What the log says they ran, or null when the phone recorded nothing.
  ///
  /// Null is ordinary rather than a problem: plenty of runners race on a watch,
  /// or leave the phone in a bag. It changes the sheet from "is this right?" to
  /// "what did you run?" and nothing else.
  final RaceResult? observed;

  final UnitSystem unit;

  /// Opens the sheet and completes with the runner's answer, or null if they
  /// backed out without saying.
  static Future<RaceAnswer?> show(
    BuildContext context, {
    required RaceOutlook race,
    RaceResult? observed,
    UnitSystem unit = UnitSystem.metric,
  }) => showModalBottomSheet<RaceAnswer>(
    context: context,
    isScrollControlled: true,
    // In large text it can be as tall as the phone, and stops at the clock.
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    constraints: const BoxConstraints(
      maxWidth: PageColumn.width + 2 * AppSpacing.screen,
    ),
    builder: (_) => RaceResultSheet(race: race, observed: observed, unit: unit),
  );

  @override
  State<RaceResultSheet> createState() => _RaceResultSheetState();
}

/// What the runner said, on the way back out of the sheet.
class RaceAnswer {
  const RaceAnswer({required this.closure, this.time});

  final PlanClosure closure;

  /// The finish time, when they gave one. Always null for
  /// [PlanClosure.didNotRace].
  final Duration? time;
}

class _RaceResultSheetState extends State<RaceResultSheet> {
  /// Seeded from the log where there is one, and zeroed otherwise.
  ///
  /// Zero is where a drum has to start when there is nothing to start it at —
  /// there is no "empty" position on a wheel. What zero must never be is an
  /// answer, which is what [_hasTime] is for.
  late int _hours = widget.observed?.time.inHours ?? 0;
  late int _minutes = widget.observed?.time.inMinutes.remainder(60) ?? 0;
  late int _seconds = widget.observed?.time.inSeconds.remainder(60) ?? 0;

  Duration get _time =>
      Duration(hours: _hours, minutes: _minutes, seconds: _seconds);

  /// A time of zero is not a result. It is the state a runner with no recorded
  /// run starts in, so the confirm is disabled rather than the sheet refusing
  /// them afterwards.
  bool get _hasTime => _time > Duration.zero;

  @override
  Widget build(BuildContext context) {
    final observed = widget.observed;
    final double end = screenFoot(context);
    // The buttons stay in view where that leaves room for the wheels. Larger
    // text needs more of it.
    final double text = math.max(1, MediaQuery.textScalerOf(context).scale(1));
    final bool pinned = MediaQuery.sizeOf(context).height > 540 * text;
    final Widget buttons = _buttons();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.only(top: AppSpacing.md),
          child: SheetHandle(),
        ),
        Flexible(
          child: ScrollEdgeFade(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.screen,
                0,
                AppSpacing.screen,
                pinned ? AppSpacing.lg : end,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Semantics(
                    header: true,
                    child: Text(
                      'Your ${midSentenceRaceName(widget.race.name)}',
                      style: AppType.text(
                        22,
                        weight: FontWeight.w600,
                        tracking: -0.3,
                        line: 28,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    observed == null
                        ? 'Nothing was recorded on the day, so tell me what '
                              'you ran and I will close the plan out.'
                        // Said before they look at the number, not after they
                        // notice it is wrong. The disagreement is the expected
                        // case in any chip-timed race and it is not a fault.
                        : 'This is what your phone recorded. If your chip '
                              'time is different, that is normal: put the '
                              'official one in and it is the one I will keep.',
                    style: AppType.body,
                  ),
                  if (observed != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.lg),
                    FiguresTable(_recorded(observed)),
                  ],
                  const SizedBox(height: AppSpacing.xl),
                  Semantics(
                    header: true,
                    child: Text(
                      'Finish time',
                      style: AppType.text(16, weight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _wheels(),
                  if (!pinned) ...<Widget>[
                    const SizedBox(height: AppSpacing.xl),
                    buttons,
                  ],
                ],
              ),
            ),
          ),
        ),
        if (pinned)
          Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.sm,
              AppSpacing.screen,
              end,
            ),
            child: buttons,
          ),
      ],
    );
  }

  /// What the phone made of the day.
  ///
  /// Shown as evidence rather than as the answer: it is what the runner is
  /// being asked to confirm or correct, and the line over it saying whose
  /// figures they are is what keeps a GPS distance of 42.61 km from reading as
  /// a claim that they ran a longer marathon than everyone else.
  List<Figure> _recorded(RaceResult observed) => <Figure>[
    (
      name: 'Time',
      shown: observed.time.hoursMinutesSeconds,
      said: 'Time, ${sayDuration(observed.time)}',
    ),
    if (observed.watchDistanceMeters case final double meters)
      (
        name: 'Distance',
        // Decimals, because this is a distance the runner covered rather than
        // one the plan asked for: prescriptions round where achievements do
        // not.
        shown: Distance.meters(meters).format(widget.unit, fractionDigits: 2),
        said: 'Distance, ${sayDistance(meters, widget.unit)}',
      ),
  ];

  Widget _wheels() => Row(
    children: <Widget>[
      Expanded(
        child: WheelPicker(
          label: 'Hours',
          min: 0,
          max: 12,
          initial: _hours,
          onChanged: (v) => setState(() => _hours = v),
        ),
      ),
      const SizedBox(width: AppSpacing.sm),
      Expanded(
        child: WheelPicker(
          label: 'Minutes',
          min: 0,
          max: 59,
          initial: _minutes,
          format: _twoDigits,
          onChanged: (v) => setState(() => _minutes = v),
        ),
      ),
      const SizedBox(width: AppSpacing.sm),
      Expanded(
        child: WheelPicker(
          label: 'Seconds',
          min: 0,
          max: 59,
          initial: _seconds,
          format: _twoDigits,
          onChanged: (v) => setState(() => _seconds = v),
        ),
      ),
    ],
  );

  Widget _buttons() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      PillButton(
        // The number in the label, so the thing being agreed to is on the
        // control that agrees to it rather than three wheels above.
        label: _hasTime
            ? 'That was my time · ${_time.hoursMinutesSeconds}'
            : 'Enter your time',
        onPressed: _hasTime
            ? () => Navigator.of(
                context,
              ).pop(RaceAnswer(closure: PlanClosure.raced, time: _time))
            : null,
      ),
      const SizedBox(height: AppSpacing.xs),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        children: <Widget>[
          QuietButton(
            // **Not "abandon".** The stored value is `abandoned` because that
            // is what the column has said since it was written, and nothing the
            // runner reads will ever use the word. Getting injured is not a
            // failure of character.
            label: 'I did not race in the end',
            onPressed: () => Navigator.of(
              context,
            ).pop(const RaceAnswer(closure: PlanClosure.didNotRace)),
          ),
          QuietButton(
            // Leaves the plan exactly as it is, and the card asking.
            label: 'Not now',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    ],
  );

  static String _twoDigits(int v) => v.toString().padLeft(2, '0');
}
