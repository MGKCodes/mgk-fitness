import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../domain/progress_photo.dart';
import 'photo_words.dart';
import 'photos_surface.dart';

/// The sequence, played back.
///
/// **In-app playback, not a video export.** Liftio encoded an MP4 through a
/// native module so the result could be shared; that is a real feature and a
/// whole platform channel per OS. This is the part that does the actual work —
/// showing a lifter their own change — without any of that. Sharing can come
/// later and does not block seeing it.
///
/// Excluded frames are already gone by the time this screen has the series; see
/// [PoseSeries.sequence].
class SeriesPlaybackScreen extends StatefulWidget {
  const SeriesPlaybackScreen({super.key, required this.series});

  final PoseSeries series;

  @override
  State<SeriesPlaybackScreen> createState() => _SeriesPlaybackScreenState();
}

class _SeriesPlaybackScreenState extends State<SeriesPlaybackScreen> {
  late final List<ProgressPhoto> _frames = widget.series.sequence;

  int _index = 0;
  Timer? _timer;
  bool _playing = false;

  /// Fast enough to read as change rather than a slideshow, slow enough to see
  /// each week. Adjustable, because a two-photo series and a fifty-photo one
  /// want very different speeds.
  Duration _frameFor(double speed) =>
      Duration(milliseconds: (600 / speed).round());

  double _speed = 1;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _toggle() {
    if (_playing) {
      _timer?.cancel();
      setState(() => _playing = false);
      return;
    }
    // Restart from the beginning if it is sitting on the last frame — pressing
    // play on a finished sequence means "again", not "nothing".
    if (_index >= _frames.length - 1) _index = 0;
    setState(() => _playing = true);
    _timer = Timer.periodic(_frameFor(_speed), (t) {
      if (_index >= _frames.length - 1) {
        t.cancel();
        setState(() => _playing = false);
        return;
      }
      setState(() => _index++);
    });
  }

  void _scrub(double value) {
    _timer?.cancel();
    setState(() {
      _playing = false;
      _index = value.round().clamp(0, _frames.length - 1);
    });
  }

  void _setSpeed(double speed) {
    setState(() => _speed = speed);
    if (_playing) {
      _timer?.cancel();
      _playing = false;
      _toggle();
    }
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frames[_index];
    final weeks = _weeksFrom(_frames.first, frame);
    final day = '${longDay(frame.weekStart)} ${frame.weekStart.year}';

    return Scaffold(
      backgroundColor: AppColors.ground,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            PageHead(widget.series.pose.label),
            Expanded(
              // Whole, with nothing over it.
              child: Semantics(
                image: true,
                label: '${widget.series.pose.label}, $day',
                child: PhotoThumb(path: frame.path, fit: BoxFit.contain),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                AppSpacing.sm,
                AppSpacing.screen,
                0,
              ),
              // Where in the run this frame is. One line whatever the text
              // size: a second would come out of the photo.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: <Widget>[
                    Text(
                      '${shortDay(frame.weekStart)} ${frame.weekStart.year}',
                      style: LiftType.text(
                        18,
                        weight: LiftType.heavy,
                        height: 1.2,
                      ),
                    ),
                    if (_index > 0) ...<Widget>[
                      const SizedBox(width: AppSpacing.md),
                      Text(
                        '+$weeks ${weeks == 1 ? 'week' : 'weeks'}',
                        semanticsLabel:
                            '$weeks ${weeks == 1 ? 'week' : 'weeks'} after '
                            'the first',
                        style: LiftType.text(
                          16,
                          color: AppColors.textSoft,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            // Scrubbing beats autoplay for actually looking at something.
            // Playback is the demo; the slider is how anyone compares two
            // specific weeks.
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                activeTrackColor: AppColors.textPrimary,
                inactiveTrackColor: AppColors.choiceEdge,
                activeTickMarkColor: Colors.transparent,
                inactiveTickMarkColor: Colors.transparent,
                thumbColor: AppColors.textPrimary,
                overlayColor: AppColors.rowHighlight,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screen,
                  vertical: AppSpacing.md,
                ),
              ),
              child: Slider(
                value: _index.toDouble(),
                max: (_frames.length - 1).toDouble(),
                divisions: _frames.length - 1,
                semanticFormatterCallback: (value) {
                  final at = _frames[value.round()].weekStart;
                  return '${longDay(at)} ${at.year}';
                },
                onChanged: _scrub,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                0,
                AppSpacing.screen,
                AppSpacing.md,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        '${_index + 1} of ${_frames.length}',
                        style: LiftType.text(15, color: AppColors.textLabel),
                      ),
                    ),
                  ),
                  _PlayButton(playing: _playing, onPressed: _toggle),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: _SpeedButton(speed: _speed, onChanged: _setSpeed),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static int _weeksFrom(ProgressPhoto a, ProgressPhoto b) =>
      (b.weekStart.difference(a.weekStart).inDays / 7).round();
}

/// Play, or Pause while it runs: a white block, the one thing to press.
class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.playing, required this.onPressed});

  final bool playing;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final label = playing ? 'Pause' : 'Play';
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: label,
        onTap: onPressed,
        excludeSemantics: true,
        child: PressScale(
          onTap: onPressed,
          focusRadius: SlabButton.radius,
          child: Container(
            width: 72,
            height: 48,
            decoration: const BoxDecoration(
              color: AppColors.textPrimary,
              borderRadius: SlabButton.radius,
            ),
            child: Icon(
              playing ? Icons.pause : Icons.play_arrow,
              size: 28,
              color: AppColors.onPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _SpeedButton extends StatelessWidget {
  const _SpeedButton({required this.speed, required this.onChanged});

  final double speed;
  final ValueChanged<double> onChanged;

  static const List<double> _steps = <double>[0.5, 1, 2];

  /// `0.5x`, not `0.5.0x`. A raw double renders its trailing zero.
  static String _label(double v) =>
      v == v.roundToDouble() ? '${v.round()}x' : '${v}x';

  @override
  Widget build(BuildContext context) {
    final next = _steps[(_steps.indexOf(speed) + 1) % _steps.length];
    // Labelled with the current speed, which is what a lifter needs to read
    // mid-playback; the tooltip carries what tapping does.
    return Tooltip(
      message: 'Switch to ${_label(next)}',
      excludeFromSemantics: true,
      child: ChoiceTag(
        label: _label(speed),
        semanticsLabel: 'Speed ${_label(speed)}, switch to ${_label(next)}',
        selected: false,
        onTap: () => onChanged(next),
      ),
    );
  }
}
