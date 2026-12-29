import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../../tracking/domain/workout_library.dart';
import '../../tracking/presentation/lifted_while_dragged.dart';
import '../../tracking/presentation/today_words.dart';
import '../domain/week_of_workouts.dart';

/// The week, a day at a time: which saved workout each day is, or rest.
///
/// **This is the plan's editor, and it holds no movements.** What is in a day
/// is what is in the workout, and that is edited where workouts are. All this
/// screen decides is which workout falls on which day, which is the one thing
/// a plan knows that a workout does not.
///
/// A day is set with one tap on a tag. Held by its handle or its name, what a
/// day holds is carried to another, and **the two change places**. Nothing
/// else moves: a week is seven places, not a list, and carrying Monday to
/// Thursday says nothing about Tuesday.
///
/// Pops with the week chosen, by weekday, or null if it was left. Leaving a
/// week that was changed asks first, as the workout editor does.
class WeekEditorScreen extends StatefulWidget {
  const WeekEditorScreen({
    super.key,
    required this.saved,
    this.initial = const <int, DayChoice>{},
  });

  /// The lifter's saved workouts: what a day can be set to.
  final List<SavedWorkout> saved;

  /// The week as it stands. A day in it that is not a saved workout (one a
  /// coach built) stays on offer, so it can be moved without being lost.
  final Map<int, DayChoice> initial;

  static Future<Map<int, DayChoice>?> open(
    BuildContext context, {
    required List<SavedWorkout> saved,
    Map<int, DayChoice> initial = const <int, DayChoice>{},
  }) => Navigator.of(context).push<Map<int, DayChoice>>(
    MaterialPageRoute<Map<int, DayChoice>>(
      builder: (_) => WeekEditorScreen(saved: saved, initial: initial),
    ),
  );

  @override
  State<WeekEditorScreen> createState() => _WeekEditorScreenState();
}

class _WeekEditorScreenState extends State<WeekEditorScreen> {
  /// Monday to Sunday. Null is rest.
  late final List<DayChoice?> _days = <DayChoice?>[
    for (var d = DateTime.monday; d <= DateTime.sunday; d++) widget.initial[d],
  ];

  /// Everything a day can be: the plan's own days first, as they are what is
  /// there now, then every saved workout.
  late final List<DayChoice> _choices = <DayChoice>[
    ...<DayChoice>{
      for (final c in widget.initial.values)
        if (c.workout == null) c,
    },
    for (final w in widget.saved) DayChoice.workout(w),
  ];

  /// The week chosen, by weekday, without its rest days.
  Map<int, DayChoice> get _week => <int, DayChoice>{
    for (final (i, day) in _days.indexed) i + 1: ?day,
  };

  bool _changedFrom(Map<int, DayChoice> before, Map<int, DayChoice> week) {
    if (week.length != before.length) return true;
    for (final e in week.entries) {
      if (before[e.key] != e.value) return true;
    }
    return false;
  }

