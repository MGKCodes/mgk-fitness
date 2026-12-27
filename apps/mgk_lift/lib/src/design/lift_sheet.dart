import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// A sheet over a screen, on the same plain ground as the screen itself.
///
/// It stands above the keyboard and clear of the strip the phone keeps at its
/// foot. [maxHeightFactor] is of the whole screen.
Future<T?> showLiftSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double maxHeightFactor = 0.9,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  elevation: 0,
  sheetAnimationStyle: const AnimationStyle(
    duration: AppMotion.slow,
    curve: AppMotion.gentle,
    reverseDuration: AppMotion.base,
    reverseCurve: AppMotion.exit,
  ),
  builder: (context) {
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: media.size.height * maxHeightFactor,
        ),
        child: Material(
          color: AppColors.ground,
          clipBehavior: Clip.antiAlias,
          shape: const RoundedRectangleBorder(
            side: BorderSide(color: AppColors.choiceEdge),
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(AppRadius.sheet),
            ),
          ),
          child: SafeArea(top: false, child: builder(context)),
        ),
      ),
    );
  },
);
