import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../motion/press_scale.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import 'shrink_to_fit.dart';

/// A table drawn with hairlines and nothing else: one above every row, and one
/// under the last.
///
/// The structure of direction F, where the older screens use `AppCard`. A
/// session's steps, a week, a set of reps and a proposed change are all this
/// table with different cells.
///
/// [inset] is the margin at each side. A table with a highlighted row wants
/// one, because that row is drawn wider than the others. Give the table the
/// full width of the screen and let it keep the margin.
class RuledTable extends StatelessWidget {
  const RuledTable({
    super.key,
    required this.rows,
    this.header,
    this.inset = 0,
  });

  final RuledHeader? header;
  final List<RuledRow> rows;
  final double inset;

  /// How far a highlighted row reaches past the others at each side.
  static const double bleed = 14;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (header != null)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: inset),
            child: header,
          ),
        for (int i = 0; i < rows.length; i++)
          _RuledRowBox(
            row: rows[i],
            last: i == rows.length - 1,
            underHighlight: i > 0 && rows[i - 1].highlighted,
            inset: inset,
          ),
      ],
    );
  }
}

/// The names of a table's columns. No rule above it: the first row's own rule
/// separates the two.
class RuledHeader extends StatelessWidget {
  const RuledHeader({super.key, required this.cells, this.height = 30});

  final List<RuledCell> cells;
  final double height;

  @override
  Widget build(BuildContext context) {
    // Merged outside, flagged inside. The other way round leaves an empty
    // heading with unflagged text under it.
    return MergeSemantics(
      child: Semantics(
        header: true,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height),
          child: Row(children: cells),
        ),
      ),
    );
  }
}

/// One row of a [RuledTable]: what to draw, not a widget. The table owns the
/// rules, because only it knows which row is last.
@immutable
class RuledRow {
  const RuledRow({
    required this.cells,
    this.height = 48,
    this.highlighted = false,
    this.onTap,
    this.semanticsLabel,
  });

  final List<RuledCell> cells;

  /// The least the row takes, without its rule. A taller cell makes it grow.
  /// A row that can be tapped is never under [minTarget].
  final double height;

  /// Lifts the row out of the table: a soft fill, no rules, and wider than the
  /// rest so its text still lines up with theirs. For the one row that is now.
  /// A screen reader hears the row as selected.
  final bool highlighted;

  final VoidCallback? onTap;

  /// The row as a sentence, said in place of its cells: `Tuesday 12, easy,
  /// planned 6 kilometres, ran 6.1`.
  ///
  /// Without it a screen reader hears the cells in order, and a figure is
  /// heard without the column it stands in. Give one to any row with more than
  /// one figure.
  final String? semanticsLabel;

  static const double minTarget = 44;
}

/// A cell in a [RuledRow] or a [RuledHeader].
class RuledCell extends StatelessWidget {
  /// Text that takes whatever room the other cells leave. It wraps between
  /// words, and shrinks before it breaks one.
  const RuledCell(this.child, {super.key})
    : width = null,
      _kind = _CellKind.text;

  /// Something drawn, not written, in whatever room the other cells leave.
  const RuledCell.drawing(this.child, {super.key})
    : width = null,
      _kind = _CellKind.drawing;

  /// A column of its own width, starting at its left: the label. It widens a
  /// little for larger text, and past that the label wraps.
  const RuledCell.label(double this.width, this.child, {super.key})
    : _kind = _CellKind.label;

  /// A column of its own width, ending at its right: a figure that lines up
  /// with the one above. It stays one line and shrinks into the column when
  /// larger text outgrows it, so it takes nothing from the text beside it.
  const RuledCell.end(double this.width, this.child, {super.key})
    : _kind = _CellKind.end;

  /// As wide as what is in it. For the last cell of a table with one figure.
  const RuledCell.fit(this.child, {super.key})
    : width = null,
      _kind = _CellKind.fit;

  final Widget child;
  final double? width;
  final _CellKind _kind;

  /// The most a label's column widens by.
  static const double _labelGrowth = 1.15;

  /// The text size a label's column has room for before it has to widen.
  static const double _labelRoom = 1.15;

  @override
  Widget build(BuildContext context) {
    switch (_kind) {
      case _CellKind.text:
        return Expanded(
          child: ShrinkToFit(keep: ShrinkKeep.word, child: child),
        );
      case _CellKind.drawing:
        return Expanded(child: child);
      case _CellKind.label:
        final double scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        return SizedBox(
          width: width! * (scale / _labelRoom).clamp(1, _labelGrowth),
          child: ShrinkToFit(keep: ShrinkKeep.word, child: child),
        );
      case _CellKind.end:
        return SizedBox(
          width: width,
          child: Align(
            alignment: Alignment.centerRight,
            heightFactor: 1,
            child: ShrinkToFit(keep: ShrinkKeep.line, child: child),
          ),
        );
      case _CellKind.fit:
        return child;
    }
  }
}

enum _CellKind { text, drawing, label, end, fit }

class _RuledRowBox extends StatelessWidget {
  const _RuledRowBox({
    required this.row,
    required this.last,
    required this.inset,
    this.underHighlight = false,
  });

  final RuledRow row;
  final bool last;

  /// The row above is the highlighted one. This row's rule would stand against
  /// the foot of that fill and show past its rounded corners, so it keeps the
  /// room and draws nothing.
  final bool underHighlight;
  final double inset;

  @override
  Widget build(BuildContext context) {
    final bool tappable = row.onTap != null;
    final double height = tappable
        ? math.max(row.height, RuledRow.minTarget)
        : row.height;

    final Widget body;
    if (row.highlighted) {
      final double bleed = math.min(inset, RuledTable.bleed);
      body = Container(
        margin: EdgeInsets.symmetric(horizontal: inset - bleed),
        padding: EdgeInsets.symmetric(horizontal: bleed),
        constraints: BoxConstraints(minHeight: height),
        decoration: const BoxDecoration(
          color: AppColors.rowHighlight,
          borderRadius: AppRadius.controlAll,
        ),
        child: Row(children: row.cells),
      );
    } else {
      const BorderSide side = BorderSide(color: AppColors.hairline);
      body = Container(
        margin: EdgeInsets.symmetric(horizontal: inset),
        constraints: BoxConstraints(minHeight: height + (last ? 2 : 1)),
        decoration: BoxDecoration(
          border: Border(
            top: underHighlight
                ? const BorderSide(color: Colors.transparent)
                : side,
            bottom: last ? side : BorderSide.none,
          ),
        ),
        child: Row(children: row.cells),
      );
    }

    // One row is one thing said. Its own sentence if it has one, or its cells
    // in order.
    final Widget said = row.semanticsLabel == null
        ? body
        : Semantics(
            label: row.semanticsLabel,
            child: ExcludeSemantics(child: body),
          );

    return MergeSemantics(
      child: Semantics(
        button: tappable ? true : null,
        enabled: tappable ? true : null,
        selected: row.highlighted ? true : null,
        child: tappable
            ? PressScale(
                // A table scrolls as often as it is tapped.
                haptic: false,
                scale: 0.99,
                onTap: row.onTap,
                // Where a highlighted row's fill would end, so the words do
                // not stand on the ring.
                focusInset: EdgeInsets.symmetric(
                  horizontal: inset - RuledTable.bleed,
                ),
                // The gaps between cells are part of the target.
                child: ColoredBox(color: Colors.transparent, child: said),
              )
            : said,
      ),
    );
  }
}
