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
    this.semanticsLabel,
  }) : assert(total > 0, 'A set has at least one part.');

  final int total;

  /// Parts finished. The next one is the one [current] fills.
  final int completed;

  /// How far through the part under way, from 0 to 1. Clamped.
  final double current;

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
        for (int i = 0; i < total; i++) ...<Widget>[
          if (i > 0) SizedBox(width: gap),
          Expanded(child: _segment(i)),
        ],
      ],
    );
    if (semanticsLabel == null) return ExcludeSemantics(child: bar);
    return Semantics(label: semanticsLabel, child: bar);
  }

  Widget _segment(int index) {
    final double filled = index < completed
        ? 1
        : index == completed
        ? current.clamp(0, 1).toDouble()
        : 0;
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
