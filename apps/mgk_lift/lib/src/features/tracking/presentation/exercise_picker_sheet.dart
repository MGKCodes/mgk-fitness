import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../data/exercise_lookup.dart';
import '../domain/exercise.dart';
import 'exercise_thumb.dart';
import 'today_words.dart';

/// Picks the movements to add — **several at once, recent first**.
///
/// This replaced a bare text field. A text field is not wrong — a lifter must
/// always be able to type "smith machine incline press, feet up" — but making it
/// the *only* way wasted the 266-movement library and its form images, and made
/// every session start with spelling.
///
/// Three changes from the first version, each from the 2026-09-28 audit:
///
/// * **Many at a time.** Building a six-movement session meant opening this six
///   times. Tap to select; the button at the foot adds them all, in the order
///   they were tapped.
/// * **What you actually do, first.** The catalogue opened at "Ab Rollout On
///   Knees With Barbell". The movements this lifter has worked lead the list.
/// * **No keyboard until it is asked for.** Search took focus on open, the
///   keyboard rose, and the sheet — 85% of the screen plus the keyboard — grew
///   under the status bar with its handle and title behind it. Seen on the
///   emulator. The sheet now sits inside the safe area and sizes around the
///   keyboard when search is tapped.
///
/// And from the redesign (11): chips for muscle group and equipment, with
/// search or without, because "something for triceps with a cable" is how a
/// lifter standing at a free station actually thinks.
class ExercisePickerSheet extends StatefulWidget {
  const ExercisePickerSheet({
    super.key,
    required this.lookup,
    this.recent = const <String>[],
    this.room,
    this.replacing,
  });

  final ExerciseLookup lookup;

  /// The movement being swapped out, when this picks its replacement rather
  /// than adding to the session. One tap chooses and closes: a replacement is
  /// one movement, and a confirm button under a single choice is a second tap
  /// that asks nothing.
  final String? replacing;

  /// Names this lifter has worked, most recent first. See
  /// `PreviousPerformance.recentNames`.
  final List<String> recent;

  /// How many more movements the caller can take, or null for no limit. At the
  /// limit, a further tap says so instead of selecting.
  final int? room;

  /// Returns the chosen names in the order they were chosen, or null if the
  /// sheet was dismissed without adding anything.
  static Future<List<String>?> show(
    BuildContext context, {
    required ExerciseLookup lookup,
    List<String> recent = const <String>[],
    int? room,
    String? replacing,
  }) {
    return showLiftSheet<List<String>>(
      context: context,
      maxHeightFactor: 0.94,
      // Its own messenger, so "room for 2 more" shows in the sheet rather
      // than behind it. The sheet already sits above the keyboard, so the
      // scaffold must not make room for it a second time.
      builder: (_) => ScaffoldMessenger(
        child: Scaffold(
          backgroundColor: AppColors.ground,
          resizeToAvoidBottomInset: false,
          body: ExercisePickerSheet(
            lookup: lookup,
            recent: recent,
            room: room,
            replacing: replacing,
          ),
        ),
      ),
    );
  }

  @override
  State<ExercisePickerSheet> createState() => _ExercisePickerSheetState();
}

class _ExercisePickerSheetState extends State<ExercisePickerSheet> {
  final TextEditingController _query = TextEditingController();
  late List<Exercise> _results = widget.lookup.search('');
  String? _muscleGroup;
  String? _equipment;

