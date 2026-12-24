import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';

/// Previous, next, *Log set*, Done: above the keyboard, while a number is
/// being typed.
///
/// **The iOS number pad has no return key**, and Flutter does not put a field
/// away when you tap elsewhere on a phone. With neither, the only way to close
/// the keyboard was to leave the screen. This is the third way out, and the
/// fast path through a set: type the weight, next, type the reps, log it.
class SessionKeyboardBar extends StatelessWidget {
  const SessionKeyboardBar({
    super.key,
    required this.onPrevious,
    required this.onNext,
    required this.onLogSet,
    required this.onDone,
  });

  final VoidCallback onPrevious;
  final VoidCallback onNext;

  /// Null for a set that is logged already.
  final VoidCallback? onLogSet;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    // Part of the field's own tap region. Without it, pressing the bar counted
    // as a tap outside the field: the field let go on the pointer-down, the
    // bar, shown only while a field has focus, was gone before the tap
    // landed, and nothing on it could ever be pressed.
    return TextFieldTapRegion(
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.hairline)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: Row(
            children: <Widget>[
              AppIconButton(
                icon: Icons.keyboard_arrow_up,
                onPressed: onPrevious,
                tooltip: 'Previous field',
                color: AppColors.textLabel,
              ),
              AppIconButton(
                icon: Icons.keyboard_arrow_down,
                onPressed: onNext,
                tooltip: 'Next field',
                color: AppColors.textLabel,
              ),
              // Scaled down rather than overflowing, at a large text size on
              // a narrow phone.
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Row(
                    children: <Widget>[
                      if (onLogSet != null)
                        AppTextButton(
                          label: 'Log set',
                          onPressed: onLogSet,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.textPrimary,
                          ),
                        ),
                      AppTextButton(
                        label: 'Done',
                        onPressed: onDone,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.textLabel,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A session with no lifts in it.
class EmptySession extends StatelessWidget {
  const EmptySession({
    super.key,
    required this.editing,
    required this.onAdd,
    required this.onOpenLibrary,
    required this.onDiscard,
  });

  final bool editing;
  final VoidCallback onAdd;

  /// Fills the session from one of the lifter's saved workouts. **Null when
  /// there is no library**: a build with no on-device database.
  final VoidCallback? onOpenLibrary;

  /// Discard has to be reachable **here too**: Finish is disabled with nothing
  /// logged, and backing out leaves the session open.
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.screen),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            editing ? 'Nothing left in this session' : 'The clock is running',
            style: LiftType.text(24, weight: LiftType.heavy, height: 1.2),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            editing
                ? 'Add a movement, or go back and delete the session.'
                : 'Add the first movement when you get to it.',
            style: LiftType.text(16, color: AppColors.textQuiet, height: 1.35),
          ),
          const SizedBox(height: AppSpacing.xl),
          SlabButton(label: 'Add exercise', onPressed: onAdd),
          if (onOpenLibrary != null && !editing) ...<Widget>[
            const SizedBox(height: 10),
            SlabButton(
              label: 'Your workouts',
              onPressed: onOpenLibrary,
              filled: false,
            ),
          ],
          if (!editing) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Center(
              child: AppTextButton(
                label: 'Discard session',
                onPressed: onDiscard,
                style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
