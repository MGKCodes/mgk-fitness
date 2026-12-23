import 'package:flutter/material.dart';

import '../motion/press_scale.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_type.dart';
import 'shrink_to_fit.dart';

/// How loud a [PillButton] is.
enum PillButtonKind {
  /// White with dark text. The one to press: at most one to a screen.
  filled(AppColors.textPrimary, AppColors.onPrimary),

  /// Dark with white text. The other answer beside a filled one.
  quiet(AppColors.surface, AppColors.textPrimary),

  /// [quiet], one step lighter, where there is a photograph behind it.
  quietOnPhoto(AppColors.elevated, AppColors.textPrimary);

  const PillButtonKind(this.fill, this.ink);

  final Color fill;
  final Color ink;
}

/// How tall a [PillButton] is. The label grows a taller button if it needs to.
enum PillButtonSize {
  /// A pair of answers inside a screen.
  compact(52),

  /// The screen's main action.
  standard(56),

  /// Pressed mid-run, by somebody moving and not looking for long.
  live(64);

  const PillButtonSize(this.height);

  final double height;
}

/// The button of direction F: a full pill with the label in the middle.
///
/// Fills the width it is given. For a pair, put each in an `Expanded`.
///
/// A label too wide for one line is drawn smaller, though never under
/// [AppType.floor]. Past that it takes a second line, broken between words. A
/// word is never broken: `Resume` came out as `Resum` over `e` in half of a 320
/// point phone at large text.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = PillButtonKind.filled,
    this.size = PillButtonSize.standard,
    this.icon,
    this.busy = false,
  });

  final String label;

  /// Null draws it disabled.
  final VoidCallback? onPressed;

  final PillButtonKind kind;
  final PillButtonSize size;

  /// Drawn before the label, for a button that has to be told from the one
  /// beside it at a glance. The label still says what it does, so a screen
  /// reader is not told about the icon.
  final IconData? icon;

  /// Swaps the label for a spinner and ignores presses. A screen reader is
  /// told, as it happens, that the button is working. A screen showing one
  /// never settles, so tests on it pump a duration.
  final bool busy;

  static const double _textSize = 17;

  /// The label, with the icon in front of it when there is one.
  Widget _words() {
    final Widget text = Text(
      label,
      textAlign: TextAlign.center,
      style: AppType.text(_textSize, weight: FontWeight.w600, color: kind.ink),
    );
    if (icon == null) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 24, color: kind.ink),
        const SizedBox(width: AppSpacing.sm),
        Flexible(child: text),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool enabled = !busy && onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      value: busy ? 'Working' : null,
      liveRegion: busy,
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      child: PressScale(
        enabled: enabled,
        onTap: onPressed,
        focusRadius: AppRadius.pillAll,
        child: Opacity(
          opacity: enabled || busy ? 1 : AppOpacity.disabled,
          child: Container(
            constraints: BoxConstraints(
              minHeight: size.height,
              minWidth: double.infinity,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: kind.fill,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: busy
                  ? SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: kind.ink,
                      ),
                    )
                  : ShrinkToFit(
                      keep: ShrinkKeep.line,
                      minScale:
                          AppType.floor /
                          MediaQuery.textScalerOf(context).scale(_textSize),
                      child: _words(),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
