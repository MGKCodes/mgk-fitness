import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../features/tracking/presentation/lifted_while_dragged.dart';
import 'figure_tile.dart';
import 'lift_type.dart';

/// How one set stands on the sheet.
enum SquareState {
  /// Asked for, not yet lifted: an outline.
  planned,

  /// Lifted: filled, quietly.
  done,

  /// Lifted, and more than last time: solid white.
  beat,

  /// The set being lifted now: a heavy ring.
  now,

  /// A set being taken away, as in a change the coach proposes: faint.
  old,
}

/// One set on the sheet: what is written in its square and how it stands.
@immutable
class SheetSquare {
  const SheetSquare(this.text, this.state, {this.semanticsLabel});

  /// The reps, usually. A timed set shows its seconds.
  final String text;
  final SquareState state;

  /// What a screen reader says for the square when it can be pressed.
  /// Without one it says the set's number and [text].
  final String? semanticsLabel;
}

/// One row of the sheet: a lift, a square for each set, and its last column.
@immutable
class SheetLine {
  const SheetLine({
    required this.name,
    required this.squares,
    required this.end,
    this.strong = false,
    this.mark,
    this.struck = false,
    this.quietEnd = false,
    this.under,
    this.semanticsLabel,
    this.id,
  });

  final String name;
  final List<SheetSquare> squares;

  /// The last column: the weight, or the change on last time.
  final String end;

  /// The lift being done, or one that moved: its name and end in the black
  /// cut.
  final bool strong;

  /// A solid mark after the name, such as `+2.5`.
  final String? mark;

  /// A lift being taken out: greyed and struck through.
  final bool struck;

  /// The last column said quietly: `same`.
  final bool quietEnd;

  /// A second, quiet line in the last column: what the lift was done at, under
  /// the change on last time.
  final String? under;

  /// What a screen reader says for the row. Without one it says the name and
  /// the last column.
  final String? semanticsLabel;

  /// Which lift this is, whatever its name and wherever it stands: a sheet
  /// whose lifts can be moved needs it to follow one from place to place.
  final Object? id;
}

/// A session as a training log: a row to a lift, a square to a set.
///
/// Lift's structure (decision 0012). The same sheet says the day before it is
/// lifted, the session while it is, what was done against last time, and a
/// change the coach proposes.
///
/// ## When the squares do not fit beside the name
///
/// A lift of six sets, a narrow phone or large text leaves no room for the
/// squares on the name's row. The whole sheet then stands each lift's squares
/// on a row of their own under its name, so no square is drawn too small to
/// read or press and every lift is still laid out the same way.
///
/// ## A sheet whose lifts can be moved
///
/// Given [onMove], a lift is held by its name and dragged to another place
/// (decision 0005). The rows then scroll inside the height the sheet is given,
/// under its column heads, because the list has to scroll itself when a lift
/// is carried to an edge. They keep the [SheetLine.strong] lift in view.
class SetSheet extends StatelessWidget {
  const SetSheet({
    super.key,
    required this.lines,
    this.endHeader = 'kg',
    this.endWidth = 64,
    this.rowHeight = 44,
    this.onSquare,
    this.onLine,
    this.onSquareHold,
    this.onMove,
    this.numbered = true,
    this.nameLines = 2,
    this.lead,
  });

  final List<SheetLine> lines;

  /// Something small at the head of the lifts' names, on the row with the
  /// columns' numbers. Drawn smaller before it takes any of their room.
  final Widget? lead;

  /// The most lines a lift's name takes before it is cut. More suits a sheet
  /// that is read and not worked down.
  final int nameLines;

  /// What heads the last column.
  final String endHeader;

  /// How wide the last column is.
  final double endWidth;

  /// The least a row stands. Use 48 where squares are pressed.
  final double rowHeight;

  /// Pressing a square: the row, then the set, both from zero. Null draws
  /// squares that are read and not pressed.
  final void Function(int line, int square)? onSquare;

  /// Pressing a lift's name.
  final void Function(int line)? onLine;

  /// Holding a square, on a sheet whose squares are pressed.
  final void Function(int line, int square)? onSquareHold;

