import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../domain/live_metrics.dart';
import '../domain/run_split.dart';
import 'recording_readout.dart';

/// What the running screen is drawn from: the bar at the top, the figure that
/// leads, the rows under it, the buttons, and the laps and splits below.
///
/// Kept apart from `recording_screen.dart`, which decides what they say.

/// A figure with its name: one row of the table under the leading figure.
@immutable
class RunRow {
  const RunRow(
    this.label,
    this.value, {
    required this.said,
    this.quiet = false,
  });

  final String label;
  final String value;

  /// The row as a screen reader says it, with the unit in words.
  final String said;

  /// For a value that is missing, or no longer being measured.
  final bool quiet;
}

/// `1 minute 5 seconds`. For a screen reader only.
String sayTime(Duration time) {
  String part(int n, String unit) => '$n $unit${n == 1 ? '' : 's'}';
  final int hours = time.inHours;
  final int minutes = time.inMinutes % 60;
  final int seconds = time.inSeconds % 60;
  final List<String> parts = <String>[
    if (hours > 0) part(hours, 'hour'),
    if (minutes > 0) part(minutes, 'minute'),
    if (seconds > 0 || time.inSeconds == 0) part(seconds, 'second'),
  ];
  return parts.join(' ');
}

/// `4:52` as `4 minutes 52 seconds a kilometre`. Null for no pace.
String? sayPace(String bare, UnitSystem unit) {
  final List<int?> parts = bare.split(':').map(int.tryParse).toList();
  if (parts.length != 2 || parts.contains(null)) return null;
  return '${sayTime(Duration(minutes: parts[0]!, seconds: parts[1]!))} '
      'a ${unit.isMetric ? 'kilometre' : 'mile'}';
}

/// `0.72 kilometres`. [figure] is the number as it is drawn.
String sayDistance(String figure, UnitSystem unit) =>
    '$figure ${unit.isMetric ? 'kilometres' : 'miles'}';

/// The top of the running screen: what is being run, how long it has taken,
/// how far through it the runner is, and whether the phone is keeping up.
class RunningHeader extends StatelessWidget {
  const RunningHeader({
    super.key,
    required this.title,
    required this.elapsed,
    required this.signal,
    required this.pulsing,
    this.status,
    this.statusLoud = false,
    this.progress,
    this.lead,
    this.tail,
    this.distance,
    this.showFigures = true,
    this.onCancel,
  });

  final String title;
  final Duration elapsed;
  final GpsSignal signal;

  /// Whether something is arriving. The dot stops when nothing is.
  final bool pulsing;

  /// `Recording`, `No signal`. Null where [title] already says it.
  final String? status;

  /// For anything but a run going as it should.
  final bool statusLoud;

  final ({int total, int completed, double current})? progress;

  /// The warm-up before the reps and the cool-down after them, each from 0 to
  /// 1. See [SegmentProgress.lead].
  final double? lead;
  final double? tail;

  /// The run's distance, where the leading figure is not already it.
  final double? distance;