  Future<void> _leave() async {
    if (!_changedFrom(widget.initial, _week)) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await showConfirmSheet<bool>(
      context: context,
      question: 'Discard changes?',
      explanation: 'What you changed here will not be saved.',
      choices: <ConfirmChoice<bool>>[
        const ConfirmChoice<bool>('Keep editing', false),
        ConfirmChoice<bool>.danger('Discard', true, said: 'Discard changes'),
      ],
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  // ---- Carrying a day to another ------------------------------------------

  final GlobalKey _list = GlobalKey();
  late final List<GlobalKey> _rows = <GlobalKey>[
    for (var i = 0; i < DateTime.daysPerWeek; i++) GlobalKey(),
  ];

  /// The place the day in hand came from, and the one it is over.
  int? _from;
  int? _over;

  /// Where the finger is, on the screen.
  Offset? _finger;

  /// Scrolls the week when the finger nears either end of it.
  EdgeDraggingAutoScroller? _scroller;

  /// The day under the finger, or null for none.
  ///
  /// Asked of where the rows are now and not of where they were when the
  /// finger last moved: held at an edge, the week scrolls under a finger that
  /// is still.
  int? get _under {
    final finger = _finger;
    if (finger == null) return null;
    for (final (i, key) in _rows.indexed) {
      final box = key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null) continue;
      final y = box.globalToLocal(finger).dy;
      // The room under Sunday is Sunday's: it is where a finger ends up that
      // has scrolled the week to its foot.
      final last = i == _rows.length - 1;
      if (y >= 0 && (last || y < box.size.height)) return i;
    }
    return null;
  }

  void _pickedUp(int i) {
    unawaited(AppHaptics.tap());
    setState(() => _from = i);
  }

  void _carriedTo(BuildContext list, Offset finger) {
    _finger = finger;
    _look();
    final scroller = _scroller ??= EdgeDraggingAutoScroller(
      Scrollable.of(list),
      onScrollViewScrolled: _scrolled,
      velocityScalar: 50,
    );
    scroller.startAutoScrollIfNecessary(_reach(finger));
  }

  void _scrolled() {
    final finger = _finger;
    if (!mounted || finger == null) return;
    _look();
    _scroller?.startAutoScrollIfNecessary(_reach(finger));
  }

  /// How near an end of the list the finger comes before it scrolls.
  static Rect _reach(Offset finger) =>
      Rect.fromCenter(center: finger, width: 1, height: 80);

  void _look() {
    final over = _under;
    if (over != _over) setState(() => _over = over);
  }

  void _dropped(int from) {
    final to = _under;
    if (to != null) _swap(from, to);
  }

  void _letGo() {
    _scroller?.stopAutoScroll();
    _finger = null;
    if (!mounted) return;
    setState(() {
      _from = null;
      _over = null;
    });
  }

  void _swap(int a, int b) {
    if (a == b) return;
    setState(() {
      final held = _days[a];
      _days[a] = _days[b];
      _days[b] = held;
    });
  }

  @override
  Widget build(BuildContext context) {
    final week = _week;
    final changed = _changedFrom(widget.initial, week);
    return PopScope(
      // A back gesture over unsaved changes asks first, the same as the arrow.
      canPop: !changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        backgroundColor: AppColors.ground,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PageHead('Your week', onBack: _leave),
              Expanded(
                child: DragTarget<int>(
                  onAcceptWithDetails: (day) => _dropped(day.data),
                  builder: (context, _, _) => SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screen,
                      AppSpacing.sm,
                      AppSpacing.screen,
                      AppSpacing.lg,
                    ),
                    child: _sevenDays(),
                  ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.sm,
              AppSpacing.screen,
              AppSpacing.md,
            ),
            child: SlabButton(
              label: switch (week.length) {
                0 => 'Pick at least one day',
                1 => 'Save 1 day a week',
                final n => 'Save $n days a week',
              },
              onPressed: week.isEmpty || !changed
                  ? null
                  : () => Navigator.of(context).pop(week),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sevenDays() => Column(
    key: _list,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
        child: Text(
          _choices.isEmpty
              ? 'You have no saved workouts yet. Save one from '
                    'Today, then come back and put it on a day.'
              : 'Pick the workout for each day you train. What is '
                    'in a workout is changed in the workout itself.',
          style: LiftType.text(16, color: AppColors.textBody, height: 1.4),
        ),
      ),
      for (final (i, day) in _days.indexed)
        _DayRow(
          key: _rows[i],
          index: i,
          chosen: day,
          choices: _choices,
          onChoose: (c) => setState(() => _days[i] = c),
          held: _from == i,
          offered: _from != null && _from != i && _over == i,
          onPickedUp: () => _pickedUp(i),
          onCarried: (finger) => _carriedTo(_list.currentContext!, finger),
          onLetGo: _letGo,
          onSwap: (to) => _swap(i, to),
        ),
      const SizedBox(height: 1, child: ColoredBox(color: AppColors.hairline)),
    ],
  );
}

/// One day of the week and everything it can be, all on show: one tap sets
/// it, with no sheet to open and close seven times.
class _DayRow extends StatelessWidget {
  const _DayRow({
    super.key,
    required this.index,
    required this.chosen,
    required this.choices,
    required this.onChoose,
    required this.held,
    required this.offered,
    required this.onPickedUp,
    required this.onCarried,
    required this.onLetGo,
    required this.onSwap,
  });

  /// Its place in the week, Monday being 0.
  final int index;
  final DayChoice? chosen;
  final List<DayChoice> choices;
  final ValueChanged<DayChoice?> onChoose;

  /// This is the day in hand: its place stays where it is, dimmed.
  final bool held;

  /// The day in hand is over this one, and would change places with it.
  final bool offered;

  final VoidCallback onPickedUp;

  /// Given where the finger is, on the screen.
  final ValueChanged<Offset> onCarried;
  final VoidCallback onLetGo;

  /// Changes places with another day, by its place in the week. What a screen
  /// reader is given instead of the drag.
  final ValueChanged<int> onSwap;

  /// The lifts of a day, as one quiet line.
  static String _liftsOf(DayChoice day) =>
      (day.workout?.movements.map((m) => m.name) ??
              day.slots.map((s) => s.movement))
          .join(', ');

  @override
  Widget build(BuildContext context) => Stack(
    key: ValueKey<String>('week-${kWeekdays[index]}'),
    clipBehavior: Clip.none,
    children: <Widget>[
      if (offered) const _Card(edge: AppColors.textPrimary),
      Opacity(
        opacity: held ? AppOpacity.disabled : 1,
        child: _row(context, inHand: false),
      ),
    ],
  );

  /// The row as it is carried: as wide as it stands in the week, on a card.
  Widget _inHand(BuildContext context) => SizedBox(
    width: (context.findRenderObject()! as RenderBox).size.width,
    child: liftedWhileDragged(
      Material(
        type: MaterialType.transparency,
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[const _Card(), _row(context, inHand: true)],
        ),
      ),
      kAlwaysCompleteAnimation,
    ),
  );

  Widget _row(BuildContext context, {required bool inHand}) {
    final picked = chosen;
    final weekday = kWeekdays[index];
    final lifts = picked == null ? '' : _liftsOf(picked);

    // Held anywhere across the row, not only on its letters.
    final words = Container(
      color: Colors.transparent,
      constraints: const BoxConstraints(minHeight: 48),
      alignment: AlignmentDirectional.centerStart,
      child: _words(picked, weekday, lifts),
    );
    const handle = SizedBox(
      width: 34,
      height: 48,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Icon(Icons.drag_handle, size: 22, color: AppColors.textLabel),
      ),
    );

    // The row hangs from the finger where it was taken up.
    Offset anchor(Draggable<Object> _, BuildContext _, Offset finger) =>
        (context.findRenderObject()! as RenderBox).globalToLocal(finger);

    return Container(
      padding: const EdgeInsets.only(top: 10, bottom: AppSpacing.md),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            // A card has its own edge.
            color: inHand || offered ? Colors.transparent : AppColors.hairline,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (inHand)
                handle
              else
                Draggable<int>(
                  data: index,
                  axis: Axis.vertical,
                  maxSimultaneousDrags: 1,
                  dragAnchorStrategy: anchor,
                  feedback: Builder(builder: (_) => _inHand(context)),
                  onDragStarted: onPickedUp,
                  onDragUpdate: (d) => onCarried(d.globalPosition),
                  onDragEnd: (_) => onLetGo(),
                  child: handle,
                ),
              Expanded(
                child: inHand
                    ? words
                    : Semantics(
                        container: true,
                        label: <String>[
                          weekday,
                          picked?.label ?? 'Rest',
                          if (picked != null)
                            countOf(picked.movementCount, 'lift'),
                          if (lifts.isNotEmpty) lifts,
                        ].join(', '),
                        customSemanticsActions: _moves(context),
                        excludeSemantics: true,
                        child: LongPressDraggable<int>(
                          data: index,
                          axis: Axis.vertical,
                          maxSimultaneousDrags: 1,
                          dragAnchorStrategy: anchor,
                          // Its own tick, the same as the handle's.
                          hapticFeedbackOnStart: false,
                          feedback: Builder(builder: (_) => _inHand(context)),
                          onDragStarted: onPickedUp,
                          onDragUpdate: (d) => onCarried(d.globalPosition),
                          onDragEnd: (_) => onLetGo(),
                          child: words,
                        ),
                      ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: AppSpacing.sm,
            children: <Widget>[
              ChoiceTag(
                label: 'Rest',
                semanticsLabel: 'Rest on $weekday',
                selected: picked == null,
                onTap: () => onChoose(null),
              ),
              for (final c in choices)
                ChoiceTag(
                  label: c.label,
                  semanticsLabel: '${c.label} on $weekday',
                  selected: picked == c,
                  onTap: () => onChoose(c),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// The drag, for a screen reader: the day above and the day below, by the
  /// phone's own words for them.
  Map<CustomSemanticsAction, VoidCallback> _moves(BuildContext context) {
    final words = WidgetsLocalizations.of(context);
    return <CustomSemanticsAction, VoidCallback>{
      if (index > 0)
        CustomSemanticsAction(label: words.reorderItemUp): () =>
            onSwap(index - 1),
      if (index < DateTime.daysPerWeek - 1)
        CustomSemanticsAction(label: words.reorderItemDown): () =>
            onSwap(index + 1),
    };
  }

  Widget _words(DayChoice? picked, String weekday, String lifts) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: AppSpacing.md,
        children: <Widget>[
          CapLabel(weekday),
          if (picked != null) CapLabel(countOf(picked.movementCount, 'lift')),
        ],
      ),
      const SizedBox(height: 3),
      Text(
        picked?.label ?? 'Rest',
        style: picked == null
            ? LiftType.text(18, color: AppColors.textLabel, height: 1.2)
            : LiftType.text(18, weight: LiftType.heavy, height: 1.2),
      ),
      if (lifts.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Text(
            lifts,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: LiftType.text(14, color: AppColors.textLabel, height: 1.35),
          ),
        ),
    ],
  );
}

/// The card behind a day that is held, and round the one it would change
/// places with. A little wider than the row, so its corners clear what is in
/// it.
class _Card extends StatelessWidget {
  const _Card({this.edge});

  final Color? edge;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    left: -AppSpacing.md,
    right: -AppSpacing.md,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.cardAll,
        border: edge == null ? null : Border.all(color: edge!, width: 2),
      ),
    ),
  );
}
