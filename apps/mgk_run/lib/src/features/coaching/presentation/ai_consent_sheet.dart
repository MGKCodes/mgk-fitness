import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../legal/domain/disclaimer_store.dart';
import '../../legal/presentation/medical_disclaimer_screen.dart';
import '../../legal/presentation/privacy_policy_screen.dart';
import '../domain/ai_consent.dart';

/// Where the runner is asked whether their training may go to the AI provider.
///
/// **Before anything is sent, and before the price.** Every way into the coach
/// comes through here first: the Coach tab's *Continue*, every "ask the coach",
/// and "Build a plan". It sits after the account, because the answer is kept on
/// one, and before the paywall, so nobody pays for a coach and then declines to
/// let it see their training.
///
/// This is version 2 of the question ([kAiConsentVersion]). What it says is the
/// privacy policy's "What your yes covers", cut to what a runner needs in order
/// to decide: **change the two together.** It names the gateway and not the
/// model vendor, because the model is chosen on the server and can change
/// without a build.
///
/// Both answers are on screen as it opens, the same size, whatever the phone
/// and the text. Only the words scroll.
class AiConsentSheet extends StatelessWidget {
  const AiConsentSheet({super.key, this.isAskedAgain = false});

  /// Whether they agreed to an earlier version, and are owed the reason for
  /// being asked twice.
  final bool isAskedAgain;

  static const String title = 'Before your coach answers';

  static const String askedAgain =
      'Your coach now sends more than when you agreed, so we are asking again.';

  static const String intro =
      'Your coach is an AI model. If you agree, Run sends your training to '
      'OpenRouter, a service that passes it to the AI provider that writes the '
      'reply. Some of it is health information.';

  static const String sentHeading = 'What is sent';
  static const List<String> sent = <String>[
    'Your runs: distances, times, paces, splits and how hard they felt',
    'Your goal, your plan and past plans, and injury notes if you gave any',
    'Your messages, and what the coach remembers from them',
  ];

  static const String whenHeading = 'When';
  static const List<String> when = <String>[
    'When you ask. It can look up older runs to answer you.',
    'Without you asking, to write your plan’s next week, a review of each '
        'run, a line on Today and Plan, and a weekly check-in.',
  ];

  static const String neverSentHeading = 'Never sent';
  static const List<String> neverSent = <String>[
    'Your name, email, account ID, GPS routes, heart rate, calories, run notes '
        'or photo. A message goes as you wrote it.',
  ];

  static const String control =
      'We ask for providers that do not keep or train on what we send. That is '
      'a control we apply, not a promise we can make for them.';

  static const String withdraw =
      'You can take this back in Settings › Privacy & legal. That also deletes '
      'what the coach wrote on your screens.';

  static const String policyLabel = 'Read the privacy policy';
  static const String agreeLabel = 'Agree';
  static const String notNowLabel = 'Not now';

