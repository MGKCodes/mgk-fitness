import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../../sync/presentation/backup_scheduler.dart';
import '../data/exercise_lookup.dart';
import '../data/starters.dart';
import '../domain/session.dart';
import '../domain/workout_library.dart';
import '../domain/workout_template.dart';
import 'menu_sheet.dart';
import 'resume_or_discard.dart';
import 'session_row.dart';
import 'today_words.dart';
import 'workout_editor_screen.dart';

/// What the library was left with.
sealed class LibraryOutcome {
  const LibraryOutcome();
}

/// Start this workout — throwing away the session that was open first, when
/// the lifter said so.
final class StartWorkout extends LibraryOutcome {
  const StartWorkout(this.workout, {this.discardingOpen = false});

  final SavedWorkout workout;

  /// True only when the lifter answered "Discard it" to "Push is still open".
  final bool discardingOpen;
}

/// Start a session with nothing in it, movements added as it goes.
final class StartBlank extends LibraryOutcome {
  const StartBlank();
}

/// Go back to the session that was already open.
final class ResumeOpen extends LibraryOutcome {
  const ResumeOpen();
}

/// **Your workouts** — the lifter's library, and what a session starts from.
///
/// Each row does the two things a row is for: **Start**, and a "…" for Edit,
/// Duplicate and Delete. Tapping the row opens it in place to the workout as
/// a sheet, a square to a set, with Start as the screen's one filled button.
///
/// **This is where a session starts from** (docs/lift-2.0.0-track.md, TR2 and
/// TR8): Today's *Start a session* opens it, so it leads with a blank session
/// above the saved ones. And it is a list to be read, so it is rows between
/// hairlines on a plain ground, with no photographs.
///
/// **There is no preview any more** (the design review's finding 7). A row
/// opened a sheet that showed the workout and offered Start, which was one
/// screen between the lifter and the thing they came to do; what the sheet
/// showed now opens inside the row, and Start is on the row itself. Nor is
/// there a builder (R5): a workout comes from a session saved as one, or from
/// one of the three starters, and the editor is for changing one that exists.
///
/// Pops with a [LibraryOutcome], or null.
class WorkoutLibraryScreen extends StatefulWidget {
  const WorkoutLibraryScreen({
    super.key,
    required this.library,
    required this.lookup,
    this.log = const <Session>[],
    this.startLabel = 'Start',
    this.openSessionName,
    this.openAt,
    this.backup,
    this.offerBlank = false,
  });

  /// Whether a blank session is offered above the workouts. True when the
  /// screen was opened to start something; false when it is filling a session
  /// that is already running, where "blank" would mean nothing.
  final bool offerBlank;

  final WorkoutLibrary library;
  final ExerciseLookup lookup;

  /// For "last done", and the editor's recent movements.
  final List<Session> log;

  /// `Start`, or `Use` when the library was opened to fill a session that is
  /// already running.
  final String startLabel;

  /// The session already open, when there is one. Start then asks whether to
  /// resume it or discard it — a session is never overwritten without being
  /// asked, and the library no longer says "no" and leaves it at that.
  final String? openSessionName;

  /// The workout whose row starts open — Track's card opens the library at
  /// the workout it shows.
  final String? openAt;

  /// Where backup stands, for the mark on a row not yet backed up. Null is a
  /// build with no server.
  final ValueListenable<BackupStatus>? backup;

  static Future<LibraryOutcome?> open(
    BuildContext context, {
    required WorkoutLibrary library,
    required ExerciseLookup lookup,
    List<Session> log = const <Session>[],
    String startLabel = 'Start',
    String? openSessionName,
    String? openAt,
    ValueListenable<BackupStatus>? backup,
    bool offerBlank = false,
  }) => Navigator.of(context).push<LibraryOutcome>(
    MaterialPageRoute<LibraryOutcome>(
      builder: (_) => WorkoutLibraryScreen(
        library: library,
        lookup: lookup,
        log: log,
        startLabel: startLabel,
        openSessionName: openSessionName,
        openAt: openAt,
        backup: backup,
        offerBlank: offerBlank,
      ),
    ),
  );

  @override
  State<WorkoutLibraryScreen> createState() => _WorkoutLibraryScreenState();
}

enum _RowAction { edit, duplicate, delete }

class _WorkoutLibraryScreenState extends State<WorkoutLibraryScreen> {
  List<SavedWorkout>? _saved;

