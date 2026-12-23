import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../data/entitlement_repository.dart';
import '../data/purchase_client.dart';
import '../domain/plan_gate_copy.dart';
import 'purchase_screen.dart';
import 'run_paywall.dart';

/// What a runner without a subscription gets when they reach for the coach.
///
/// **A door, not an error.** Before
/// [ADR-0030](../../../../docs/decisions/0030-the-coach-is-the-paid-half.md)
/// the app offered the coach to everybody and let the Edge Function refuse,
/// which surfaced as *"The coach hit a problem. Please try again."* — a
/// sentence that is untrue, invites a retry guaranteed to fail, and makes a
/// working paywall look like broken software.
///
/// It says what is free first, because most of the app is: recording, the log,
/// splits, records and the runner's whole history cost nothing and always will
/// ([ADR-0019](../../../../docs/decisions/0019-onboarding-is-two-moments.md)).
/// Leading with the price would misdescribe the product.
///
/// **It quotes no figure.** A price compiled into the binary is right in one
/// storefront and wrong in every other, so the sentence names the tier and
/// [PurchaseScreen] shows what the store says it costs.
///
/// **The way through is conditional, and honestly so.** Given a
/// [PurchaseClient] this offers to open the paywall; without one it says the
/// coach cannot be bought here and stops. A button that cannot take money is
/// worse than no button, because it fails at the moment somebody has decided
/// to pay, which is the worst moment available.
class CoachGateSheet extends StatelessWidget {
  const CoachGateSheet({
    super.key,
    this.purchases,
    this.entitlements,
    this.onUnlocked,
  });

  /// The words the Coach tab's door shares with this sheet, so the two say the
  /// same thing.
  static const String title = 'The coach is part of the subscription';
  static const String cannotBuy = 'Not available to buy in this build yet.';
  static const String seePlansLabel = 'See the plans';

  /// Null in a build with no RevenueCat key, which is a normal state. See
  /// `AppConfig.canSell`.
  final PurchaseClient? purchases;

  /// Needed alongside [purchases]: the paywall waits for the *server* to agree
  /// that the purchase landed before it reports success.
  final EntitlementRepository? entitlements;

  /// Fired when the coach actually came unlocked, so the shell can re-read what
  /// this runner is entitled to rather than assume.
  final VoidCallback? onUnlocked;

  static Future<void> show(
    BuildContext context, {
    PurchaseClient? purchases,
    EntitlementRepository? entitlements,
    VoidCallback? onUnlocked,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => CoachGateSheet(
      purchases: purchases,
      entitlements: entitlements,
      onUnlocked: onUnlocked,
    ),
  );

  bool get _canSell => purchases != null && entitlements != null;

  Future<void> _openPaywall(BuildContext context) async {
    final NavigatorState navigator = Navigator.of(context);
    // The sheet closes first. Leaving it under the paywall would put two
    // scrims over the app and strand the runner behind both if the push failed.
    navigator.pop();
    final bool unlocked = await PurchaseScreen.show(
      context,
      purchases: purchases!,
      entitlements: entitlements!,
    );
    if (unlocked) onUnlocked?.call();
  }

  @override
  Widget build(BuildContext context) => StatementSheet(
    title: title,
    detail: planGateCostsCopy,
    aside: _canSell ? null : cannotBuy,
    actions: <Widget>[
      if (_canSell) ...<Widget>[
        PillButton(
          label: seePlansLabel,
          onPressed: () => _openPaywall(context),
        ),
        PillButton(
          label: 'Not now',
          kind: PillButtonKind.quietOnPhoto,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ] else
        PillButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
    ],
  );
}
