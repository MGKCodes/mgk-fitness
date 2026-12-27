import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../core/brand.dart';
import '../../../design/design.dart';
import '../../tracking/presentation/today_opening.dart' show QuietAction;
import '../domain/walkthrough_script.dart';

/// The first screen a new install shows: the name, one promise, and the way
/// in.
///
/// **Run's order, in Lift's words and Lift's look** (ADR-0006): wordmark, then
/// the headline, then the line under it, then the action once the promise has
/// been read, each arriving after the last. Lift's own photograph,
/// `hero_onboarding`, the empty gym, drawn as the coach's door draws it, so
/// the room the lifter first meets is the room they meet the coach in.
///
/// **Shown once per install, and never to somebody upgrading from 2.0.0**;
/// that is the gate's to decide (`FirstRunGate`), not this screen's.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({
    super.key,
    required this.onGetStarted,
    this.onHaveAccount,
  });

  /// Into the app, with the walkthrough over it.
  final VoidCallback onGetStarted;

  /// To Lift's sign-in, and from there into the app, with no walkthrough: an
  /// account has its reason to be here already. **Null hides it**:
  /// a build with no server has no account to sign in to, and a button that
  /// cannot work is worse than none.
  final VoidCallback? onHaveAccount;

  @override
  Widget build(BuildContext context) {
    final haveAccount = onHaveAccount;
    return Scaffold(
      backgroundColor: AppColors.ground,
      body: PhotoGround(
        image: const AssetImage(
          'assets/images/backgrounds/hero_onboarding.webp',
        ),
        height: MediaQuery.sizeOf(context).height * 0.7,
        // Dark behind the wordmark, clearest in the middle of the room, and
        // gone by the words.
        scrim: const <ScrimStop>[(0, 0.6), (0.35, 0.4), (0.8, 0.92), (1, 1)],
        child: SafeArea(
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
                // Staggered for Run's reason: arriving in one frame reads as
                // a printed page rather than an app opening. `Entrance` plays
                // once and stands still under reduced motion.
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const Padding(
                      padding: EdgeInsets.only(bottom: AppSpacing.xxl),
                      child: Entrance(child: _Wordmark()),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Entrance(
                          index: 1,
                          offset: 18,
                          duration: AppMotion.slow,
                          child: Semantics(
                            header: true,
                            // Drawn smaller rather than broken across a line.
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                kWelcomeHeadline,
                                style: LiftType.hero(52),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Entrance(
                          index: 2,
                          duration: AppMotion.slow,
                          child: Text(
                            kWelcomeLine,
                            style: LiftType.text(
                              17,
                              color: AppColors.textBody,
                              height: 1.4,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xl),
                        // Last, and after a longer beat: the action lands once
                        // the promise has been read, not alongside it.
                        Entrance(
                          index: 4,
                          duration: AppMotion.slow,
                          child: SlabButton(
                            label: kWelcomeStart,
                            onPressed: onGetStarted,
                          ),
                        ),
                        if (haveAccount != null) ...<Widget>[
                          const SizedBox(height: AppSpacing.sm),
                          Entrance(
                            index: 5,
                            child: Center(
                              child: QuietAction(
                                label: kWelcomeHaveAccount,
                                onPressed: haveAccount,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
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

/// The app's name, as Run's welcome sets Run's: this is the one screen whose
/// question is "which app is this", so it carries the app's name rather than
/// the suite's. From [kAppName], so the wordmark and the launcher's label
/// cannot drift apart.
class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) => Text(
    kAppName.toUpperCase(),
    style: LiftType.text(20, weight: LiftType.heavy, spacing: 2),
  );
}
