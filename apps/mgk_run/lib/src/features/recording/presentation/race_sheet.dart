import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../../auth/presentation/form_pieces.dart' show PillField, QuietButton;
import '../../auth/presentation/photo_page.dart' show PageColumn;
import '../../coaching/domain/prescribed_distance.dart' show raceName;
import '../../coaching/domain/race_finish.dart';
import '../domain/best_effort.dart';
import '../domain/run_race.dart';
import '../domain/run_summary.dart';

/// What the runner said in the race sheet, on the way back out.
///
/// [race] null means "this was not a race" — a real answer, distinct from
/// backing out of the sheet, which completes the sheet with no answer at all.
class RaceSheetAnswer {
  const RaceSheetAnswer(this.race);

  final RunRace? race;
}

/// Marks a run as a race, or corrects one: the distance, a name, and the time
/// on the certificate.
///
/// **The phone's time is already in the wheels.** A runner who looks their
/// result up and finds the phone was right taps Save and is done; one whose
/// chip time differs — the ordinary case, because the phone starts in the pen
/// and stops past the line — turns the wheels to it. The sheet says which is
/// which before they look at the number, for `RaceResultSheet`'s reason: two
/// times for one race reads as a bug unless somebody has said it is not one.
///
/// Only a time that differs from the phone's is stored as official. Saving the
/// phone's own figure untouched is the runner agreeing with it, not giving a
/// second source, and the race screen should not claim a chip time it never
/// had.
class RaceSheet extends StatefulWidget {
  const RaceSheet({
    super.key,
    required this.run,
    this.unit = UnitSystem.metric,
  });

  final RunSummary run;
  final UnitSystem unit;

  static Future<RaceSheetAnswer?> show(
    BuildContext context, {
    required RunSummary run,
    UnitSystem unit = UnitSystem.metric,
  }) => showModalBottomSheet<RaceSheetAnswer>(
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
    builder: (_) => RaceSheet(run: run, unit: unit),
  );

  @override
  State<RaceSheet> createState() => _RaceSheetState();
}

class _RaceSheetState extends State<RaceSheet> {
  RunRace? get _existing => widget.run.race;

  /// The named distance chosen, or null when the runner picked Other.
  late double? _named = _initialNamed();

  /// Filled only for a race already saved at a distance with no name. Made the
  /// first time Other is on screen, which on a new race is after [_named] has
  /// gone null, so it asks the race and not [_named].
  late final TextEditingController _other = TextEditingController(
    text: switch (_existing) {
      final RunRace race when _initialNamed() == null => _otherText(
        race.distanceMeters,
      ),
      _ => '',
    },
  );

  late final TextEditingController _nameText = TextEditingController(
    text: _existing?.name ?? '',
  );

  late final Duration _start =
      _existing?.timeFor(widget.run.duration) ?? widget.run.duration;
  late int _hours = _start.inHours;
  late int _minutes = _start.inMinutes.remainder(60);
  late int _seconds = _start.inSeconds.remainder(60);

  double? _initialNamed() {
    final existing = _existing;
    if (existing != null) {
      for (final meters in kRecordDistancesMeters) {
        if (sameRaceDistance(existing.distanceMeters, meters)) return meters;
      }
      return null;
    }
    return suggestedRaceDistance(widget.run) ??
        nearestRaceDistance(widget.run.distanceMeters);
  }

  String _otherText(double meters) {
    final d = Distance.meters(meters);
    final shown = widget.unit.isMetric ? d.kilometers : d.miles;
    return shown.toStringAsFixed(shown == shown.roundToDouble() ? 0 : 2);
  }

  /// The distance as typed under Other, in metres, or null when it is not a
  /// distance anybody races.
  double? get _otherMeters {
    final value = double.tryParse(_other.text.trim().replaceAll(',', '.'));
    if (value == null || value <= 0) return null;
    final meters = widget.unit.isMetric
        ? value * metersPerKilometer
        : value * metersPerMile;
    return meters > 250000 ? null : meters;
  }

  double? get _distance => _named ?? _otherMeters;

  Duration get _time =>
      Duration(hours: _hours, minutes: _minutes, seconds: _seconds);

  bool get _canSave => _distance != null && _time > Duration.zero;

  @override
  void dispose() {
    _other.dispose();
    _nameText.dispose();
    super.dispose();
  }