  /// A lift was dragged, or moved by a screen reader: the row it was, then the
  /// row it lands on. Needs a height that is bounded and lines with an id.
  final void Function(int from, int to)? onMove;

  /// Whether the columns are numbered. Off where a warm-up has a square, and
  /// the third square is the second set.
  final bool numbered;

  static const double _cell = 40;
  static const double _smallestCell = 28;
  static const double _gap = 6;
  static const double _leastName = 120;

  @override
  Widget build(BuildContext context) {
    final columns = lines.fold<int>(
      0,
      (most, line) => math.max(most, line.squares.length),
    );
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxWidth - _leastName - endWidth;
        final fits = columns == 0
            ? _cell
            : math.min(_cell, room / columns - _gap);
        final stacked = fits < _smallestCell || scale > 1.3;
        final cell = stacked ? _cell : fits;
        if (onMove != null) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _header(columns, cell, stacked),
              Flexible(
                child: _MovingRows(
                  lines: lines,
                  height: box.maxHeight,
                  onMove: onMove!,
                  row: (i) => _row(i, lines[i], columns, cell, stacked),
                ),
              ),
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _header(columns, cell, stacked),
            for (var i = 0; i < lines.length; i++)
              _row(i, lines[i], columns, cell, stacked),
            Container(height: 1, color: AppColors.hairline),
          ],
        );
      },
    );
  }

  Widget _header(int columns, double cell, bool stacked) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 22),
      child: Row(
        children: <Widget>[
          Expanded(
            child: lead == null
                ? const SizedBox.shrink()
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: lead,
                  ),
          ),
          if (!stacked && numbered)
            for (var set = 1; set <= columns; set++)
              SizedBox(
                width: cell + _gap,
                child: ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.only(right: _gap),
                    child: Text(
                      '$set',
                      textAlign: TextAlign.center,
                      style: LiftType.text(
                        13,
                        weight: LiftType.bold,
                        color: AppColors.textLabel,
                      ),
                    ),
                  ),
                ),
              ),
          SizedBox(
            width: endWidth,
            child: ExcludeSemantics(
              child: Text(
                endHeader.toUpperCase(),
                textAlign: TextAlign.right,
                maxLines: 1,
                style: LiftType.text(
                  13,
                  weight: LiftType.bold,
                  color: AppColors.textLabel,
                  spacing: 0.8,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(
    int index,
    SheetLine line,
    int columns,
    double cell,
    bool stacked,
  ) {
    final pressed = onSquare != null;
    final squares = <Widget>[
      for (var i = 0; i < line.squares.length; i++)
        _slot(index, i, line.squares[i], cell),
    ];
    final name = _name(index, line, readsEnd: pressed);
    final ended = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerEnd,
      child: Text(
        line.end,
        maxLines: 1,
        style: LiftType.text(
          line.strong ? 17 : 16,
          weight: line.strong ? LiftType.heavy : LiftType.regular,
          color: line.quietEnd || line.struck
              ? AppColors.textLabel
              : AppColors.textPrimary,
          height: line.under == null ? null : 1.15,
        ),
      ),
    );
    final under = line.under;
    final end = SizedBox(
      width: endWidth,
      child: under == null
          ? ended
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  if (line.end.isNotEmpty) ended,
                  Text(
                    under,
                    textAlign: TextAlign.right,
                    style: LiftType.text(
                      13,
                      weight: LiftType.medium,
                      color: AppColors.textLabel,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
    );

    final Widget body;
    if (stacked) {
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(child: name),
                ExcludeSemantics(excluding: pressed, child: end),
              ],
            ),
            if (squares.isNotEmpty) Wrap(children: squares),
          ],
        ),
      );
    } else {
      body = Row(
        children: <Widget>[
          Expanded(child: name),
          ...squares,
          // A lift with fewer sets than the sheet's widest keeps its weight in
          // the same column as every other lift's.
          SizedBox(width: (columns - squares.length) * (cell + _gap)),
          ExcludeSemantics(excluding: pressed, child: end),
        ],
      );
    }

    final row = Container(
      constraints: BoxConstraints(minHeight: rowHeight),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.hairline)),
      ),
      child: body,
    );
    // Squares that are only read are said with their row, in one breath.
    // Squares that are pressed are each said for themselves.
    if (pressed) return row;
    return Semantics(
      label: line.semanticsLabel ?? '${line.name}, ${line.end}',
      button: onLine != null,
      onTap: onLine == null ? null : () => onLine!(index),
      excludeSemantics: true,
      child: row,
    );
  }

  Widget _name(int index, SheetLine line, {required bool readsEnd}) {
    final style =
        LiftType.text(
          15,
          weight: line.strong ? LiftType.heavy : LiftType.medium,
          color: line.struck ? AppColors.textTertiary : AppColors.textPrimary,
          height: 1.15,
        ).copyWith(
          decoration: line.struck
              ? TextDecoration.lineThrough
              : TextDecoration.none,
          decorationColor: AppColors.textTertiary,
        );
    final mark = line.mark;
    final words = Padding(
      padding: const EdgeInsets.only(right: 8, top: 4, bottom: 4),
      // The mark follows the last word and goes to the next line with it, so
      // a narrow column breaks the name between words and never inside one.
      child: mark == null
          ? Text(
              line.name,
              maxLines: nameLines,
              overflow: TextOverflow.ellipsis,
              style: style,
            )
          : Text.rich(
              TextSpan(
                text: line.name,
                children: <InlineSpan>[
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: MoveChip(mark),
                    ),
                  ),
                ],
              ),
              maxLines: 3,
              style: style,
            ),
    );
    final tap = onLine;
    final pressable = tap == null
        ? words
        : PressScale(
            onTap: () => tap(index),
            // A name that is held to be moved is under a thumb that may only
            // be scrolling, so it does not tick on the way down.
            haptic: onMove == null,
            // Pressed anywhere in its column, not only on the letters.
            child: ColoredBox(
              color: Colors.transparent,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: rowHeight),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  heightFactor: 1,
                  child: words,
                ),
              ),
            ),
          );
    if (!readsEnd) return _held(index, pressable);
    final said = Semantics(
      label: line.semanticsLabel ?? '${line.name}, ${line.end}',
      button: tap != null,
      onTap: tap == null ? null : () => tap(index),
      excludeSemantics: true,
      child: pressable,
    );
    return _held(index, said);
  }

  /// [name] as the place its lift is held to be moved. One lift has nowhere
  /// to go, so nothing on it can be held.
  Widget _held(int index, Widget name) => onMove == null || lines.length < 2
      ? name
      : ReorderableDelayedDragStartListener(index: index, child: name);

  /// A square with the room round it that a finger needs.
  Widget _slot(int line, int index, SheetSquare square, double cell) {
    final drawn = Padding(
      padding: const EdgeInsets.only(right: _gap),
      child: _SquareBox(square: square, width: cell, height: rowHeight - 12),
    );
    final tap = onSquare;
    if (tap == null) return drawn;
    final hold = onSquareHold;
    return Semantics(
      button: true,
      selected: square.state == SquareState.now,
      label: square.semanticsLabel ?? 'Set ${index + 1}, ${square.text}',
      onTap: () => tap(line, index),
      onLongPress: hold == null ? null : () => hold(line, index),
      excludeSemantics: true,
      child: GestureDetector(
        onLongPress: hold == null ? null : () => hold(line, index),
        child: PressScale(
          onTap: () => tap(line, index),
          focusRadius: _SquareBox.radius,
          child: ColoredBox(
            color: Colors.transparent,
            child: SizedBox(
              height: rowHeight,
              child: Center(widthFactor: 1, child: drawn),
            ),
          ),
        ),
      ),
    );
  }
}