  /// Chosen names, in the order they were tapped — the order they are added.
  final List<String> _chosen = <String>[];

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) => setState(_refresh);

  void _refresh() {
    _results = widget.lookup.search(
      _query.text,
      muscleGroup: _muscleGroup,
      equipment: _equipment,
    );
  }

  /// The chip already on clears it: one tap in, one tap out.
  void _pickMuscleGroup(String group) => setState(() {
    _muscleGroup = _muscleGroup == group ? null : group;
    _refresh();
  });

  void _pickEquipment(String kind) => setState(() {
    _equipment = _equipment == kind ? null : kind;
    _refresh();
  });

  /// True when what they typed is not already a catalogue name — the only case
  /// where offering "add your own" is useful rather than noise.
  bool get _canAddCustom {
    final typed = _query.text.trim();
    return typed.isNotEmpty && widget.lookup.find(typed) == null;
  }

  void _toggle(String name) {
    if (widget.replacing != null) {
      // Choosing the movement already there is not a swap; closing says so.
      Navigator.of(context).pop(<String>[name]);
      return;
    }
    setState(() {
      if (_chosen.remove(name)) return;
      final room = widget.room;
      if (room != null && _chosen.length >= room) {
        if (ScaffoldMessenger.maybeOf(context) != null) {
          AppToast.show(
            context,
            room == 0
                ? 'This session is full.'
                : 'This session has room for $room more.',
          );
        }
        return;
      }
      _chosen.add(name);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Recent is for the open list. Once anything narrows it, what is shown is
    // what was asked for.
    final searching =
        _query.text.trim().isNotEmpty ||
        _muscleGroup != null ||
        _equipment != null;
    // A recent movement may be one the lifter typed, with no catalogue entry
    // and so no image: the same first-class case the session card handles.
    final recent = <(String, Exercise?)>[
      for (final name in widget.recent) (name, widget.lookup.find(name)),
    ];
    final replacing = widget.replacing;

    Widget row(String name, Exercise? catalogue) => _ExerciseRow(
      name: name,
      catalogue: catalogue,
      chosen: _chosen.contains(name),
      onTap: () => _toggle(name),
    );

    // The sheet puts this above the keyboard and inside the safe area; it
    // fills whatever that leaves, up to its ceiling.
    return LayoutBuilder(
      builder: (context, constraints) {
        // The title and the filters stay put while the list runs under them,
        // where there is height for both. With a keyboard up on a small phone
        // there is not, and only the search field stays.
        final roomy =
            constraints.maxHeight >=
            MediaQuery.textScalerOf(context).scale(480);
        Widget head(Widget child) {
          final onGround = ColoredBox(color: AppColors.ground, child: child);
          return roomy
              ? PinnedHeaderSliver(child: onGround)
              : SliverToBoxAdapter(child: onGround);
        }

        return SizedBox(
          height: constraints.maxHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: CustomScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: <Widget>[
                    head(
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screen,
                          AppSpacing.md,
                          AppSpacing.screen,
                          AppSpacing.sm,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            const SheetHandle(),
                            Semantics(
                              header: true,
                              child: CapLabel(
                                replacing == null
                                    ? 'Add lifts'
                                    : 'Replace $replacing',
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    PinnedHeaderSliver(
                      // Named, so the keyboard coming up, which changes what
                      // is either side of it, does not take its focus.
                      key: const ValueKey<String>('search'),
                      child: ColoredBox(
                        color: AppColors.ground,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.screen,
                            AppSpacing.xs,
                            AppSpacing.screen,
                            AppSpacing.sm,
                          ),
                          child: TextField(
                            controller: _query,
                            textCapitalization: TextCapitalization.sentences,
                            onChanged: _onQueryChanged,
                            onTapOutside: (_) =>
                                FocusManager.instance.primaryFocus?.unfocus(),
                            style: liftFieldText(),
                            cursorColor: AppColors.textPrimary,
                            decoration: liftField(
                              icon: Icons.search,
                              hint: 'Search lifts, muscles, equipment',
                            ),
                          ),
                        ),
                      ),
                    ),
                    head(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          _ChipRow(
                            label: 'Muscle group',
                            options: ExerciseLookup.muscleGroups,
                            selected: _muscleGroup,
                            onTap: _pickMuscleGroup,
                          ),
                          _ChipRow(
                            label: 'Equipment',
                            options: ExerciseLookup.equipment,
                            selected: _equipment,
                            onTap: _pickEquipment,
                          ),
                          if (_canAddCustom)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.screen,
                              ),
                              child: _CustomRow(
                                name: _query.text.trim(),
                                chosen: _chosen.contains(_query.text.trim()),
                                onTap: () => _toggle(_query.text.trim()),
                              ),
                            ),
                        ],
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screen,
                        AppSpacing.md,
                        AppSpacing.screen,
                        AppSpacing.lg,
                      ),
                      sliver: SliverList.list(
                        children: <Widget>[
                          if (!searching && recent.isNotEmpty) ...<Widget>[
                            const CapLabel('Recent'),
                            const SizedBox(height: AppSpacing.sm),
                            for (final (name, catalogue) in recent)
                              row(name, catalogue),
                            const _Rule(),
                            const SizedBox(height: AppSpacing.xl),
                            const CapLabel('All lifts'),
                            const SizedBox(height: AppSpacing.sm),
                          ],
                          if (_results.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.lg,
                              ),
                              child: Text(
                                _query.text.trim().isEmpty
                                    ? 'Nothing here with both of those.'
                                    : 'Nothing matches that.\nAdd it as your '
                                          'own lift.',
                                style: LiftType.text(
                                  16,
                                  color: AppColors.textSoft,
                                  height: 1.4,
                                ),
                              ),
                            )
                          else ...<Widget>[
                            for (final e in _results) row(e.name, e),
                            const _Rule(),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // The one action, at the thumb's end of the sheet. It names the
              // count, so what is about to happen is on the button. Not when
              // replacing, where the tap on a row is the choice.
              if (replacing == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    AppSpacing.sm,
                    AppSpacing.screen,
                    AppSpacing.md,
                  ),
                  child: SlabButton(
                    label: switch (_chosen.length) {
                      0 => 'Choose lifts',
                      1 => 'Add 1 lift',
                      final n => 'Add $n lifts',
                    },
                    onPressed: _chosen.isEmpty
                        ? null
                        : () => Navigator.of(
                            context,
                          ).pop(List<String>.of(_chosen)),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) =>
      const SizedBox(height: 1, child: ColoredBox(color: AppColors.hairline));
}

/// One lift to choose, between hairlines, with its drawing.
class _ExerciseRow extends StatelessWidget {
  const _ExerciseRow({
    required this.name,
    required this.catalogue,
    required this.chosen,
    required this.onTap,
  });

  final String name;
  final Exercise? catalogue;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final about = aboutLift(catalogue);
    return Semantics(
      container: true,
      button: true,
      selected: chosen,
      label: '$name, $about',
      onTap: onTap,
      excludeSemantics: true,
      child: PressScale(
        // A list scrolled as often as it is tapped: the settle, not the tick,
        // so a drag does not stutter across the screen.
        haptic: false,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          decoration: const BoxDecoration(
            // Clear, not absent: the whole row takes the press.
            color: Colors.transparent,
            border: Border(top: BorderSide(color: AppColors.hairline)),
          ),
          child: Row(
            children: <Widget>[
              ExerciseThumb(asset: catalogue?.startImage, size: 44),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      name,
                      style: LiftType.text(
                        16,
                        weight: LiftType.semi,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      about,
                      style: LiftType.text(
                        14,
                        color: AppColors.textLabel,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AnimatedSwitcher(
                duration: AppMotion.fast,
                child: Icon(
                  chosen ? Icons.check_circle : Icons.add_circle_outline,
                  key: ValueKey<bool>(chosen),
                  size: 24,
                  color: chosen ? AppColors.textPrimary : AppColors.textLabel,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The escape hatch: whatever they typed, added as-is.
class _CustomRow extends StatelessWidget {
  const _CustomRow({
    required this.name,
    required this.chosen,
    required this.onTap,
  });

  final String name;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final words = 'Add "$name" as your own';
    return Semantics(
      container: true,
      button: true,
      selected: chosen,
      label: words,
      onTap: onTap,
      excludeSemantics: true,
      child: PressScale(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          color: Colors.transparent,
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  words,
                  style: LiftType.text(16, weight: LiftType.semi, height: 1.25),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(
                chosen ? Icons.check_circle : Icons.add_circle_outline,
                size: 24,
                color: chosen ? AppColors.textPrimary : AppColors.textLabel,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One filter's tags, in a row that scrolls sideways. At most one is on.
class _ChipRow extends StatelessWidget {
  const _ChipRow({
    required this.label,
    required this.options,
    required this.selected,
    required this.onTap,
  });

  /// For a screen reader: what the row filters by.
  final String label;
  final List<String> options;
  final String? selected;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: label,
      // Built whole rather than lazily: fifteen tags at most, and a lazy row
      // leaves the ones past the edge out of the tree until scrolled.
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
        child: Row(
          children: <Widget>[
            for (final (i, option) in options.indexed) ...<Widget>[
              if (i > 0) const SizedBox(width: AppSpacing.sm),
              _FilterTag(
                label: option,
                selected: option == selected,
                onTap: () => onTap(option),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// An outlined tag, filled white while it is on.
class _FilterTag extends StatelessWidget {
  const _FilterTag({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: PressScale(
        haptic: false,
        onTap: onTap,
        // 46 to tap around a 36 tag.
        child: Container(
          color: Colors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: AnimatedContainer(
            duration: AppMotion.fast,
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.textPrimary
                  : AppColors.textPrimary.withValues(alpha: 0),
              border: Border.all(
                color: selected ? AppColors.textPrimary : AppColors.choiceEdge,
              ),
              borderRadius: SlabTag.radius,
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label,
                maxLines: 1,
                style: LiftType.text(
                  14,
                  weight: selected ? LiftType.bold : LiftType.medium,
                  color: selected ? AppColors.onPrimary : AppColors.textSoft,
                  height: 1.2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