  /// False while the panel is down, where the two figures are these two.
  final bool showFigures;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.screen,
      2,
      AppSpacing.screen,
      AppSpacing.sm,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: <Widget>[
              if (onCancel != null)
                // The cross lines up with the text under it, and its target
                // reaches into the margin.
                Transform.translate(
                  offset: const Offset(-11, 0),
                  child: SizedBox.square(
                    dimension: 44,
                    child: AppIconButton(
                      icon: Icons.close,
                      tooltip: 'Cancel run',
                      size: 22,
                      color: AppColors.textPrimary,
                      padding: EdgeInsets.zero,
                      onPressed: onCancel,
                    ),
                  ),
                ),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.text(17, weight: FontWeight.w600),
                  ),
                ),
              ),
              if (showFigures) ...<Widget>[
                const SizedBox(width: AppSpacing.sm),
                Text(
                  elapsed.hoursMinutesSeconds,
                  semanticsLabel: 'Time, ${sayTime(elapsed)}',
                  style: AppType.text(
                    22,
                    weight: FontWeight.w500,
                    tabular: true,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (progress case final p?) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          SegmentProgress(
            total: p.total,
            completed: p.completed,
            current: p.current,
            lead: lead,
            tail: tail,
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: <Widget>[
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  children: <Widget>[
                    if (status != null) ...<Widget>[
                      Pulse(
                        active: pulsing,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: statusLoud && !pulsing
                                ? AppColors.textLabel
                                : AppColors.textPrimary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          status!,
                          style: AppType.text(
                            15,
                            weight: statusLoud
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: statusLoud
                                ? AppColors.textPrimary
                                : AppColors.textLabel,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                    ],
                    Semantics(
                      label: switch (signal) {
                        GpsSignal.none => 'No GPS signal',
                        GpsSignal.weak => 'GPS signal weak',
                        GpsSignal.fair => 'GPS signal fair',
                        GpsSignal.good => 'GPS signal good',
                      },
                      child: GpsSignalBars(signal: signal),
                    ),
                  ],
                ),
              ),
            ),
            if (showFigures && distance != null) ...<Widget>[
              const SizedBox(width: AppSpacing.md),
              _RunDistance(meters: distance!),
            ],
          ],
        ),
      ],
    ),
  );
}

class _RunDistance extends StatelessWidget {
  const _RunDistance({required this.meters});

  final double meters;

  @override
  Widget build(BuildContext context) {
    final UnitSystem unit = RunUnit.of(context);
    final String figure = Distance.meters(
      meters,
    ).inDisplayUnit(unit).toStringAsFixed(2);
    return Text(
      '$figure ${unit.distanceSuffix}',
      semanticsLabel: 'Distance, ${sayDistance(figure, unit)}',
      style: AppType.text(17, weight: FontWeight.w500, tabular: true),
    );
  }
}

/// The unit the runner reads in, for everything on the running screen.
class RunUnit extends InheritedWidget {
  const RunUnit({super.key, required this.unit, required super.child});

  final UnitSystem unit;

  static UnitSystem of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RunUnit>()!.unit;

  @override
  bool updateShouldNotify(RunUnit old) => old.unit != unit;
}

/// The figure that leads, and the sentence that judges it.
class LeadingFigure extends StatelessWidget {
  const LeadingFigure({
    super.key,
    required this.label,
    required this.value,
    required this.said,
    this.unit,
    this.absent = false,
    this.line,
    this.lineSaid,
  });

  final String label;
  final String value;
  final String said;
  final String? unit;

  /// There is no figure to show, so the dashes stand back.
  final bool absent;

  final String? line;
  final String? lineSaid;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      // Said with the figure.
      ExcludeSemantics(
        child: Text(
          label,
          style: AppType.text(
            16,
            weight: FontWeight.w500,
            color: AppColors.textLabel,
          ),
        ),
      ),
      Opacity(
        opacity: absent ? 0.6 : 1,
        // A stop of its own for a screen reader, and so is the line.
        child: Semantics(
          container: true,
          child: ThinNumeral(
            value,
            scale: NumeralScale.live,
            unit: unit,
            semanticsLabel: said,
          ),
        ),
      ),
      if (line != null)
        Semantics(
          container: true,
          child: Text(
            line!,
            semanticsLabel: lineSaid,
            style: AppType.text(
              17,
              weight: FontWeight.w500,
              line: 24,
              tabular: true,
            ),
          ),
        ),
    ],
  );
}

/// The rows under the leading figure.
class RunRows extends StatelessWidget {
  const RunRows({super.key, required this.rows, required this.rowHeight});

  final List<RunRow> rows;
  final double rowHeight;

  @override
  Widget build(BuildContext context) => RuledTable(
    rows: <RuledRow>[
      for (final RunRow row in rows)
        RuledRow(
          height: rowHeight,
          semanticsLabel: row.said,
          cells: <RuledCell>[
            RuledCell(
              Text(
                row.label,
                style: AppType.text(
                  16,
                  weight: FontWeight.w500,
                  color: AppColors.textLabel,
                ),
              ),
            ),
            RuledCell.fit(
              Padding(
                padding: const EdgeInsets.only(left: AppSpacing.sm),
                child: Text(
                  row.value,
                  style: AppType.text(
                    22,
                    weight: FontWeight.w300,
                    color: row.quiet
                        ? AppColors.textLabel
                        : AppColors.textPrimary,
                    tabular: true,
                  ),
                ),
              ),
            ),
          ],
        ),
    ],
  );
}

