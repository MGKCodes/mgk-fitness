import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../tracking/domain/workout_library.dart';
import '../domain/week_of_workouts.dart';

/// The week, a day at a time: which saved workout each day is, or rest.
///
/// **This is the plan's editor, and it holds no movements.** What is in a day
/// is what is in the workout, and that is edited where workouts are. All this
/// screen decides is which workout falls on which day, which is the one thing
/// a plan knows that a workout does not.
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

class _WeekEditorScreenState extends State<WeekEditorScreen> {
  late final Map<int, DayChoice> _week = <int, DayChoice>{...widget.initial};

  /// Everything a day can be: the plan's own days first, as they are what is
  /// there now, then every saved workout.
  late final List<DayChoice> _choices = <DayChoice>[
    ...<DayChoice>{
      for (final c in widget.initial.values)
        if (c.workout == null) c,
    },
    for (final w in widget.saved) DayChoice.workout(w),
  ];

  static const List<String> _names = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  bool get _changed {
    if (_week.length != widget.initial.length) return true;
    for (final e in _week.entries) {
      if (widget.initial[e.key] != e.value) return true;
    }
    return false;
  }

  void _set(int weekday, DayChoice? choice) => setState(() {
    if (choice == null) {
      _week.remove(weekday);
    } else {
      _week[weekday] = choice;
    }
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = _week.length;
    return Scaffold(
      backgroundColor: AppColors.bg,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        flexibleSpace: const GlassSurface.bar(child: SizedBox.expand()),
        leading: AppIconButton(
          icon: backIcon(context),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Your week'),
      ),
      body: PhotoBackdrop(
        image: 'assets/images/backgrounds/hero_home.webp',
        scrim: ScrimStrength.quiet,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  ),
                  children: <Widget>[
                    Text(
                      _choices.isEmpty
                          ? 'You have no saved workouts yet. Save one from '
                                'Track, then come back and put it on a day.'
                          : 'Pick the workout for each day you train. What is '
                                'in a workout is changed in the workout itself.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    for (var d = DateTime.monday; d <= DateTime.sunday; d++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: _DayRow(
                          name: _names[d - 1],
                          chosen: _week[d],
                          choices: _choices,
                          onChoose: (c) => _set(d, c),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.lg,
                ),
                child: PrimaryButton(
                  label: switch (days) {
                    0 => 'Pick at least one day',
                    1 => 'Save 1 day a week',
                    _ => 'Save $days days a week',
                  },
                  onPressed: days == 0 || !_changed
                      ? null
                      : () => Navigator.of(
                          context,
                        ).pop(Map<int, DayChoice>.of(_week)),
                ),
              ),
            ],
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
    required this.name,
    required this.chosen,
    required this.choices,
    required this.onChoose,
  });

  final String name;
  final DayChoice? chosen;
  final List<DayChoice> choices;
  final ValueChanged<DayChoice?> onChoose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final picked = chosen;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: Text(name, style: theme.textTheme.titleMedium)),
              Text(
                picked == null
                    ? 'Rest'
                    : picked.movementCount == 1
                    ? '1 movement'
                    : '${picked.movementCount} movements',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: <Widget>[
              _Choice(
                label: 'Rest',
                selected: picked == null,
                onTap: () => onChoose(null),
              ),
              for (final c in choices)
                _Choice(
                  label: c.label,
                  selected: picked == c,
                  onTap: () => onChoose(c),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The exercise picker's filter chip, on a card instead of a sheet.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: PressScale(
        haptic: false,
        onTap: onTap,
        // 44 to tap around a 34 chip, the same rule as the small pill.
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: AnimatedContainer(
            duration: AppMotion.fast,
            constraints: const BoxConstraints(minHeight: 34),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            decoration: BoxDecoration(
              color: selected ? AppColors.primary : AppColors.bg,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: selected
                      ? AppColors.onPrimary
                      : AppColors.textSecondary,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
