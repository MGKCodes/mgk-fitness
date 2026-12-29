import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../domain/coach_off.dart';
import '../domain/coach_subscription.dart';
import '../domain/manage_subscription.dart';
import '../domain/plan_gate_copy.dart';
import 'chat_controller.dart';
import 'coach_conversation.dart';
import 'coach_gate_sheet.dart';
import 'coach_page.dart';

/// What the Coach tab is showing.
enum CoachTabView {
  /// Not known yet: the tier has not been read once since launch, or the
  /// permission is being looked up. The title and nothing else, because a door
  /// drawn for a moment to somebody who has paid is a door they remember.
  checking,

  /// The way to the subscription, and to signing in.
  door,

  /// The runner has not agreed to the question as it is asked today, so the
  /// coach is off.
  permission,

  /// They have, and this phone has not had the medical disclaimer accepted.
  disclaimer,

  /// The conversation.
  conversation,
}

/// The coach, as a tab of its own.
///
/// It draws; it decides nothing. The shell owns the account, the tier, the
/// permission and the conversation, and hands this the [view] they add up to.
class CoachTab extends StatelessWidget {
  const CoachTab({
    super.key,
    required this.view,
    required this.controller,
    this.draft,
    this.suggestions = const <String>[],
    this.unit = UnitSystem.metric,
    this.subscribed = false,
    this.billedBy,
    this.beforeSend,
    this.onRefused,
    this.onSeePlans,
    this.onSignIn,
    this.onContinue,
    this.checkIn,
    this.onAdjustFromCheckIn,
  });

  final CoachTabView view;

  /// Null in a build with no coach, which says so whatever [view] is.
  final ChatController? controller;

  /// What the runner is part way through writing. The shell holds it, so it
  /// outlives this tab showing something else for a while.
  final TextEditingController? draft;

  final List<String> suggestions;
  final UnitSystem unit;

  /// Whether they are paying for the coach, who are told that being off does
  /// not stop that.
  final bool subscribed;

  /// The store that bills them, where their subscription's row says. Null is
  /// this phone's own store, which is right for nearly everybody.
  final BillingStore? billedBy;

  /// See [CoachConversation.beforeSend].
  final Future<bool> Function()? beforeSend;

  /// See [CoachConversation.onRefused].
  final ValueChanged<CoachRefusal>? onRefused;

  /// Opens the paywall. Null where the coach cannot be bought, and then the
  /// door says that instead of offering a button that cannot work.
  final VoidCallback? onSeePlans;

  /// Null for somebody signed in.
  final VoidCallback? onSignIn;

  /// Asks for the permission, or shows the disclaimer.
  final VoidCallback? onContinue;

  /// See [CoachConversation.checkIn].
  final String? checkIn;

  /// See [CoachConversation.onAdjust].
  final VoidCallback? onAdjustFromCheckIn;

  @override
  Widget build(BuildContext context) {
    if (controller == null) {
      return const CoachPage(
        child: CoachStatement(detail: kCoachUnavailableCopy),
      );
    }
    final store =
        billedBy ??
        billingStoreFor(CoachSubscription.none, defaultTargetPlatform);
    return switch (view) {
      CoachTabView.checking => const CoachPage(child: SizedBox.shrink()),
      CoachTabView.door => CoachPage(
        child: CoachStatement(
          title: CoachGateSheet.title,
          detail: onSeePlans == null
              ? '$planGateCostsCopy\n\n${CoachGateSheet.cannotBuy}'
              : planGateCostsCopy,
          actions: <Widget>[
            if (onSeePlans != null)
              PillButton(
                label: CoachGateSheet.seePlansLabel,
                onPressed: onSeePlans,
              ),
            if (onSignIn != null)
              PillButton(
                label: 'Sign in',
                kind: onSeePlans == null
                    ? PillButtonKind.filled
                    : PillButtonKind.quietOnPhoto,
                onPressed: onSignIn,
              ),
          ],
        ),
      ),
      CoachTabView.permission => CoachPage(
        child: CoachStatement(
          title: CoachOff.title,
          detail: subscribed
              ? '${CoachOff.rest}\n\n${CoachOff.subscription(store)}'
              : CoachOff.rest,
          actions: <Widget>[
            PillButton(label: CoachOff.action, onPressed: onContinue),
          ],
        ),
      ),
      CoachTabView.disclaimer => CoachPage(
        child: CoachStatement(
          // The disclaimer's own title and first line.
          title: 'Before we start',
          detail: 'Read this before you start with the coach.',
          actions: <Widget>[
            PillButton(label: 'Continue', onPressed: onContinue),
          ],
        ),
      ),
      CoachTabView.conversation => CoachConversation(
        controller: controller!,
        draft: draft,
        suggestions: suggestions,
        unit: unit,
        beforeSend: beforeSend,
        onRefused: onRefused,
        checkIn: checkIn,
        onAdjust: onAdjustFromCheckIn,
      ),
    };
  }
}

/// No coach configured for this build. Said plainly rather than offering a
/// field that cannot send.
const String kCoachUnavailableCopy = 'The coach is unavailable in this build.';
