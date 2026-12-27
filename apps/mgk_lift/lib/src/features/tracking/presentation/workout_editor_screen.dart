import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../data/exercise_lookup.dart';
import '../domain/previous_performance.dart';
import '../domain/session.dart';
import '../domain/workout_library.dart';
import 'exercise_picker_sheet.dart';
import 'lifted_while_dragged.dart';
import 'today_words.dart';

/// Edits a saved workout: its name, its lifts in order, and each lift's sets
/// and rep target.
///
/// **Editing only (R5).** The same screen used to build a workout from nothing
/// as well, and the design review found that nobody wanted to: a workout now
/// comes from a session saved as one, or from a starter. This is what "…" →
/// Edit opens, and the way back from saying yes to a change at Finish that
/// should have been no.
///
/// Returns the saved workout, or null if the lifter backed out.
class WorkoutEditorScreen extends StatefulWidget {
  const WorkoutEditorScreen({
    super.key,
    required this.library,
    required this.lookup,
    required this.workout,
    this.log = const <Session>[],
  });

  final WorkoutLibrary library;
  final ExerciseLookup lookup;

  final SavedWorkout workout;

  /// For the picker's recent movements.
  final List<Session> log;

  @override
  State<WorkoutEditorScreen> createState() => _WorkoutEditorScreenState();
}

/// A movement being edited, with a key that survives reordering. Keyed by index
/// the list could not animate a drag: every key changed when anything moved.
class _Row {
  _Row(this.movement) : key = UniqueKey();

  final Key key;
  TemplateMovement movement;
}

class _WorkoutEditorScreenState extends State<WorkoutEditorScreen> {
  late final TextEditingController _name = TextEditingController(
    text: widget.workout.name,
  );
  late final List<_Row> _rows = <_Row>[
    for (final m in widget.workout.movements) _Row(m),
  ];
  late final String _initialName = _name.text;
  late final List<TemplateMovement> _initial = <TemplateMovement>[
    for (final r in _rows) r.movement,
  ];
  bool _saving = false;

  bool get _dirty =>
      _name.text != _initialName ||
      _rows.length != _initial.length ||
      <int>[
        for (var i = 0; i < _rows.length; i++)
          if (_rows[i].movement != _initial[i]) i,
      ].isNotEmpty;

  /// Both halves are required, and the button says so by being disabled. A
  /// workout with no name cannot be found again; one with no movements starts
  /// an empty session, which is the state the library exists to get somebody
  /// out of.
  bool get _canSave =>
      !_saving && _name.text.trim().isNotEmpty && _rows.isNotEmpty;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _addMovements() async {
    final names = await ExercisePickerSheet.show(
      context,
      lookup: widget.lookup,
      recent: PreviousPerformance.recentNames(widget.log),
      room: SessionLimits.movements - _rows.length,
    );
    if (names == null || !mounted) return;
    setState(() {
      for (final n in names) {
        if (n.trim().isNotEmpty) _rows.add(_Row(TemplateMovement(n.trim())));
      }
    });
  }

  void _remove(_Row row) {
    final at = _rows.indexOf(row);
    setState(() => _rows.removeAt(at));
    AppToast.show(
      context,
      '${row.movement.name} removed.',
      actionLabel: 'Undo',
      onAction: () {
        if (!mounted) return;
        setState(() => _rows.insert(at.clamp(0, _rows.length), row));
      },
    );
  }

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);
    final movements = <TemplateMovement>[for (final r in _rows) r.movement];
    final saved = await widget.library.update(
      widget.workout.copyWith(name: _name.text.trim(), movements: movements),
    );
    if (!mounted) return;
    Navigator.of(context).pop(saved);
  }

  Future<void> _leave() async {
    if (!_dirty) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Discard changes?'),
        content: const Text('What you changed here will not be saved.'),
        actions: <Widget>[
          AppTextButton(
            label: 'Keep editing',
            onPressed: () => Navigator.of(dialog).pop(false),
          ),
          AppTextButton(
            label: 'Discard',
            onPressed: () => Navigator.of(dialog).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final full = _rows.length >= SessionLimits.movements;
    return PopScope(
      // A back gesture over unsaved changes asks first, the same as the arrow.
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: AppColors.ground,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PageHead('Edit workout', onBack: _leave),
              Expanded(
                child: ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    AppSpacing.sm,
                    AppSpacing.screen,
                    AppSpacing.lg,
                  ),
                  buildDefaultDragHandles: false,
                  // The name scrolls with the lifts: over a keyboard, at large
                  // text, there is no room for it to stand still.
                  header: _header(),
                  footer: _rows.isEmpty
                      ? Text(
                          'Nothing in it yet.',
                          style: LiftType.text(16, color: AppColors.textBody),
                        )
                      : const SizedBox(
                          height: 1,
                          child: ColoredBox(color: AppColors.hairline),
                        ),
                  itemCount: _rows.length,
                  // A dragged row lifts a little and settles back, the row
                  // itself and not a copy of it. The same lift, and the same
                  // tick on pick-up, as in the session, so the two read as one
                  // gesture.
                  proxyDecorator: (child, _, animation) => liftedWhileDragged(
                    Material(
                      type: MaterialType.transparency,
                      // The held card stands a little wider than the row, so
                      // its corners clear what is in it.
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
                      setState(() => _rows.insert(to, _rows.removeAt(from))),
                  itemBuilder: (context, i) => _LiftEditor(
                    key: _rows[i].key,
                    index: i,
                    movement: _rows[i].movement,
                    onChanged: (m) => setState(() => _rows[i].movement = m),
                    onRemove: () => _remove(_rows[i]),
                  ),
                ),
              ),
            ],
          ),
        ),
        // The bar slot, not the foot of the body: a snackbar sits **above**
        // this slot, where it covered a body-level Save for the four seconds
        // after every removal, and a quick Save landed on "Undo" instead.
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.sm,
              AppSpacing.screen,
              AppSpacing.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SlabButton(
                  label: 'Add lifts',
                  filled: false,
                  compact: true,
                  onPressed: full ? null : _addMovements,
                ),
                if (full)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(
                      '${SessionLimits.movements} lifts is the most one '
                      'workout holds.',
                      textAlign: TextAlign.center,
                      style: LiftType.text(14, color: AppColors.textLabel),
                    ),
                  ),
                const SizedBox(height: AppSpacing.sm),
                SlabButton(
                  label: 'Save',
                  busy: _saving,
                  onPressed: _canSave ? _save : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      const CapLabel('Name'),
      const SizedBox(height: AppSpacing.sm),
      Semantics(
        label: 'Name',
        child: TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: <TextInputFormatter>[
            LengthLimitingTextInputFormatter(SessionLimits.nameLength),
          ],
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          cursorColor: AppColors.textPrimary,
          style: liftFieldText(weight: LiftType.semi),
          decoration: liftField(hint: 'Push day, Leg day, Upper body'),
          onChanged: (_) => setState(() {}),
        ),
      ),
      const SizedBox(height: AppSpacing.xl),
      CapLabel(countOf(_rows.length, 'lift')),
      const SizedBox(height: AppSpacing.sm),
    ],
  );
}