/// The panel's lowest resting place: how far, and how long.
///
/// A different screen and not a smaller one (ADR-0031), so nobody lands on it
/// by accident and wonders where the rest went.
class PeekFigures extends StatelessWidget {
  const PeekFigures({
    super.key,
    required this.distanceM,
    required this.elapsed,
    required this.unit,
  });

  final double distanceM;
  final Duration elapsed;
  final UnitSystem unit;

  /// What the row takes, with the text at [scale] times its size.
  static double heightAt(double scale) => 62 * scale;

  @override
  Widget build(BuildContext context) {
    final String distance = Distance.meters(
      distanceM,
    ).inDisplayUnit(unit).toStringAsFixed(2);
    return Row(
      children: <Widget>[
        Expanded(
          child: _figure(
            'Distance',
            '$distance ${unit.distanceSuffix}',
            'Distance, ${sayDistance(distance, unit)}',
            CrossAxisAlignment.start,
          ),
        ),
        const SizedBox(width: AppSpacing.lg),
        Expanded(
          child: _figure(
            'Time',
            elapsed.hoursMinutesSeconds,
            'Time, ${sayTime(elapsed)}',
            CrossAxisAlignment.end,
          ),
        ),
      ],
    );
  }

  static Widget _figure(
    String label,
    String value,
    String said,
    CrossAxisAlignment align,
  ) => Semantics(
    label: said,
    excludeSemantics: true,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: align,
      children: <Widget>[
        Text(
          label,
          style: AppType.text(
            16,
            weight: FontWeight.w500,
            color: AppColors.textLabel,
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: AppType.text(32, weight: FontWeight.w300, tabular: true),
          ),
        ),
      ],
    ),
  );
}

/// The two buttons, always at the foot of the screen.
///
/// **Finishing is two acts, and only the first is here while the run is
/// going.** Finish used to stand beside Pause, the easiest thing on the screen
/// to hit and the only one that cannot be undone. So a run is paused first, and
/// the white button is always the one that can be taken back.
///
/// **Skip takes Lap's place while a session has a step to skip to**, as the
/// approved plate has it, and Lap is then on the opened panel. For a few seconds
/// after a skip the same button takes it back.
///
/// **An icon beside each word**, asked for off a field test: told apart at a
/// glance by somebody moving. Beside and not instead, because nobody out of
/// breath should have to guess at a glyph.
class RunningControls extends StatelessWidget {
  const RunningControls({
    super.key,
    required this.recording,
    required this.finishing,
    required this.onLap,
    required this.onTogglePause,
    required this.onFinish,
    this.onSkip,
    this.skipLabel = 'Skip',
    this.onUndoSkip,
    this.onLeave,
    this.leaveIsMain = true,
  });

  final bool recording;

  /// Finish has been pressed and the run is being saved.
  final bool finishing;
  final VoidCallback onLap;
  final VoidCallback onTogglePause;
  final VoidCallback onFinish;

  /// Goes on to the next step. Null when there is none, and Lap is there.
  final VoidCallback? onSkip;
  final String skipLabel;

  /// Takes back a skip that has just been made. Comes before [onSkip].
  final VoidCallback? onUndoSkip;

  /// Set only for a run a problem stopped before it began, which has nothing to
  /// resume and nothing to finish.
  final VoidCallback? onLeave;

  /// Whether leaving is the one thing to press, or something above it is.
  final bool leaveIsMain;