  /// Shows the sheet. True only for "Agree"; "Not now", a back gesture and a
  /// tap on the scrim are all a no, and none of them writes anything.
  static Future<bool> show(
    BuildContext context, {
    bool isAskedAgain = false,
  }) async =>
      await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => AiConsentSheet(isAskedAgain: isAskedAgain),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);
    // On a phone on its side the answers would leave the words no room, so
    // they stand beside them (as in `StatementDialog`).
    final bool beside = screen.height < 480 && screen.width >= 560;
    final Widget words = _words(context, beside: beside);
    final Widget answers = _answers(context, beside: beside);

    // Solid, like the gate and the conversation: behind a sheet is a scrim.
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: screen.height * 0.9),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Padding(
                padding: EdgeInsets.only(top: AppSpacing.md),
                child: SheetHandle(),
              ),
              if (beside)
                Flexible(
                  child: Row(
                    children: <Widget>[
                      Expanded(flex: 3, child: words),
                      Expanded(flex: 2, child: answers),
                    ],
                  ),
                )
              else ...<Widget>[Flexible(child: words), answers],
            ],
          ),
        ),
      ),
    );
  }

  /// Scrolls, because the buttons must never be what gets cut off on a small
  /// phone with large text. And says so: at 320pt "Never sent" and the
  /// retention line are below the edge, and without the fade nothing suggests
  /// it (board C8), on the one sheet whose job is to be read before it is
  /// answered.
  Widget _words(BuildContext context, {required bool beside}) {
    final TextStyle body = AppType.text(
      16,
      color: AppColors.textBody,
      line: 24,
    );
    return ScrollEdgeFade(
      color: AppColors.bg,
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: AppSpacing.screen,
          right: beside ? AppSpacing.md : AppSpacing.screen,
          bottom: beside ? AppSpacing.lg : 0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Semantics(
              container: true,
              header: true,
              child: Text(
                title,
                // Already the largest thing here, so it stops growing first.
                textScaler: MediaQuery.textScalerOf(
                  context,
                ).clamp(maxScaleFactor: 1.5),
                style: AppType.text(
                  24,
                  weight: FontWeight.w600,
                  tracking: -0.4,
                  line: 30,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            if (isAskedAgain) ...<Widget>[
              Text(
                askedAgain,
                style: AppType.text(16, weight: FontWeight.w600, line: 24),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            Text(intro, style: body),
            const SizedBox(height: AppSpacing.lg),
            for (final (String heading, List<String> points)
                in const <(String, List<String>)>[
                  (sentHeading, sent),
                  (whenHeading, when),
                  (neverSentHeading, neverSent),
                ]) ...<Widget>[
              Semantics(
                container: true,
                header: true,
                child: Text(heading, style: AppType.finding),
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final String point in points) _Point(point, style: body),
              const SizedBox(height: AppSpacing.md),
            ],
            Text(control, style: body),
            const SizedBox(height: AppSpacing.sm),
            Text(withdraw, style: body),
            AppTextButton(
              label: policyLabel,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PrivacyPolicyScreen(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _answers(BuildContext context, {required bool beside}) => Padding(
    padding: EdgeInsets.fromLTRB(
      beside ? AppSpacing.md : AppSpacing.screen,
      AppSpacing.md,
      AppSpacing.screen,
      AppSpacing.lg,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        PillButton(
          label: agreeLabel,
          onPressed: () => Navigator.of(context).pop(true),
        ),
        const SizedBox(height: 10),
        PillButton(
          label: notNowLabel,
          kind: PillButtonKind.quietOnPhoto,
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    ),
  );
}

class _Point extends StatelessWidget {
  const _Point(this.text, {this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ExcludeSemantics(child: Text('•  ', style: style)),
        Expanded(child: Text(text, style: style)),
      ],
    ),
  );
}

/// Everything the coach needs settled before it may send: the runner's
/// permission for the AI provider, and then the medical disclaimer if this
/// phone has not had it acknowledged.
///
/// **Two questions, asked one after the other, never as one.** Agreeing to
/// where data goes and acknowledging that a plan is not medical advice are
/// different things to agree to, and a single button covering both would make
/// neither answer clear. The disclaimer is the same screen `CoachFlow` gates on,
/// word for word, so the plan path and the conversation cannot drift apart. It
/// used to exist only on the plan path; the conversation never showed it.
///
/// Each is written when it is answered, so a runner who agrees and then backs
/// out of the disclaimer is asked only the disclaimer next time.
///
/// A runner who agreed to an older version is told why they are asked again.
/// [onDeclined] is called when they say no to the first question, by "Not now"
/// or by closing it, and not when an answer failed to save.
///
/// Returns true when both are in place. False means stop: nothing has been
/// sent, and the runner is back where they were.
Future<bool> ensureCoachConsent(
  BuildContext context, {
  required AiConsentStore consent,
  required DisclaimerStore disclaimer,
  VoidCallback? onDeclined,
}) async {
  if (!await consent.isGranted()) {
    // A yes that is not enough for today's question can only be to an older
    // one.
    final isAskedAgain = await consent.agreement() != null;
    if (!context.mounted) return false;
    if (!await AiConsentSheet.show(context, isAskedAgain: isAskedAgain)) {
      onDeclined?.call();
      return false;
    }
    try {
      await consent.grant();
    } catch (_) {
      // Checked below, where it can be said.
    }
    // Read back rather than trusted. An answer that did not save would let the
    // conversation open and then have every request refused.
    if (!await consent.isGranted()) {
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text(
              "Your answer didn't save, so nothing was sent. Try again.",
            ),
          ),
        );
      }
      return false;
    }
  }

  if (!await disclaimer.isAcknowledged()) {
    if (!context.mounted) return false;
    final understood = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (routeContext) => MedicalDisclaimerScreen(
          onAcknowledge: () => Navigator.of(routeContext).pop(true),
          onDecline: () => Navigator.of(routeContext).pop(false),
        ),
      ),
    );
    if (understood != true) return false;
    await disclaimer.acknowledge();
  }
  return true;
}
