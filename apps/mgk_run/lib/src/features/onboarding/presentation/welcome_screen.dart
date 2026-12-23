import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../core/brand.dart';
import '../../auth/presentation/photo_page.dart';

/// The first screen anybody sees: the night road, the promise as one thin line
/// of type, and two ways on.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({
    super.key,
    required this.onGetStarted,
    required this.onHaveAccount,
  });

  final VoidCallback onGetStarted;
  final VoidCallback onHaveAccount;

  @override
  Widget build(BuildContext context) => PhotoPage(
    photo: PhotoGround(
      image: const AssetImage('assets/images/backgrounds/summary.jpg'),
      ground: AppColors.groundPhoto,
      // Closer than Today and the sign-in show it, because here the picture is
      // the subject. The runner stands clear of the wordmark and the promise.
      height: MediaQuery.sizeOf(context).height * 0.7,
      zoom: 1.3,
      alignment: const Alignment(-0.55, 0.36),
      scrim: const <ScrimStop>[
        (0, 0.55),
        (0.2, 0.3),
        (0.32, 0),
        (0.62, 0.1),
        (0.84, 0.86),
        (1, 1),
      ],
    ),
    bar: const Padding(
      padding: EdgeInsets.symmetric(horizontal: AppSpacing.screen),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Entrance(child: _Wordmark()),
      ),
    ),
    // Staggered, so the eye is walked down it in the order the copy was
    // written to be read. `Entrance` plays once and is still under reduced
    // motion, so this costs nothing in accessibility.
    children: <Widget>[
      Entrance(
        index: 1,
        offset: 18,
        duration: AppMotion.slow,
        child: _Promise(
          // On its side a phone has no height for two lines this size.
          MediaQuery.sizeOf(context).height < 480
              ? 'Every run, coached.'
              : 'Every run,\ncoached.',
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      Entrance(
        index: 2,
        duration: AppMotion.slow,
        child: Text(
          // Not "a coach in your ear": that is in-run audio, which ADR-0006
          // defers. It was the second thing the app promised, on the first
          // screen, and it is the one thing here it cannot do.
          'Your runs tracked, your history kept, '
          'and a plan whenever you want one.',
          style: AppType.text(17, color: AppColors.textSoft, line: 25),
        ),
      ),
      const SizedBox(height: AppSpacing.screen),
      // Last, and after a longer beat: the action should land once the promise
      // has been read, not compete with it.
      Entrance(
        index: 4,
        duration: AppMotion.slow,
        child: PillButton(label: 'Get started', onPressed: onGetStarted),
      ),
      const SizedBox(height: 10),
      Entrance(
        index: 5,
        child: PillButton(
          label: 'I already have an account',
          kind: PillButtonKind.quietOnPhoto,
          onPressed: onHaveAccount,
        ),
      ),
    ],
  );
}

/// Words set as the thin figure that leads the other screens.
///
/// `ThinNumeral` is one line and shrinks each line on its own, so two of them
/// would come out at two sizes. Like it, this does not grow with the phone's
/// text size, being the largest thing on the screen already, and shrinks to a
/// narrow one.
class _Promise extends StatelessWidget {
  const _Promise(this.words);

  final String words;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Align(
      alignment: Alignment.centerLeft,
      child: Transform.translate(
        // The blank a thin letter has on its left at this size.
        offset: const Offset(-4, 0),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            words,
            textScaler: TextScaler.noScaling,
            style: AppType.text(
              68,
              weight: FontWeight.w100,
              tracking: -3,
              line: 70,
            ),
          ),
        ),
      ),
    ),
  );
}

/// The wordmark.
///
/// The app's own front door, so it carries the app's name rather than the
/// platform's: this is the one screen where "which app is this" is the
/// question being answered.
///
/// It arrives from [kAppName] rather than a literal so the wordmark,
/// `CFBundleDisplayName` and `android:label` cannot drift apart
/// (`docs/naming.md`).
class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) => Text(
    kAppName.toUpperCase(),
    style: AppType.text(20, weight: FontWeight.w800, tracking: 2),
  );
}