  @override
  Widget build(BuildContext context) {
    if (onLeave != null) {
      return PillButton(
        label: 'Close',
        size: PillButtonSize.live,
        kind: leaveIsMain ? PillButtonKind.filled : PillButtonKind.quiet,
        onPressed: onLeave,
      );
    }
    return Row(
      children: <Widget>[
        Expanded(
          child: PillButton(
            label: recording ? 'Pause' : 'Resume',
            icon: recording ? Icons.pause : Icons.play_arrow,
            size: PillButtonSize.live,
            onPressed: finishing ? null : onTogglePause,
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: recording
              ? _second()
              : PillButton(
                  label: 'Finish',
                  icon: Icons.sports_score,
                  size: PillButtonSize.live,
                  kind: PillButtonKind.quiet,
                  busy: finishing,
                  onPressed: onFinish,
                ),
        ),
      ],
    );
  }

  /// What stands beside Pause.
  Widget _second() {
    if (onUndoSkip != null) {
      return PillButton(
        label: 'Undo',
        icon: Icons.undo,
        size: PillButtonSize.live,
        kind: PillButtonKind.quiet,
        onPressed: onUndoSkip,
      );
    }
    if (onSkip != null) {
      return PillButton(
        label: skipLabel,
        icon: Icons.skip_next,
        size: PillButtonSize.live,
        kind: PillButtonKind.quiet,
        onPressed: onSkip,
      );
    }
    return LapButton(onPressed: onLap);
  }
}

/// Marks a lap. At the foot of the screen, or on the opened panel while Skip is
/// there.
class LapButton extends StatelessWidget {
  const LapButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => PillButton(
    label: 'Lap',
    icon: Icons.flag_outlined,
    size: PillButtonSize.live,
    kind: PillButtonKind.quiet,
    onPressed: onPressed,
  );
}

/// Turns spoken cues on and off in the middle of a run, in the words of the
/// start screen. On the opened panel, running or paused.
class CuesButton extends StatelessWidget {
  const CuesButton({super.key, required this.on, required this.onPressed});

  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    toggled: on,
    label: 'Spoken cues',
    onTap: onPressed,
    excludeSemantics: true,
    child: PillButton(
      label: on ? 'Cues on' : 'Cues off',
      icon: on ? Icons.volume_up : Icons.volume_off,
      size: PillButtonSize.live,
      kind: PillButtonKind.quiet,
      onPressed: onPressed,
    ),
  );
}

/// The name of a part of the opened panel.
class RunHeading extends StatelessWidget {
  const RunHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: AppType.text(17, weight: FontWeight.w600)),
  );
}

/// Laps or splits as a table: which one, how far, how fast.
class LiveSplits extends StatelessWidget {
  const LiveSplits({
    super.key,
    required this.name,
    required this.splits,
    required this.unit,
    this.newestFirst = false,
  });

  /// `Lap` or `Split`, for a screen reader.
  final String name;
  final List<RunSplit> splits;
  final UnitSystem unit;
  final bool newestFirst;

  @override
  Widget build(BuildContext context) => RuledTable(
    rows: <RuledRow>[
      for (final RunSplit split in newestFirst ? splits.reversed : splits)
        _row(split),
    ],
  );

  RuledRow _row(RunSplit split) {
    final String far = Distance.meters(
      split.distanceMeters,
    ).inDisplayUnit(unit).toStringAsFixed(2);
    final String pace = Pace.secondsPerKilometer(
      SplitList.paceSeconds(split),
    ).format(unit);
    final String bare = pace.split(' ').first;
    return RuledRow(
      height: 40,
      semanticsLabel:
          '$name ${split.index}, ${sayDistance(far, unit)}, '
          '${sayPace(bare, unit) ?? pace}',
      cells: <RuledCell>[
        RuledCell.label(
          44,
          Text('${split.index}', style: AppType.text(16, tabular: true)),
        ),
        RuledCell(
          Text(
            '$far ${unit.distanceSuffix}',
            style: AppType.text(15, color: AppColors.textQuiet, tabular: true),
          ),
        ),
        RuledCell.fit(
          Text(
            pace,
            style: AppType.text(17, weight: FontWeight.w300, tabular: true),
          ),
        ),
      ],
    );
  }
}