/// The rows of a sheet whose lifts can be moved, scrolling in the height they
/// are given with the lift being done in view.
class _MovingRows extends StatefulWidget {
  const _MovingRows({
    required this.lines,
    required this.height,
    required this.onMove,
    required this.row,
  });

  final List<SheetLine> lines;
  final double height;
  final void Function(int from, int to) onMove;
  final Widget Function(int index) row;

  @override
  State<_MovingRows> createState() => _MovingRowsState();
}

class _MovingRowsState extends State<_MovingRows> {
  final ScrollController _scroll = ScrollController();
  final Map<Object, GlobalKey> _rows = <Object, GlobalKey>{};

  Object _id(int index) => widget.lines[index].id ?? index;

  static Object? _strong(List<SheetLine> lines) {
    for (final (i, line) in lines.indexed) {
      if (line.strong) return line.id ?? i;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _reveal(still: true);
  }

  @override
  void didUpdateWidget(_MovingRows old) {
    super.didUpdateWidget(old);
    // Only when something moved it. A lifter who has scrolled away to look at
    // another lift is not brought back by the next rebuild.
    if (_strong(old.lines) != _strong(widget.lines) ||
        old.lines.length != widget.lines.length ||
        old.height != widget.height) {
      _reveal();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls by as little as brings the lift being done into view.
  void _reveal({bool still = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final id = _strong(widget.lines);
      final row = id == null ? null : _rows[id]?.currentContext;
      final box = row?.findRenderObject();
      if (box == null || !box.attached) return;
      final viewport = RenderAbstractViewport.of(box);
      final position = _scroll.position;
      final atTop = viewport.getOffsetToReveal(box, 0).offset;
      final atFoot = viewport.getOffsetToReveal(box, 1).offset;
      var to = position.pixels;
      if (to < atFoot) to = atFoot;
      if (to > atTop) to = atTop;
      to = to.clamp(position.minScrollExtent, position.maxScrollExtent);
      if ((to - position.pixels).abs() < 0.5) return;
      if (still || (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
        _scroll.jumpTo(to);
      } else {
        _scroll.animateTo(
          to,
          duration: AppMotion.base,
          curve: AppMotion.standard,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => ReorderableListView.builder(
    scrollController: _scroll,
    shrinkWrap: true,
    padding: EdgeInsets.zero,
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    // Every row is built, however long the session: the one being done has to
    // be there to be measured and scrolled to.
    scrollCacheExtent: const ScrollCacheExtent.pixels(8000),
    // A lift is held by its name and nothing else (see [SetSheet._held]).
    buildDefaultDragHandles: false,
    onReorderStart: (_) => AppHaptics.tap(),
    onReorderItem: (from, to) {
      if (from != to) widget.onMove(from, to);
    },
    proxyDecorator: (child, index, animation) => liftedWhileDragged(
      DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadius.cardAll,
        ),
        child: child,
      ),
      animation,
    ),
    itemCount: widget.lines.length,
    itemBuilder: (context, i) => KeyedSubtree(
      key: ValueKey<Object>(_id(i)),
      child: KeyedSubtree(
        key: _rows.putIfAbsent(_id(i), GlobalKey.new),
        child: widget.row(i),
      ),
    ),
    footer: Container(height: 1, color: AppColors.hairline),
  );
}

class _SquareBox extends StatelessWidget {
  const _SquareBox({
    required this.square,
    required this.width,
    required this.height,
  });

  final SheetSquare square;
  final double width;
  final double height;

  static const BorderRadius radius = BorderRadius.all(Radius.circular(8));

  @override
  Widget build(BuildContext context) {
    final state = square.state;
    final light = state == SquareState.planned || state == SquareState.old;
    return Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: switch (state) {
          SquareState.beat => AppColors.textPrimary,
          SquareState.done => AppColors.elevated,
          _ => null,
        },
        border: switch (state) {
          SquareState.now => Border.all(
            color: AppColors.textPrimary,
            width: 2.5,
          ),
          SquareState.planned => Border.all(color: AppColors.choiceEdge),
          SquareState.old => Border.all(color: AppColors.elevated),
          _ => null,
        },
        borderRadius: radius,
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          square.text,
          maxLines: 1,
          textScaler: TextScaler.noScaling,
          style: LiftType.text(
            16,
            weight: light ? LiftType.regular : LiftType.heavy,
            color: switch (state) {
              SquareState.beat => AppColors.onPrimary,
              SquareState.planned => AppColors.textLabel,
              SquareState.old => AppColors.textTertiary,
              _ => AppColors.textPrimary,
            },
          ),
        ),
      ),
    );
  }
}
