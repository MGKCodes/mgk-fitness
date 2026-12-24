import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../domain/bar_load.dart';
import '../domain/exercise.dart';

/// The lift in hand, drawn: the bar as it has to be loaded, or how the lift is
/// done.
///
/// A barbell lift draws the bar, because that is the sum a lifter does at the
/// rack. Any other draws its two form frames. Pressing it opens the movement's
/// stats, where the frames stand larger.
class LiftDrawing extends StatelessWidget {
  const LiftDrawing._({
    required this.name,
    required this.margin,
    required this.onPressed,
    required this.exercise,
    required this.load,
    required this.unit,
  });

  /// The drawing for [exercise] at [weightKg], or null when there is none: a
  /// lift that was typed in has no equipment and no frames, and a weight under
  /// the bar is not on this bar. A screen gives its room to the sheet then.
  static LiftDrawing? of({
    required Exercise? exercise,
    required double weightKg,
    required MassUnit unit,
    required double margin,
    required VoidCallback onPressed,
  }) {
    if (exercise == null) return null;
    BarLoad? load;
    if (exercise.equipment == 'Barbell') {
      load = BarLoad.of(Mass.kilograms(weightKg), unit);
      if (load == null) return null;
    }
    return LiftDrawing._(
      name: exercise.name,
      margin: margin,
      onPressed: onPressed,
      exercise: exercise,
      load: load,
      unit: unit,
    );
  }

  final String name;

  /// The page's own margin, which the bar runs out past.
  final double margin;

  final VoidCallback onPressed;
  final Exercise exercise;
  final BarLoad? load;
  final MassUnit unit;

  /// Less than this and there is nothing worth looking at.
  static const double _least = 100;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxHeight < _least) return const SizedBox.shrink();
      return Semantics(
        button: true,
        label: '$name, your numbers',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: Center(
            // The words under a bar are the drawing's, so they stop growing
            // before they push the bar out.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Builder(
                builder: (context) => switch (load) {
                  final load? => _bar(context, load, box),
                  null => _Form(exercise: exercise, box: box, margin: margin),
                },
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _bar(BuildContext context, BarLoad load, BoxConstraints box) {
    // What LoadedBar writes under the bar, at this text size: on two lines
    // where that leaves a bar worth having, and on one where it does not.
    final line = MediaQuery.textScalerOf(context).scale(19);
    final roomy = box.maxHeight - 26 - 2 * line >= 84;
    final words = roomy ? 14 + 2 * line : 12 + line;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: margin),
      child: LoadedBar(
        load: load,
        unit: unit,
        height: math.min(120, box.maxHeight - words - 12),
        bleed: margin,
        oneLine: !roomy,
      ),
    );
  }
}

/// The lift's two frames as white line on the page's own ground.
class _Form extends StatelessWidget {
  const _Form({
    required this.exercise,
    required this.box,
    required this.margin,
  });

  final Exercise exercise;
  final BoxConstraints box;
  final double margin;

  /// Lifts the black paper, once turned over, to the ground's own grey, so no
  /// edge of a frame's square shows. One filter round both frames, and
  /// clipped: a filter's layer is not held to its child, and a second one
  /// paints its grey over the first frame.
  static const ColorFilter _onGround = ColorFilter.mode(
    AppColors.groundLive,
    BlendMode.lighten,
  );

  @override
  Widget build(BuildContext context) {
    final side = math.min(
      box.maxHeight - 16,
      (box.maxWidth - 2 * margin - 12) / 2,
    );
    return ExcludeSemantics(
      child: ClipRect(
        child: ColorFiltered(
          colorFilter: _onGround,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final (i, frame) in <String>[
                exercise.startImage,
                exercise.endImage,
              ].indexed) ...<Widget>[
                if (i > 0) const SizedBox(width: 12),
                Image.asset(
                  frame,
                  width: side,
                  height: side,
                  color: AppColors.textPrimary,
                  colorBlendMode: BlendMode.difference,
                  // A frame that is not there leaves its room empty. The set
                  // is what matters.
                  errorBuilder: (_, _, _) =>
                      SizedBox(width: side, height: side),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
