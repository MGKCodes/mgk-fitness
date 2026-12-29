part of '../home_shell.dart';

/// The coach: what it is told, its tab, and the way there from the others.
mixin _ShellCoach on _ShellBase, _ShellTour, _ShellAccess {
  /// The chat seam, explicit if one was injected and otherwise the coach itself.
  CoachChatClient? get _chatClient {
    final explicit = widget.chatClient;
    if (explicit != null) return explicit;
    final coach = widget.coach;
    // Cast rather than promotion: Dart only promotes to a subtype of the
    // declared type, and these two seams are siblings rather than parent and
    // child — which is the whole point of keeping them apart.
    return coach is CoachChatClient ? coach as CoachChatClient : null;
  }

  /// What the phone holds for a lookup the coach has asked for. Never throws.
  Future<LookupAnswer> _answerLookup(CoachLookup lookup, DateTime today) =>
      CoachLookupReader(
        plans: _plans,
        runs: widget.historySource,
        editor: widget.runEditor,
        unit: _unit,
      ).answer(lookup, today);

  /// Everything the coach knows about this runner, as prose (`CoachBrief`).
  ///
  /// Written per turn from storage rather than from this widget's fields: a run
  /// recorded on the Home tab a minute ago must be in the next answer, and the
  /// stored plan is the one on disk rather than the one this screen last drew.
  ///
  /// [message] is what the runner has just asked, and it is here for one
  /// reason: the on-demand tier of the coach's memory is a *search*, and a
  /// search needs a query. `recall` has existed since the memory was built and
  /// nothing called it — this is the call.
  ///
  /// Never throws. A brief is context, and losing it should cost the coach some
  /// detail, not cost the runner their question.
  Future<String> _writeCoachBrief(String message) async {
    List<RunSummary> runs;
    try {
      runs = <RunSummary>[
        ...await widget.historySource?.call() ?? const <RunSummary>[],
      ];
    } catch (_) {
      runs = <RunSummary>[];
    }
    runs.sort((a, b) => b.startedAt.compareTo(a.startedAt));

    StoredPlan? plan;
    try {
      plan = await _plans.load();
    } on PlanStoreException {
      plan = null;
    }

    // The rolling summary is the tier that is *always* loaded: the things no
    // schema holds — what they are anxious about, the knee that complains on
    // hills, the route they will not run in the dark. Read locally, so a brief
    // never waits on a network.
    CoachSummary? remembered;
    try {
      remembered = await _memory.summary();
    } catch (_) {
      remembered = null; // A brief is context, not a precondition.
    }

    // The on-demand tier: past turns that match what is being asked, rather
    // than a whole past transcript riding along. Which is the difference
    // between the coach knowing the runner has mentioned a sore calf before and
    // the coach reading last Tuesday as though it were this morning — the
    // failure that produced "you ran 10 km in 60 minutes yesterday" about a run
    // logged a week earlier.
    //
    // The current conversation is excluded because it is already the history
    // the coach is sent; the filtering rules are in `recollectionsFrom`.
    List<CoachTurn> recalled;
    try {
      recalled = recollectionsFrom(
        await _memory.recall(message),
        exceptConversation: _chat?.conversationId,
      );
    } catch (_) {
      recalled = const <CoachTurn>[];
    }

    // Read once: the week looked up and the week described have to be the same
    // one, and Sunday can turn into Monday between two readings.
    final now = widget.now();

    // The week's sessions with their steps, and the last run's splits and
    // effort. It cannot throw, and a part that would not load is left out.
    final training = await loadBriefTraining(
      plans: _plans,
      plan: plan,
      runs: runs,
      editor: widget.runEditor,
      now: now,
    );

    return CoachBrief.write(
      now: now,
      recentRuns: runs,
      week: training.week,
      lastRunSplits: training.lastRunSplits,
      lastRunEffort: training.lastRunEffort,
      plan: plan,
      profile: plan?.profile,
      recalled: recalled,
      // `name:` used to be passed here, off the session every turn. It is gone,
      // and so is the parameter — the published privacy policy says we never
      // send the runner's name to a model, and the brief goes into the system
      // prompt verbatim. See the long note in `coach_brief.dart`.
      rollingSummary: remembered?.text,
      // What they have tried before. Local, cheap, and the thing the coach was
      // most obviously missing: every plan was still on disk and it read every
      // runner as a beginner.
      history: await _plans.history(),
      unit: _unit,
    ).text;
  }

  /// Opens the conversation on a question already written — the hand-off from
  /// a session brief.
  ///
  /// **The gate lives here rather than at the call sites**, and that is the
  /// whole fix. Six callers reached this method -- adjust-this-week, the
  /// plan-finish screen, ask-about-this-run from both a finished run and the
  /// log, the missed-session card, the Plan tab and Profile -- and not one of
  /// them checked the tier. Only the coach mark and `HomeTab.onOpenCoach`
  /// did. So a free runner had six doors into the
  /// paid half, every one of which opened onto an Edge Function 402 rendered as
  /// *"The coach hit a problem. Please try again."* -- the exact sentence
  /// `CoachGateSheet` was built to delete (ADR-0030).
  ///
  /// Found by the build 12 field test, where it looked like the coach briefly
  /// unlocking after a purchase that had in fact granted nothing.
  ///
  /// **And it asked nobody before sending.** `chat.ask` goes straight out with
  /// the brief -- dated runs and paces, the plan, the rolling summary, a few
  /// older messages -- so one tap on any of those six doors sent a runner's
  /// training to the AI provider without a word about where it was going. It
  /// now goes through the same gate as every other way in: account,
  /// permission, price ([_ensureCoachAccess]).
  ///
  /// **While the coach is still answering, the question waits in the message
  /// box** ([_offerToCoach]) and the conversation is left as it is.
  void _askCoach(String opener) =>
      unawaited(_openCoachWhenAllowed(opener, send: true));

  /// Opens the Coach tab with [question] in the message box for the runner to
  /// send, or not. Behind the same gate as [_askCoach]. An open conversation
  /// stays open.
  void _putToCoach(String question) =>
      unawaited(_openCoachWhenAllowed(question, send: false));

  Future<void> _openCoachWhenAllowed(
    String opener, {
    required bool send,
  }) async {
    if (!await _ensureCoachAccess()) return;
    final chat = _chat;
    if (chat == null || !mounted) return;
    // The conversation is a tab of the shell, so whatever was open over the
    // shell closes to show it.
    final shell = ModalRoute.of(context);
    Navigator.of(context).popUntil((route) => route == shell || route.isFirst);
    _coachVisit++;
    setState(() {
      _index = HomeTabs.coach;
      _coachView = CoachTabView.conversation;
      _coachSeen = true;
    });
    if (send && !chat.isAnswering) {
      unawaited(chat.ask(opener));
      return;
    }
    _offerToCoach(opener);
    // Nothing was asked, so this is an arrival like any other.
    if (!chat.isAnswering) _openOnNote(chat);
  }

  /// The question the app last put in the message box.
  String? _offered;

  /// Puts [question] in the message box, unless the runner has something of
  /// their own in it. An earlier question of ours that they never touched is
  /// not theirs, and gives way.
  void _offerToCoach(String question) {
    final String written = _coachDraft.text;
    if (written.trim().isNotEmpty && written != _offered) return;
    _offered = question;
    _coachDraft.value = TextEditingValue(
      text: question,
      selection: TextSelection.collapsed(offset: question.length),
    );
  }

  /// The coach's latest observation becomes its first turn, so an empty
  /// conversation starts on something rather than on nothing.
  void _openOnNote(ChatController chat) {
    final note = _note;
    if (note == null) return;
    unawaited(chat.openWithNote('${note.headline} ${note.detail}'));
  }

  /// What the Coach tab shows. Kept while the runner is elsewhere, so coming
  /// back does not blink, and decided again each time they arrive.
  CoachTabView _coachView = CoachTabView.checking;

  /// What the runner is part way through writing. Here rather than in the
  /// conversation, so it outlives the tab showing them something else.
  final TextEditingController _coachDraft = TextEditingController();

  /// Counts arrivals. A check that comes back after the runner has left, or
  /// after a newer one began, changes nothing.
  int _coachVisit = 0;

  /// The runner has arrived at the Coach tab: decides what it shows.
  ///
  /// The order is [_ensureCoachAccess]'s, account then permission then price,
  /// with one difference: **arriving asks for nothing.** Looking at a tab is
  /// not asking the coach, so somebody who has something to settle is shown
  /// what it is and a button that settles it, not a sheet they did not call
  /// for.
  ///
  /// **A conversation already open is not closed under the runner.** The tier
  /// is read again on every resume and a read that fails says free, so acting
  /// on it here would put the door over a paying runner's conversation in a
  /// tunnel. It is acted on the next time they arrive, and the Edge Function
  /// refuses a withdrawn subscription regardless.
  Future<void> _enterCoach() async {
    final chat = _chat;
    if (chat == null) return;
    final visit = ++_coachVisit;
    bool left() => !mounted || visit != _coachVisit || _index != HomeTabs.coach;

    if (widget.auth.isSignedIn && !_access.isSubscribed) {
      if (_accessKnown && _coachView == CoachTabView.checking) {
        setState(() => _coachView = CoachTabView.door);
      }
      // Somebody may have bought it since: on another phone, or in a paywall
      // the server was slow to agree with.
      await _refreshAccess();
      if (left()) return;
    }
    if (!widget.auth.isSignedIn || !_access.isSubscribed) {
      // The phone agrees with the server now, so there is something to buy.
      if (_unsettled == CoachRefusalKind.subscription) _unsettled = null;
      setState(() => _coachView = CoachTabView.door);
      return;
    }

    final agreed = await _aiConsent.isGranted();
    final understood = agreed && await _disclaimer.isAcknowledged();
    if (left()) return;
    if (!agreed && _unsettled == CoachRefusalKind.permission) _unsettled = null;
    if (!understood) {
      setState(
        () => _coachView = agreed
            ? CoachTabView.disclaimer
            : CoachTabView.permission,
      );
      return;
    }

    _openOnNote(chat);
    setState(() {
      _coachView = CoachTabView.conversation;
      _coachSeen = true;
    });
    // Nothing has changed, so asking again would be refused again. Said, or the
    // runner goes round in a circle with no word of why.
    if (_unsettled case final CoachRefusalKind refused) {
      _unsettled = null;
      chat.explain(switch (refused) {
        CoachRefusalKind.subscription => _notSubscribedThere,
        CoachRefusalKind.permission => _notPermittedThere,
      });
    }
  }

  static const String _notSubscribedThere =
      'Our server does not find a subscription on this account, though this '
      'phone does. Send your question again, open See the plans and tap '
      'Restore, or sign out and back in.';

  static const String _notPermittedThere =
      'Our server does not have your permission on this account, though this '
      'phone does. Take it back in Settings › Privacy & legal and give it '
      'again when your coach asks, or sign out and back in.';

  /// What the server refused for want of, while this phone may still think it
  /// has it. Null once the phone agrees, or something has been done about it.
  CoachRefusalKind? _unsettled;

  /// The server, or a permission withdrawn since, stopped a turn: on its first
  /// call or, when the coach was looking something up, a later one. The runner
  /// meets the page they would have met on arriving.
  ///
  /// Their question goes back in the message box, so once it is settled it is
  /// one press from being asked again.
  void _coachRefused(CoachRefusal refusal) {
    // A check already under way was made before this was known.
    _coachVisit++;
    _chat?.settleRefusal();
    _offerToCoach(refusal.question);
    _unsettled = refusal.kind;
    switch (refusal.kind) {
      case CoachRefusalKind.subscription:
        setState(() => _coachView = CoachTabView.door);
        // The other tabs draw from the same tier.
        unawaited(_refreshAccess());
      case CoachRefusalKind.permission:
        setState(() => _coachView = CoachTabView.permission);
    }
  }

  /// Leaving folds what was said into the rolling summary, which closing the
  /// sheet used to do. It does not end the conversation: what ends one is the
  /// session window lapsing (ADR-0025).
  void _leaveCoach() {
    _coachVisit++;
    if (_coachView == CoachTabView.conversation) _coachSeen = true;
    unawaited(_chat?.endConversation() ?? Future<void>.value());
  }

  /// On the Coach tab the page says it, and holds the way back to the question.
  /// Anywhere else it is said once: by the coach's bar where that is in view
  /// and already says the coach is off, and by a notice only where it is not.
  @override
  void _coachDeclined() {
    if (!mounted) return;
    if (_index == HomeTabs.coach &&
        widget.auth.isSignedIn &&
        _access.isSubscribed) {
      unawaited(_enterCoach());
      return;
    }
    if (_offLineInView()) return;
    // Above the tabs, which float over the page and would otherwise be under
    // it for as long as it shows. A run opened over the shell has none.
    final onTabs = ModalRoute.of(context)?.isCurrent ?? true;
    final tabs = onTabs
        ? IconTabBar.heightOf(context) - MediaQuery.paddingOf(context).bottom
        : 0.0;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text(CoachOff.statement),
          duration: const Duration(seconds: 7),
          margin: EdgeInsets.fromLTRB(16, 0, 16, 16 + tabs),
        ),
      );
  }

  /// Whether a coach's bar saying the coach is off is in front of the runner
  /// right now. A tab that is not showing keeps its bar built, and a page under
  /// another has one too, so being in the tree is not enough: it has to be on
  /// the page in front, on a tab that is showing, and within the screen.
  ///
  /// Not a hit test: this runs as the question's sheet starts to leave, and
  /// until it has gone its barrier is what a finger would reach.
  bool _offLineInView() {
    // The shell fills the screen, and is measured rather than asked of the
    // media query, which describes the device and not what was laid out.
    final shell = context.findRenderObject();
    if (shell is! RenderBox || !shell.hasSize) return false;
    final screen = shell.localToGlobal(Offset.zero) & shell.size;
    var found = false;
    void visit(Element element) {
      if (found) return;
      final widget = element.widget;
      if (widget is CoachBar && widget.line == CoachOff.line) {
        final box = element.renderObject;
        if (box is RenderBox &&
            box.attached &&
            box.hasSize &&
            _isOnStage(box) &&
            (ModalRoute.isCurrentOf(element) ?? true) &&
            screen.contains(box.localToGlobal(box.size.center(Offset.zero)))) {
          found = true;
        }
        return;
      }
      element.visitChildElements(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildElements(visit);
    return found;
  }

  /// False under a tab the tab stack is keeping but not showing.
  static bool _isOnStage(RenderObject box) {
    for (RenderObject? up = box.parent; up != null; up = up.parent) {
      if (up is RenderOffstage && up.offstage) return false;
    }
    return true;
  }

  @override
  void _accessChanged() {
    if (_index != HomeTabs.coach) return;
    if (_coachView == CoachTabView.conversation) return;
    unawaited(_enterCoach());
  }

  /// Somebody else, or nobody. What the last runner had settled says nothing
  /// about this one, and neither what they said nor what they were part way
  /// through writing is this one's to read.
  Future<void> _coachAccountChanged() async {
    if (!mounted) return;
    _plans.accountChanged();
    _memory.accountChanged();
    _coachDraft.clear();
    _offered = null;
    _unsettled = null;
    _chat?.accountChanged();
    // Their tier has not been read either.
    _accessKnown = widget.access != null || widget.entitlements == null;
    setState(() {
      _coachView = CoachTabView.checking;
      _agreed = null;
    });
    unawaited(_readAgreement());
    final visit = ++_coachVisit;
    if (widget.auth.isSignedIn) {
      // The conversation stored here is this runner's only if the training is.
      // If it is not, `AuthGate` is about to ask what to do about it, and the
      // page stays blank until they answer.
      if (!await _mayUseLocalData()) return;
      await _chat?.restore();
    }
    if (!mounted || visit != _coachVisit) return;
    if (_index == HomeTabs.coach) await _enterCoach();
  }

  /// The door's *See the plans*: the account, the permission, then the
  /// paywall itself. Straight to it, because the door has already said what
  /// `CoachGateSheet` would.
  Future<void> _buyCoach() async {
    final purchases = widget.purchases;
    final entitlements = widget.entitlements;
    if (purchases == null || entitlements == null) return;
    if (!await _ensureAccount()) return;
    if (!await _ensureAiConsent()) return;
    // Refused by the server, the phone's own yes is not enough to go on: the
    // paywall is where a purchase is restored.
    bool refused() => _unsettled == CoachRefusalKind.subscription;
    if (!_access.isSubscribed || refused()) await _refreshAccess();
    if (!mounted) return;
    if (!_access.isSubscribed || refused()) {
      final unlocked = await PurchaseScreen.show(
        context,
        purchases: purchases,
        entitlements: entitlements,
      );
      // Re-read rather than assumed, as the gate sheet has it.
      if (unlocked) {
        _unsettled = null;
        await _refreshAccess();
      }
    }
    if (mounted && _index == HomeTabs.coach) await _enterCoach();
  }

  Future<void> _signInForCoach() async {
    if (!await _ensureAccount()) return;
    if (mounted && _index == HomeTabs.coach) await _enterCoach();
  }

  Future<void> _settleCoachConsent() async {
    // Asked and answered from here is a change; a yes already here is not.
    if (_unsettled == CoachRefusalKind.permission &&
        !await _aiConsent.isGranted()) {
      _unsettled = null;
    }
    // Whatever the answer: half of it may have been given, by somebody who
    // agreed and then backed out of the disclaimer.
    await _ensureAiConsent();
    if (mounted && _index == HomeTabs.coach) await _enterCoach();
  }

  /// Openers for an empty conversation — the questions a runner has whether or
  /// not they have a plan.
  static const List<String> _coachSuggestions = <String>[
    'How has my training been going?',
    'What could I run a half marathon in?',
    'My calf is sore. Can we move today’s run?',
  ];

  /// The summarise seam, found the same way as the chat seam: [CoachService]
  /// implements all three surfaces, so one injected coach lights up talking,
  /// planning and remembering.
  CoachSummariseClient? get _summariser {
    final chat = _chatClient;
    if (chat is CoachSummariseClient) return chat as CoachSummariseClient;
    final coach = widget.coach;
    return coach is CoachSummariseClient ? coach as CoachSummariseClient : null;
  }

  /// Whether the Coach tab's icon says there is something new. Only to somebody
  /// who has bought the coach: `_note` is its reading of them, and that is what
  /// the subscription is.
  bool get _coachUnread =>
      _access.isSubscribed &&
      _note != null &&
      !_coachSeen &&
      _index != HomeTabs.coach;

  /// The Coach tab, with everything it draws handed to it.
  Widget _buildCoachTab() {
    final canSell = widget.purchases != null && widget.entitlements != null;
    return CoachTab(
      view: _coachView,
      controller: _chat,
      draft: _coachDraft,
      suggestions: _coachSuggestions,
      unit: _unit,
      subscribed: _access.isSubscribed,
      billedBy: _billedBy,
      beforeSend: _ensureAiConsent,
      onRefused: _coachRefused,
      onSeePlans: canSell ? () => unawaited(_buyCoach()) : null,
      onSignIn: widget.auth.isSignedIn
          ? null
          : () => unawaited(_signInForCoach()),
      onContinue: () => unawaited(_settleCoachConsent()),
      checkIn: _shownCheckIn?.text,
      onAdjustFromCheckIn: _onCheckInAdjust,
    );
  }
}