  void _save() {
    final distance = _distance;
    if (distance == null) return;
    final name = _nameText.text.trim();
    Navigator.of(context).pop(
      RaceSheetAnswer(
        RunRace(
          distanceMeters: distance,
          officialTime: _time == widget.run.duration ? null : _time,
          name: name.isEmpty ? null : name,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = _existing != null;
    final phone = widget.run.duration.hoursMinutesSeconds;
    final double keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final double end = keyboard > 0 ? AppSpacing.md : screenFoot(context);
    // The buttons stay in view where that leaves room for what they are about.
    // Larger text needs more of it.
    final double text = math.max(1, MediaQuery.textScalerOf(context).scale(1));
    final bool pinned =
        MediaQuery.sizeOf(context).height - keyboard > 540 * text;
    final Widget buttons = _buttons(editing);

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Column(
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
                        editing ? 'Your race' : 'Was this a race?',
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
                      'Pick the distance you entered. Your pace and sections '
                      'are measured against it.',
                      style: AppType.body,
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    _name('Distance'),
                    _distances(),
                    if (_named == null) ...<Widget>[
                      const SizedBox(height: AppSpacing.md),
                      PillField(
                        fieldKey: const ValueKey<String>('race-other-distance'),
                        controller: _other,
                        autofocus: !editing,
                        hint: 'Distance',
                        semanticsLabel:
                            'Distance in '
                            '${widget.unit.isMetric ? 'kilometres' : 'miles'}',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        action: TextInputAction.done,
                        formatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        ],
                        trailing: Center(
                          child: Text(
                            widget.unit.distanceSuffix,
                            style: AppType.text(16, color: AppColors.textLabel),
                          ),
                        ),
                        onChanged: (_) => setState(() {}),
                        onSubmitted: () => FocusScope.of(context).unfocus(),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),

                    // Before the name, which few races are given, so that the
                    // wheels are in view when the sheet opens. They are what
                    // the runner came to check.
                    _name('Official time'),
                    Text(
                      // Said before they look at the wheels, not after they
                      // notice the number differs from the one on their
                      // certificate.
                      'Your phone had $phone. If your chip time is different, '
                      'that is normal: put it in here and it is the one I will '
                      'keep.',
                      style: AppType.body,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _wheels(),
                    const SizedBox(height: AppSpacing.xl),

                    _name('Name, if you like'),
                    PillField(
                      fieldKey: const ValueKey<String>('race-name'),
                      controller: _nameText,
                      autofocus: false,
                      hint: 'What the race is called',
                      semanticsLabel: 'Name',
                      maxLength: 80,
                      capitals: TextCapitalization.words,
                      action: TextInputAction.done,
                      onSubmitted: () => FocusScope.of(context).unfocus(),
                    ),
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
      ),
    );
  }

  static Widget _name(String text) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Semantics(
      header: true,
      child: Text(text, style: AppType.text(16, weight: FontWeight.w600)),
    ),
  );

  /// The named distances two to a row, so that the longest is read whole on a
  /// small phone, and Other under them.
  Widget _distances() => Column(
    children: <Widget>[
      for (int from = 0; from < kRecordDistancesMeters.length; from += 2)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: _pills(kRecordDistancesMeters.skip(from).take(2).toList()),
        ),
      ChoicePills(
        labels: const <String>['Other'],
        selectedIndex: _named == null ? 0 : null,
        onSelected: (_) => setState(() => _named = null),
      ),
    ],
  );

  Widget _pills(List<double> distances) {
    final int at = distances.indexWhere((d) => d == _named);
    return ChoicePills(
      labels: <String>[for (final d in distances) raceName(d) ?? ''],
      selectedIndex: at < 0 ? null : at,
      onSelected: (i) => setState(() => _named = distances[i]),
    );
  }

  Widget _wheels() => Row(
    children: <Widget>[
      Expanded(
        child: WheelPicker(
          label: 'Hours',
          min: 0,
          max: 23,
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

  Widget _buttons(bool editing) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      PillButton(
        label: 'Save race · ${_time.hoursMinutesSeconds}',
        onPressed: _canSave ? _save : null,
      ),
      const SizedBox(height: AppSpacing.xs),
      Wrap(
        alignment: editing ? WrapAlignment.spaceBetween : WrapAlignment.center,
        children: <Widget>[
          if (editing)
            QuietButton(
              // A real answer, kept apart from Cancel: it clears the race and
              // leaves the run exactly as it was recorded.
              label: 'It was not a race',
              onPressed: () =>
                  Navigator.of(context).pop(const RaceSheetAnswer(null)),
            ),
          QuietButton(
            label: 'Cancel',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    ],
  );

  static String _twoDigits(int v) => v.toString().padLeft(2, '0');
}
