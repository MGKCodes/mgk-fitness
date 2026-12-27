import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'lift_type.dart';

const BorderRadius _radius = BorderRadius.all(Radius.circular(14));

OutlineInputBorder _border(Color color) => OutlineInputBorder(
  borderRadius: _radius,
  borderSide: BorderSide(color: color),
);

/// The frame round something typed: an outline with squared corners, white
/// while it is being typed in, as the coach's field has.
InputDecoration liftField({
  String? hint,
  IconData? icon,
  int? hintLines = 1,
  EdgeInsetsGeometry padding = const EdgeInsets.symmetric(
    horizontal: AppSpacing.lg,
    vertical: 15,
  ),
}) => InputDecoration(
  hintText: hint,
  hintStyle: LiftType.text(16, color: AppColors.textLabel, height: 1.25),
  hintMaxLines: hintLines,
  prefixIcon: icon == null
      ? null
      : Icon(icon, size: 20, color: AppColors.textLabel),
  isDense: true,
  filled: false,
  contentPadding: padding,
  // Every border is named, or the theme's own would show.
  border: _border(AppColors.choiceEdge),
  enabledBorder: _border(AppColors.choiceEdge),
  focusedBorder: _border(AppColors.textPrimary),
);

/// What is typed in a [liftField].
TextStyle liftFieldText({FontWeight weight = LiftType.medium}) =>
    LiftType.text(16, weight: weight, height: 1.25);