/// One lift in the editor: its handle and name on top, its sets and rep target
/// beneath. Two lines, because one could not hold a name, a stepper, a field
/// and two controls on a phone without cutting the name to a word.
///
/// **Two ways to pick it up.** The handle drags at a touch, as it always has.
/// Holding the name lifts it too, because that is how a lift is moved in the
/// running session, where there is no handle (see `SetSheet`): a lifter who
/// learnt it there finds it works here. The second line is left alone: it is a
/// stepper and a field, which have their own uses for a finger.
class _LiftEditor extends StatelessWidget {
  const _LiftEditor({
    super.key,
    required this.index,
    required this.movement,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final TemplateMovement movement;
  final ValueChanged<TemplateMovement> onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final sets = movement.sets;
    return Container(
      padding: const EdgeInsets.only(top: 2, bottom: AppSpacing.sm),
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
                  // Held anywhere across the name's width, not only on the
                  // letters of a short one.
                  child: Container(
                    color: Colors.transparent,
                    constraints: const BoxConstraints(minHeight: 48),
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      movement.name,
                      style: LiftType.text(
                        16,
                        weight: LiftType.semi,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
              ),
              Transform.translate(
                offset: const Offset(14, 0),
                child: AppIconButton(
                  icon: Icons.close,
                  onPressed: onRemove,
                  tooltip: 'Remove ${movement.name}',
                  size: 20,
                  color: AppColors.textLabel,
                ),
              ),
            ],
          ),
          // Two groups that sit at either end, and stack when the text is too
          // large for both on one line.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              // Drawn smaller before it is cut, on a narrow phone at the
              // largest text.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const CapLabel('Sets'),
                    AppIconButton(
                      icon: Icons.remove,
                      size: 20,
                      tooltip: 'One fewer set of ${movement.name}',
                      color: AppColors.textPrimary,
                      onPressed: sets <= 1
                          ? null
                          : () => onChanged(movement.copyWith(sets: sets - 1)),
                    ),
                    // At least 28 wide so the steppers do not shift between 9
                    // and 10; wider when the text is.
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 28),
                      child: Text(
                        '$sets',
                        semanticsLabel: countOf(sets, 'set'),
                        textAlign: TextAlign.center,
                        style: LiftType.text(20, weight: LiftType.heavy),
                      ),
                    ),
                    AppIconButton(
                      icon: Icons.add,
                      size: 20,
                      tooltip: 'One more set of ${movement.name}',
                      color: AppColors.textPrimary,
                      onPressed: sets >= SessionLimits.setsPerMovement
                          ? null
                          : () => onChanged(movement.copyWith(sets: sets + 1)),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const CapLabel('Reps'),
                  const SizedBox(width: AppSpacing.sm),
                  SizedBox(
                    // Room for "200" at the phone's text size.
                    width: MediaQuery.textScalerOf(
                      context,
                    ).scale(48).clamp(58, 160).toDouble(),
                    child: Semantics(
                      label: 'Reps for ${movement.name}, any if left empty',
                      child: _RepTargetField(
                        value: movement.repTarget,
                        onChanged: (reps) =>
                            onChanged(movement.copyWith(repTarget: () => reps)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A rep target, or blank for "whatever you did last time".
class _RepTargetField extends StatefulWidget {
  const _RepTargetField({required this.value, required this.onChanged});

  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  State<_RepTargetField> createState() => _RepTargetFieldState();
}

class _RepTargetFieldState extends State<_RepTargetField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value?.toString() ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      inputFormatters: <TextInputFormatter>[
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(3),
        // Past the limit is refused, not clamped — the same rule as a set.
        TextInputFormatter.withFunction(
          (oldValue, newValue) =>
              newValue.text.isNotEmpty &&
                  (int.tryParse(newValue.text) ?? 0) > SessionLimits.maxReps
              ? oldValue
              : newValue,
        ),
      ],
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      cursorColor: AppColors.textPrimary,
      style: liftFieldText(weight: LiftType.heavy),
      decoration: liftField(
        hint: 'Any',
        padding: const EdgeInsets.symmetric(vertical: 13),
      ),
      onChanged: (text) {
        final reps = int.tryParse(text);
        widget.onChanged(reps == null || reps == 0 ? null : reps);
      },
    );
  }
}