  /// The row opened to its movements. One at a time: two open rows is a
  /// comparison nobody asked for, pushing the rest of the list off the screen.
  late String? _expanded = widget.openAt;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final saved = await widget.library.all();
    if (!mounted) return;
    setState(() => _saved = saved);
  }

  void _say(String message, {String? action, VoidCallback? onAction}) =>
      AppToast.show(context, message, actionLabel: action, onAction: onAction);

  Future<void> _start(SavedWorkout workout) async {
    final open = widget.openSessionName;
    if (open == null) {
      Navigator.of(context).pop(StartWorkout(workout));
      return;
    }
    final choice = await askResumeOrDiscard(
      context,
      openName: open,
      wantedName: workout.name,
    );
    if (!mounted || choice == null) return;
    Navigator.of(context).pop(switch (choice) {
      OpenSessionChoice.resume => const ResumeOpen(),
      OpenSessionChoice.discardAndStart => StartWorkout(
        workout,
        discardingOpen: true,
      ),
    });
  }

  Future<void> _more(SavedWorkout workout) async {
    final choice = await showLiftSheet<_RowAction>(
      context: context,
      builder: (sheet) {
        void pick(_RowAction action) => Navigator.of(sheet).pop(action);
        return MenuSheet(
          title: workout.name,
          children: <Widget>[
            MenuRow(
              Icons.edit_outlined,
              'Edit',
              onTap: () => pick(_RowAction.edit),
            ),
            MenuRow(
              Icons.copy_outlined,
              'Duplicate',
              onTap: () => pick(_RowAction.duplicate),
            ),
            MenuRow(
              Icons.delete_outline,
              'Delete',
              danger: true,
              onTap: () => pick(_RowAction.delete),
            ),
          ],
        );
      },
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case _RowAction.edit:
        await _edit(workout);
      case _RowAction.duplicate:
        final copy = await widget.library.save(
          name: uniqueWorkoutName(workout.name, <String>[
            for (final w in _saved ?? const <SavedWorkout>[]) w.name,
          ]),
          movements: workout.movements,
        );
        await _load();
        _say('${copy.name} added.');
      case _RowAction.delete:
        await _delete(workout);
    }
  }

  Future<void> _edit(SavedWorkout workout) async {
    await Navigator.of(context).push<SavedWorkout>(
      MaterialPageRoute<SavedWorkout>(
        builder: (_) => WorkoutEditorScreen(
          library: widget.library,
          lookup: widget.lookup,
          workout: workout,
          log: widget.log,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _delete(SavedWorkout workout) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Delete ${workout.name}?'),
        content: const Text(
          'The sessions you did from it stay in your log. Only the saved '
          'workout goes.',
        ),
        actions: <Widget>[
          AppTextButton(
            label: 'Keep it',
            onPressed: () => Navigator.of(dialog).pop(false),
          ),
          AppTextButton(
            label: 'Delete',
            onPressed: () => Navigator.of(dialog).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.library.remove(workout.id);
    await _load();
    if (!mounted) return;
    _say(
      '${workout.name} deleted.',
      action: 'Undo',
      onAction: () async {
        await widget.library.restore(workout.id);
        await _load();
      },
    );
  }

  /// One of the three starting points (R11), with an Undo that takes back
  /// exactly what was added.
  Future<void> _addStarter(WorkoutSplit split) async {
    final added = await addStarter(widget.library, split);
    await _load();
    if (!mounted) return;
    unawaited(AppHaptics.selection());
    _say(
      added.length == 1
          ? '${added.single.name} added.'
          : '${split.name} added: ${added.length} workouts.',
      action: 'Undo',
      onAction: () async {
        for (final w in added) {
          await widget.library.remove(w.id);
        }
        await _load();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final saved = _saved;
    return Scaffold(
      backgroundColor: AppColors.ground,
      body: SafeArea(
        // The list runs on to the foot of the phone and clears it at its end.
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const PageHead('Your workouts'),
            Expanded(
              // Null is "not read yet", empty is "you have none". A spinner
              // where the empty state belongs tells a new lifter to wait for
              // something that is never coming.
              child: saved == null
                  ? const Center(
                      child: SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : ListView(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.screen,
                        AppSpacing.sm,
                        AppSpacing.screen,
                        MediaQuery.paddingOf(context).bottom + AppSpacing.xxl,
                      ),
                      children: <Widget>[
                        // Only with nothing open: a blank start on top of a
                        // running session would have to throw that session
                        // away, and this does not ask.
                        if (widget.offerBlank && widget.openSessionName == null)
                          _Blank(
                            // With nothing saved it is the way to start. Over
                            // a list, the workouts are.
                            filled: saved.isEmpty,
                            onStart: () =>
                                Navigator.of(context).pop(const StartBlank()),
                          ),
                        if (saved.isEmpty)
                          _Starters(onAdd: _addStarter)
                        else
                          ..._rows(saved),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _rows(List<SavedWorkout> saved) => <Widget>[
    for (final (i, workout) in saved.indexed)
      Entrance(
        key: ValueKey<String>(workout.id),
        index: i,
        child: _WorkoutRow(
          workout: workout,
          lastDone: lastDone(workout.id, widget.log),
          expanded: _expanded == workout.id,
          startLabel: widget.startLabel,
          onToggle: () => setState(
            () => _expanded = _expanded == workout.id ? null : workout.id,
          ),
          onStart: () => _start(workout),
          onMore: () => _more(workout),
          backup: widget.backup,
        ),
      ),
    const SizedBox(height: 1, child: ColoredBox(color: AppColors.hairline)),
    const SizedBox(height: AppSpacing.lg),
    Text(
      'To add one, finish a session and save it as a workout.',
      style: LiftType.text(14, color: AppColors.textLabel, height: 1.4),
    ),
  ];
}

/// A saved workout: its name and what is in it, Start, and the rest of what
/// can be done to it. Open, it is the workout as a sheet.
class _WorkoutRow extends StatelessWidget {
  const _WorkoutRow({
    required this.workout,
    required this.lastDone,
    required this.expanded,
    required this.startLabel,
    required this.onToggle,
    required this.onStart,
    required this.onMore,
    this.backup,
  });

  final SavedWorkout workout;
  final DateTime? lastDone;
  final bool expanded;
  final String startLabel;
  final VoidCallback onToggle;
  final VoidCallback onStart;
  final VoidCallback onMore;
  final ValueListenable<BackupStatus>? backup;

  @override
  Widget build(BuildContext context) {
    final backup = this.backup;
    if (backup == null) return _row(context, waiting: false);
    return ValueListenableBuilder<BackupStatus>(
      valueListenable: backup,
      builder: (context, status, _) =>
          _row(context, waiting: isWaitingForBackup(status, workout.id)),
    );
  }

  Widget _row(BuildContext context, {required bool waiting}) {
    final large = isLargeText(context);
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (waiting) ...<Widget>[
          const ExcludeSemantics(child: NotBackedUpMark()),
          const SizedBox(width: AppSpacing.sm),
        ],
        // Open, Start is the filled button under the sheet.
        if (!expanded)
          SlabTag(
            label: startLabel,
            semanticsLabel: '$startLabel ${workout.name}',
            onPressed: onStart,
          ),
        // Out by the button's own padding, so the dots meet the margin.
        Transform.translate(
          offset: const Offset(12, 0),
          child: AppIconButton(
            icon: Icons.more_horiz,
            tooltip: 'More for ${workout.name}',
            color: AppColors.textLabel,
            onPressed: onMore,
          ),
        ),
      ],
    );
    final words = _words(waiting: waiting);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // At large text the name takes the width, and what can be done to
          // it a line of its own.
          if (large) ...<Widget>[
            words,
            Align(alignment: AlignmentDirectional.centerEnd, child: actions),
          ] else
            Row(
              children: <Widget>[
                Expanded(child: words),
                const SizedBox(width: AppSpacing.sm),
                actions,
              ],
            ),
          AnimatedSize(
            duration: AppMotion.base,
            curve: AppMotion.standard,
            alignment: Alignment.topCenter,
            child: expanded
                ? Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        SetSheet(
                          lines: workoutLines(workout),
                          endHeader: '',
                          endWidth: 0,
                          nameLines: 3,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        SlabButton(label: startLabel, onPressed: onStart),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  /// The name, how much is in it, and what: "6 lifts" does not tell a Push
  /// from a Pull in a list of six. Open, the sheet says what.
  Widget _words({required bool waiting}) {
    final line = workoutLine(workout, lastDone);
    final names = workout.movementNames;
    final more = names.length - 3;
    final lifts =
        '${names.take(3).join(', ')}${more > 0 ? ' and $more more' : ''}';
    return Semantics(
      container: true,
      button: true,
      expanded: expanded,
      label: <String>[
        workout.name,
        line,
        if (!expanded && names.isNotEmpty) lifts,
        if (waiting) 'not backed up yet',
      ].join(', '),
      onTap: onToggle,
      excludeSemantics: true,
      child: PressScale(
        // A list is scrolled as often as it is pressed.
        haptic: false,
        onTap: onToggle,
        child: Container(
          // Clear, not absent: the whole of it takes the press.
          color: Colors.transparent,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(
                workout.name,
                style: LiftType.text(18, weight: LiftType.heavy, height: 1.2),
              ),
              const SizedBox(height: 3),
              Text(
                line,
                style: LiftType.text(
                  14,
                  color: AppColors.textQuiet,
                  height: 1.3,
                ),
              ),
              if (!expanded && names.isNotEmpty) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  lifts,
                  style: LiftType.text(
                    14,
                    color: AppColors.textLabel,
                    height: 1.3,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A saved workout as rows of the sheet: a square to a set, with the reps it
/// aims at. A lift with no target has empty squares, as on Today.
List<SheetLine> workoutLines(SavedWorkout workout) => <SheetLine>[
  for (final m in workout.movements)
    SheetLine(
      name: m.name,
      squares: <SheetSquare>[
        for (var n = 0; n < m.sets; n++)
          SheetSquare('${m.repTarget ?? ''}', SquareState.planned),
      ],
      end: '',
      semanticsLabel:
          '${m.name}, ${countOf(m.sets, 'set')}'
          '${m.repTarget == null ? '' : ' of ${m.repTarget}'}',
    ),
];

/// Nothing saved yet: the three starting points (R11), each one press from
/// being in the library, because an empty list with a builder under it was the
/// same blank page the library was meant to solve.
class _Starters extends StatelessWidget {
  const _Starters({required this.onAdd});

  final ValueChanged<WorkoutSplit> onAdd;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Text(
        'Nothing saved yet',
        style: LiftType.text(20, weight: LiftType.heavy, height: 1.2),
      ),
      const SizedBox(height: AppSpacing.xs),
      Text(
        'Start from one of these, or finish a session and save it as a '
        'workout.',
        style: LiftType.text(16, color: AppColors.textBody, height: 1.4),
      ),
      const SizedBox(height: AppSpacing.lg),
      for (final (i, split) in starterSplits.indexed)
        Entrance(
          index: i,
          child: _StarterRow(split: split, onAdd: () => onAdd(split)),
        ),
      const SizedBox(height: 1, child: ColoredBox(color: AppColors.hairline)),
    ],
  );
}

class _StarterRow extends StatelessWidget {
  const _StarterRow({required this.split, required this.onAdd});

  final WorkoutSplit split;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final sessions = templatesOf(split);
    // The sessions by name, unless the one session is the split's own name
    // again: "Full Body, Full Body" said nothing twice.
    final holds = sessions.length == 1
        ? '1 workout'
        : sessions.map((t) => t.name).join(', ');
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.hairline)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    split.name,
                    style: LiftType.text(
                      18,
                      weight: LiftType.heavy,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${split.daysPerWeek} days a week: $holds',
                    style: LiftType.text(
                      14,
                      color: AppColors.textLabel,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          SlabTag(
            label: 'Add',
            semanticsLabel: 'Add ${split.name}',
            onPressed: onAdd,
          ),
        ],
      ),
    );
  }
}

/// A session with nothing in it, above everything saved: what *Start a
/// session* on Today meant before it opened this screen, kept one press away.
class _Blank extends StatelessWidget {
  const _Blank({required this.filled, required this.onStart});

  final bool filled;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SlabButton(label: 'Blank session', filled: filled, onPressed: onStart),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Add lifts as you go.',
          textAlign: TextAlign.center,
          style: LiftType.text(14, color: AppColors.textLabel, height: 1.35),
        ),
      ],
    ),
  );
}

/// `6 lifts, 18 sets, last done 23 Sep`, the line under a workout's name.
String workoutLine(SavedWorkout w, DateTime? lastDone) => <String>[
  countOf(w.movementCount, 'lift'),
  countOf(w.setCount, 'set'),
  lastDone == null ? 'not done yet' : 'last done ${dayAndMonth(lastDone)}',
].join(', ');
