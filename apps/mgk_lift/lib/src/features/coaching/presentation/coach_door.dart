import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';

/// The Coach tab before there is a conversation on it: what the coach is, why
/// it is not open yet, and the one button that leads to it (decision 0013).
///
/// **It decides nothing.** The button runs the shell's gates, in the shell's
/// order: permission, the disclaimer, then the price. This only says which of
/// them the lifter is standing in front of.
///
/// The words are ones the app already says, on the sales screen, the consent
/// sheet and the walkthrough, so the tab cannot promise what those do not.
class CoachDoor extends StatelessWidget {
  const CoachDoor({super.key, required this.owned, required this.onOpen});

  /// Whether the lifter already has the coach, signed in and subscribed, and
  /// only has to agree to it. They are not told a price they have paid.
  final bool owned;

  /// Runs the gates.
  final VoidCallback onOpen;

  static const String title = 'A coach\non call';

  static const String what =
      'Ask about your training at any time. The coach reads your recent '
      'sessions before it answers.';

  /// Why it is shut, to somebody without a subscription.
  static const String price = 'Coaching is a subscription. Logging never is.';

  /// Why it is shut, to somebody who has one.
  static const String permission =
      'Some of what is sent is health information, so it only goes if you '
      'agree.';

  static const String buyLabel = 'Start coaching';
  static const String askLabel = 'Ask your coach';

  @override
  Widget build(BuildContext context) {
    return PhotoGround(
      // The photograph the coach's sheet stands on, so the two read as one
      // place.
      image: const AssetImage('assets/images/backgrounds/hero_onboarding.webp'),
      height: MediaQuery.sizeOf(context).height * 0.7,
      scrim: const <ScrimStop>[(0, 0.35), (0.4, 0.45), (0.8, 0.92), (1, 1)],
      child: SafeArea(
        // Low on the screen, where the thumb and the button are, and
        // scrolling when large text makes it taller than that.
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: _padding,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (box.maxHeight - _padding.vertical).clamp(
                  0.0,
                  double.infinity,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const CoachBadge(size: 44),
                  const SizedBox(height: AppSpacing.md),
                  Semantics(
                    header: true,
                    label: title.replaceAll('\n', ' '),
                    excludeSemantics: true,
                    // Drawn smaller rather than broken across a line, as a
                    // leading figure is.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        title.toUpperCase(),
                        style: LiftType.hero(58),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    what,
                    style: LiftType.text(
                      17,
                      color: AppColors.textBody,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    owned ? permission : price,
                    style: LiftType.text(
                      15,
                      weight: LiftType.medium,
                      color: AppColors.textSoft,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  SlabButton(
                    label: owned ? askLabel : buyLabel,
                    onPressed: onOpen,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const EdgeInsets _padding = EdgeInsets.fromLTRB(
    AppSpacing.screen,
    AppSpacing.lg,
    AppSpacing.screen,
    AppSpacing.lg,
  );
}
