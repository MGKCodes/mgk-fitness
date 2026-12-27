import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'lift_field.dart';
import 'lift_type.dart';
import 'slab_button.dart';

/// Lift's look for the widgets both apps share: the steps of signing in, the
/// sales screen, the two ways to delete an account.
///
/// Those are drawn and worded in `mgk_ui`, once, for both apps. They take
/// their type, their buttons and their fields from the theme, so Lift hands
/// them its own here and leaves their words and their order alone. What they
/// spell out for themselves stays as it is.
class LiftTheme extends StatelessWidget {
  const LiftTheme({super.key, this.compact = false, required this.child});

  /// The buttons a step shorter, for a page that has to fit one screen.
  final bool compact;

  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: _on(Theme.of(context), compact: compact),
    child: child,
  );

  static ThemeData _on(ThemeData base, {required bool compact}) {
    final field = liftField();
    final button = LiftType.text(
      16,
      weight: LiftType.heavy,
      spacing: 0.2,
      height: 1.2,
    );
    const shape = RoundedRectangleBorder(borderRadius: SlabButton.radius);
    final least = Size(
      0,
      compact ? SlabButton.compactHeight : SlabButton.height,
    );
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.ground,
      textTheme: base.textTheme.copyWith(
        headlineMedium: LiftType.text(28, weight: LiftType.heavy),
        headlineSmall: LiftType.text(24, weight: LiftType.heavy, spacing: -0.5),
        titleLarge: LiftType.text(22, weight: LiftType.heavy, spacing: -0.4),
        titleMedium: LiftType.text(
          17,
          spacing: 0,
          weight: LiftType.bold,
          height: 1.25,
        ),
        titleSmall: LiftType.text(
          14,
          spacing: 0,
          weight: LiftType.bold,
          height: 1.25,
        ),
        bodyLarge: LiftType.text(16, spacing: 0, height: 1.35),
        bodyMedium: LiftType.text(15, spacing: 0, height: 1.4),
        bodySmall: LiftType.text(LiftType.floor, spacing: 0, height: 1.35),
        labelSmall: LiftType.text(LiftType.floor, spacing: 0, height: 1.2),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: false,
        isDense: true,
        contentPadding: field.contentPadding,
        labelStyle: LiftType.text(16, color: AppColors.textLabel),
        floatingLabelStyle: LiftType.text(16, color: AppColors.textSoft),
        hintStyle: field.hintStyle,
        suffixIconColor: AppColors.textLabel,
        border: field.border,
        enabledBorder: field.enabledBorder,
        disabledBorder: field.enabledBorder,
        focusedBorder: field.focusedBorder,
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.textPrimary,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.textPrimary,
          foregroundColor: AppColors.onPrimary,
          disabledBackgroundColor: AppColors.elevated,
          disabledForegroundColor: AppColors.textLabel,
          minimumSize: least,
          shape: shape,
          textStyle: button,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          disabledForegroundColor: AppColors.textLabel,
          side: const BorderSide(color: AppColors.choiceEdge),
          minimumSize: least,
          shape: shape,
          textStyle: button,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.textSoft,
          textStyle: LiftType.text(15, weight: LiftType.semi),
        ),
      ),
    );
  }
}
