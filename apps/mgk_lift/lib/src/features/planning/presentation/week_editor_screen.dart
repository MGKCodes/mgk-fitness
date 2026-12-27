import 'dart:async';

import 'package:flutter/material.dart';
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
/// day holds is carried to another, and the days between move up or down one,
/// as the lifts of a workout do in its own editor.
///
/// Pops with the week chosen, by weekday, or null if it was left.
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

/// What one place in the week holds, with a key that goes with it when it is
/// carried to another day. Keyed by weekday, the list could not animate a
/// drag: every key would stay where it was.
class _Slot {
  _Slot(this.choice) : key = UniqueKey();

  final Key key;

  /// Null is rest.
  DayChoice? choice;
}

class _WeekEditorScreenState extends State<WeekEditorScreen> {
  /// Monday to Sunday.
  late final List<_Slot> _days = <_Slot>[
    for (var d = DateTime.monday; d <= DateTime.sunday; d++)
      _Slot(widget.initial[d]),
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
    for (final (i, day) in _days.indexed) i + 1: ?day.choice,
  };

  bool _changedFrom(Map<int, DayChoice> before, Map<int, DayChoice> week) {
    if (week.length != before.length) return true;
    for (final e in week.entries) {
      if (before[e.key] != e.value) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final week = _week;
    final changed = _changedFrom(widget.initial, week);
    return Scaffold(
      backgroundColor: AppColors.ground,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const PageHead('Your week'),
            Expanded(
              child: ReorderableListView.builder(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.sm,
                  AppSpacing.screen,
                  AppSpacing.lg,
                ),
                buildDefaultDragHandles: false,
                header: Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                  child: Text(
                    _choices.isEmpty
                        ? 'You have no saved workouts yet. Save one from '
                              'Today, then come back and put it on a day.'
                        : 'Pick the workout for each day you train. What is '
                              'in a workout is changed in the workout itself.',
                    style: LiftType.text(
                      16,
                      color: AppColors.textBody,
                      height: 1.4,
                    ),
                  ),
                ),
                footer: const SizedBox(
                  height: 1,
                  child: ColoredBox(color: AppColors.hairline),
                ),
                itemCount: _days.length,
                proxyDecorator: (child, _, animation) => liftedWhileDragged(
                  Material(
                    type: MaterialType.transparency,
                    // The held card stands a little wider than the row, so its
                    // corners clear what is in it.
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        const Positioned.fill(
                          left: -AppSpacing.md,
                          right: -AppSpacing.md,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: AppRadius.cardAll,
                            ),
                          ),
                        ),
                        child,
                      ],
                    ),
                  ),
                  animation,
                ),
                onReorderStart: (_) => unawaited(AppHaptics.tap()),
                onReorderItem: (from, to) =>
                    setState(() => _days.insert(to, _days.removeAt(from))),
                itemBuilder: (context, i) => _DayRow(
                  key: _days[i].key,
                  index: i,
                  chosen: _days[i].choice,
                  choices: _choices,
                  onChoose: (c) => setState(() => _days[i].choice = c),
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
    );
  }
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
  });

  /// Its place in the week, Monday being 0.
  final int index;
  final DayChoice? chosen;
  final List<DayChoice> choices;
  final ValueChanged<DayChoice?> onChoose;

  /// The lifts of a day, as one quiet line.
  static String _liftsOf(DayChoice day) =>
      (day.workout?.movements.map((m) => m.name) ??
              day.slots.map((s) => s.movement))
          .join(', ');

  @override
  Widget build(BuildContext context) {
    final picked = chosen;
    final weekday = kWeekdays[index];
    final lifts = picked == null ? '' : _liftsOf(picked);
    return Container(
      key: ValueKey<String>('week-$weekday'),
      padding: const EdgeInsets.only(top: 10, bottom: AppSpacing.md),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              ReorderableDragStartListener(
                index: index,
                child: const SizedBox(
                  width: 34,
                  height: 48,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Icon(
                      Icons.drag_handle,
                      size: 22,
                      color: AppColors.textLabel,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ReorderableDelayedDragStartListener(
                  index: index,
                  child: Semantics(
                    container: true,
                    label: <String>[
                      weekday,
                      picked?.label ?? 'Rest',
                      if (picked != null) countOf(picked.movementCount, 'lift'),
                      if (lifts.isNotEmpty) lifts,
                    ].join(', '),
                    excludeSemantics: true,
                    // Held anywhere across the row, not only on its letters.
                    child: Container(
                      color: Colors.transparent,
                      constraints: const BoxConstraints(minHeight: 48),
                      alignment: AlignmentDirectional.centerStart,
                      child: _words(picked, weekday, lifts),
                    ),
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
