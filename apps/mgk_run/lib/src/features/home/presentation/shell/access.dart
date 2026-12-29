part of '../home_shell.dart';

/// Who the runner is and what they have bought: the account, the coach's
/// permission and the tier, in the order the coach's door asks for them.
mixin _ShellAccess on _ShellBase {
  late final AiConsentStore _aiConsent =
      widget.aiConsent ?? createAiConsentStore();
  late final DisclaimerStore _disclaimer =
      widget.disclaimer ?? createDisclaimerStore();

  /// The tier the UI draws with. Starts at whatever a caller pinned, or free,
  /// and is replaced once `core.entitlements` has been read.
  late CoachAccess _access = widget.access ?? CoachAccess.free;

  Future<void> _resolveAccess() async {
    final source = widget.entitlements;
    // A pinned tier wins: tests and the plate board set one deliberately, and
    // a network read would race them.
    if (source == null || widget.access != null) return;
    return _resolvingAccess ??= _doResolveAccess(
      source,
    ).whenComplete(() => _resolvingAccess = null);
  }

  /// Whether the tier has been answered once since launch. Before that, `free`
  /// is only what the shell starts with, and is not worth drawing a door on.
  late bool _accessKnown = widget.access != null || widget.entitlements == null;

  void _adoptAccess(CoachAccess resolved) {
    if (!mounted) return;
    _accessKnown = true;
    if (resolved == _access) return;
    setState(() => _access = resolved);
    _accessChanged();
  }

  /// The tier is not what it was. The Coach tab's ([_ShellCoach]) to act on.
  void _accessChanged();

  /// The tier read in flight, or null. Every resume asks, so this is what keeps
  /// a burst of them to one round trip; see [didChangeAppLifecycleState].
  Future<void>? _resolvingAccess;

  /// The store that bills their subscription, where its row says. Only ever
  /// printed, on the Coach tab while the coach is off.
  BillingStore? _billedBy;

  Future<void> _doResolveAccess(EntitlementRepository source) async {
    // One read for the tier and the store. `access()` is this answer's
    // `isSubscribed`, by the repository's own rule.
    final read = await source.subscription();
    _billedBy = read.store;
    _adoptAccess(read.isSubscribed ? CoachAccess.subscribed : CoachAccess.free);
  }

  /// Tells RevenueCat who this is, so a purchase can be attributed.
  ///
  /// **The webhook keys `core.entitlements` on this id** and refuses an
  /// `RCAnonymousID:` rather than writing a row to nobody, so a purchase made
  /// before this call is money taken for an entitlement that never arrives.
  /// Fired whenever there is both a session and an SDK, which is why it sits
  /// beside the access read rather than in `main()`: the app opens with no
  /// account at all (ADR-0019), and the id only exists once one does.
  Future<void> _identifyForPurchases() async {
    final client = widget.purchases;
    // `currentUserId` rather than `currentUser?.id`: the same answer from the
    // real repository, and the seam a test can set.
    final id = widget.auth.currentUserId;
    if (client == null || id == null) return;
    await client.identify(id);
  }

  /// Whether whoever is signed in may use what is on this phone. Always true
  /// signed out, where nothing can be restored or pushed anyway.
  Future<bool> _mayUseLocalData() async {
    final guard = widget.localData;
    final userId = widget.auth.currentUserId;
    if (guard == null || userId == null) return true;
    return guard.mayUse(userId);
  }

  /// An account, then the price, then the paid surface — in that order.
  ///
  /// **The order is the whole of this method, and getting it backwards was
  /// tried first.** Naming the price before asking for the account reads better
  /// as a principle — nobody should sign up to discover there is a charge — and
  /// it produces a dead end here: `PurchaseScreen` refuses a signed-out buyer
  /// with *"Sign in first, then try again"* (the G3a fix, because the webhook
  /// keys the row on a Supabase id and will not write one to an
  /// `RCAnonymousID:`), and that message offers no way to sign in. A runner
  /// would meet the price, tap buy, and be told to go and do something the
  /// screen gives them no means of doing.
  ///
  /// So the account comes first, which is also what ADR-0019 says: it is asked
  /// at the two moments it buys something, and a plan is one of them. The price
  /// follows immediately, which is what ADR-0030 says: a refusal must arrive as
  /// a door rather than as a 402 rendered as *"The coach hit a problem"*.
  ///
  /// The tier is re-read in between, because a runner who has just signed **in**
  /// may already own a subscription and the shell's copy predates the session.
  ///
  /// **Permission goes between the account and the price.** After the account,
  /// because the answer is kept on one; before the price, because asking after
  /// it means somebody can pay for a coach and then decline to let it see their
  /// training. Every way into the coach comes through here now -- the tab's door and
  /// every "ask the coach" as well as "Build a plan" -- so the order is stated
  /// once.
  ///
  /// **The tier is re-read only when it says no.** That is the case the re-read
  /// exists for. Re-reading a subscriber on every open would cost it a
  /// round trip each time, and a read that fails resolves to free, so a paying
  /// runner on a bad connection would be shown the paywall for the coach they
  /// own. A withdrawn subscription is still caught: the tier is re-read on
  /// every resume, and the Edge Function refuses it regardless.
  Future<bool> _ensureCoachAccess() async {
    if (!await _ensureAccount()) return false;
    if (!await _ensureAiConsent()) return false;
    if (!_access.isSubscribed) await _refreshAccess();
    if (_access.isSubscribed) return true;
    if (mounted) _showCoachGate();
    return false;
  }

  /// The coach's permission, and the medical disclaimer behind it; see
  /// [ensureCoachConsent]. Also what the conversation asks before each send.
  Future<bool> _ensureAiConsent() async {
    if (!mounted) return false;
    final settled = await ensureCoachConsent(
      context,
      consent: _aiConsent,
      disclaimer: _disclaimer,
      onDeclined: _coachDeclined,
    );
    unawaited(_readAgreement());
    return settled;
  }

  /// They said "Not now". The Coach tab's ([_ShellCoach]) to act on.
  void _coachDeclined();

  /// Whether the runner's yes covers what the coach sends today. Null until it
  /// has been read.
  bool? _agreed;

  /// Whether the coach is off for want of a yes, which its lines on the other
  /// screens then say in place of anything else. Only to somebody who has
  /// bought it: to anybody else those lines lead to the price, as before.
  bool get _coachIsOff =>
      _agreed == false && _access.isSubscribed && widget.auth.isSignedIn;

  /// Reads [_agreed] again. Asks the runner nothing.
  Future<void> _readAgreement() async {
    final who = widget.auth.currentUserId;
    bool agreed;
    try {
      agreed = await _aiConsent.isGranted();
    } catch (_) {
      agreed = false;
    }
    if (!mounted || who != widget.auth.currentUserId || agreed == _agreed) {
      return;
    }
    setState(() => _agreed = agreed);
  }

  /// The door a free runner meets, from either end.
  ///
  /// What somebody on another tab meets: the locked last-run card's offer, and
  /// every "ask the coach". The Coach tab draws the same door as a page
  /// ([CoachTabView.door]), in the same words.
  void _showCoachGate() {
    unawaited(
      CoachGateSheet.show(
        context,
        purchases: widget.purchases,
        entitlements: widget.entitlements,
        // Re-read rather than assume. The screen only reports success once the
        // server agrees, so by here the row exists -- but the shell's own copy
        // of the tier is what the tabs draw from, and it is still stale.
        onUnlocked: _refreshAccess,
      ),
    );
  }

  /// Re-reads the tier after a purchase, ignoring the pin guard in
  /// [_resolveAccess]: a test that pinned `free` and then bought something
  /// wants to see the result.
  Future<void> _refreshAccess() async {
    final source = widget.entitlements;
    if (source == null) return;
    final resolved = await source.access();
    _adoptAccess(resolved);
  }

  /// Signs the runner in, or up, when something actually needs an account.
  ///
  /// Returns true if there is a session by the end. Pushed as a route rather
  /// than swapping the subtree, because they are in the middle of doing
  /// something and must land back where they were - `AuthGate` swapping the
  /// shell out underneath them would lose the tab, the scroll and the intent.
  Future<bool> _ensureAccount() async {
    if (widget.auth.isSignedIn) return true;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        // No name and no "sign up" half to open on. The email path asks for
        // the address and finds out from it whether this makes an account,
        // and the name the coach was told before there was one goes to the
        // account on the way back (`AuthGate._recordMet`).
        builder: (routeContext) => SignInScreen(
          auth: widget.auth,
          onBack: () => Navigator.of(routeContext).maybePop(),
          // **Nothing else would dismiss this.** In the signed-out flow the
          // sign-in screen is a state of `AuthGate` and a session swaps the
          // subtree for the shell; here the shell is already underneath and
          // stays put, so the route has to close itself. Without it a runner
          // signed up successfully and sat on the completed form, with the plan
          // they asked for waiting behind a back gesture nobody mentioned.
          onAuthenticated: () => Navigator.of(routeContext).maybePop(),
        ),
      ),
    );
    if (!mounted) return false;
    return widget.auth.isSignedIn;
  }
}
