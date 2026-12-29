import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Progress through a set of equal parts, one bar to a part, with the part
/// under way filled as far as it has got.
///
/// For reps in a session. `StepProgress` counts questions, which are either
/// answered or not; a rep has a middle. It fills the width it is given.
class SegmentProgress extends StatelessWidget {
  const SegmentProgress({
    super.key,
    required this.total,
    required this.completed,
    this.current = 0,
    this.lead,
    this.tail,
    this.semanticsLabel,
  }) : assert(total > 0, 'A set has at least one part.');

  final int total;

  /// Parts finished. The next one is the one [current] fills.
  final int completed;

  /// How far through the part under way, from 0 to 1. Clamped.
  final double current;

  /// What comes before the parts and is not one of them, from 0 to 1: a
  /// warm-up before the reps. A short bar of its own at the start. Null for
  /// none.
  final double? lead;

  /// What comes after them: a cool-down. A short bar of its own at the end.
  final double? tail;

  /// `Rep 3 of 4`. Leave it null where text beside the bar already says so,
  /// and a screen reader skips the bar.
  final String? semanticsLabel;

  static const double height = 6;

  @override
  Widget build(BuildContext context) {
    // A long set keeps its bars by closing the gaps up.
    final double gap = total > 12 ? 2 : 6;
    final Widget bar = Row(
      children: <Widget>[
        if (lead case final double before) ...<Widget>[
          Expanded(flex: _endFlex, child: _bar(before)),
          SizedBox(width: gap),
        ],
        for (int i = 0; i < total; i++) ...<Widget>[
          if (i > 0) SizedBox(width: gap),
          Expanded(flex: _partFlex, child: _segment(i)),
        ],
        if (tail case final double after) ...<Widget>[
          SizedBox(width: gap),
          Expanded(flex: _endFlex, child: _bar(after)),
        ],
      ],
    );
    if (semanticsLabel == null) return ExcludeSemantics(child: bar);
    return Semantics(label: semanticsLabel, child: bar);
  }

  /// An end is two fifths of a part: there, and not counted as one.
  static const int _partFlex = 5;
  static const int _endFlex = 2;

  Widget _segment(int index) => _bar(
    index < completed
        ? 1
        : index == completed
        ? current
        : 0,
  );

  Widget _bar(double through) {
    final double filled = through.clamp(0, 1).toDouble();
    final bool part = filled > 0 && filled < 1;
    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(height / 2),
        color: filled == 1 ? AppColors.textPrimary : AppColors.elevated,
        gradient: part
            ? LinearGradient(
                colors: const <Color>[
                  AppColors.textPrimary,
                  AppColors.textPrimary,
                  AppColors.elevated,
                  AppColors.elevated,
                ],
                stops: <double>[0, filled, filled, 1],
              )
            : null,
      ),
    );
  }
}
