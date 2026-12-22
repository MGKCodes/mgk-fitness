import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../motion/press_scale.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';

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
          _RuledRowBox(row: rows[i], last: i == rows.length - 1, inset: inset),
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
    return Semantics(
      header: true,
      child: MergeSemantics(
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
  });

  final List<RuledCell> cells;

  /// The least the row takes, without its rule. A taller cell makes it grow.
  /// A row that can be tapped is never under [minTarget].
  final double height;

  /// Lifts the row out of the table: a soft fill, no rules, and wider than the
  /// rest so its text still lines up with theirs. For the one row that is now.
  final bool highlighted;

  final VoidCallback? onTap;

  static const double minTarget = 44;
}

/// A cell in a [RuledRow] or a [RuledHeader].
class RuledCell extends StatelessWidget {
  /// Takes whatever room the other cells leave.
  const RuledCell(this.child, {super.key})
    : width = null,
      _fills = true,
      _end = false;

  /// A column of its own width, starting at its left: the label.
  const RuledCell.label(double this.width, this.child, {super.key})
    : _fills = false,
      _end = false;

  /// A column of its own width, ending at its right: a figure that lines up
  /// with the one above.
  const RuledCell.end(double this.width, this.child, {super.key})
    : _fills = false,
      _end = true;

  /// As wide as what is in it. For the last cell of a table with one figure.
  const RuledCell.fit(this.child, {super.key})
    : width = null,
      _fills = false,
      _end = false;

  final Widget child;
  final double? width;
  final bool _fills;
  final bool _end;

  /// A column widens with the phone's text size once its contents need it to.
  /// Labels fill most of their column and need it early. Figures are short and
  /// have room to spare, which the cell between them wants more.
  double _widthFor(BuildContext context, double width) {
    final double scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return width * math.max(1, scale / (_end ? 1.3 : 1.15));
  }

  @override
  Widget build(BuildContext context) {
    if (_fills) return Expanded(child: child);
    if (width == null) return child;
    return SizedBox(
      width: _widthFor(context, width!),
      child: _end
          ? Align(
              alignment: Alignment.centerRight,
              widthFactor: 1,
              heightFactor: 1,
              child: child,
            )
          : child,
    );
  }
}

class _RuledRowBox extends StatelessWidget {
  const _RuledRowBox({
    required this.row,
    required this.last,
    required this.inset,
  });

  final RuledRow row;
  final bool last;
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
          border: Border(top: side, bottom: last ? side : BorderSide.none),
        ),
        child: Row(children: row.cells),
      );
    }

    // One row is one thing said: "Tue 12, Easy, 6, 6.1".
    if (!tappable) return MergeSemantics(child: body);
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: true,
        child: PressScale(
          // A table scrolls as often as it is tapped.
          haptic: false,
          scale: 0.99,
          onTap: row.onTap,
          // The gaps between cells are part of the target.
          child: ColoredBox(color: Colors.transparent, child: body),
        ),
      ),
    );
  }
}
