part of '../home_shell.dart';

/// The coach: what it is told, the conversation, and the mark that opens it
/// from any tab.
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

    return CoachBrief.write(
      recentRuns: runs,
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
  /// them checked the tier. Only the coach mark and `HomeTab.onOpenCoach` went
  /// through [_openCoach], which does. So a free runner had six doors into the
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
  void _askCoach(String opener) => unawaited(_askCoachWhenAllowed(opener));

  Future<void> _askCoachWhenAllowed(String opener) async {
    if (!await _ensureCoachAccess()) return;
    final chat = _chat;
    if (chat == null || !mounted) return;
    unawaited(
      CoachConversationSheet.show(
        context,
        controller: chat,
        unit: _unit,
        suggestions: _coachSuggestions,
        beforeSend: _ensureAiConsent,
      ),
    );
    unawaited(chat.ask(opener));
    setState(() => _coachSeen = true);
  }

  /// Opens the conversation, wherever the runner is.
  ///
  /// At the shell rather than on the Plan tab, which is the whole point of a
  /// floating mark: the dock it replaces could only ever exist on one screen,
  /// so the coach was present on a third of the app and absent from the rest.
  void _openCoach() => unawaited(_openCoachWhenAllowed());

  Future<void> _openCoachWhenAllowed() async {
    // The door, before the sheet. The Edge Function refuses an unentitled
    // request anyway (ADR-0030), so this is not the gate — it is the difference
    // between being told what something costs and watching the app fail.
    //
    // Through [_ensureCoachAccess] now, not a tier check of its own. The check
    // it had skipped the account, so a signed-out runner tapping the mark met
    // the paywall first, and the paywall refuses a signed-out buyer with
    // "Sign in first" and nothing to sign in with. It also asked nobody's
    // permission before the conversation opened.
    if (!await _ensureCoachAccess()) return;
    final chat = _chat;
    if (chat == null || !mounted) return;
    final note = _note;
    unawaited(
      CoachConversationSheet.show(
        context,
        controller: chat,
        unit: _unit,
        suggestions: _coachSuggestions,
        // The coach's latest observation becomes its first turn, so the
        // conversation starts on something rather than on nothing.
        opener: note == null ? null : '${note.headline} ${note.detail}',
        beforeSend: _ensureAiConsent,
      ),
    );
    setState(() => _coachSeen = true);
  }

  /// Openers for an empty conversation — the questions a runner has whether or
  /// not they have a plan.
  static const List<String> _coachSuggestions = <String>[
    'How has my training been going?',
    'What could I run a half marathon in?',
    'My calf is sore — can we move today’s run?',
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

  /// Stacked **above** the pill rather than beside it. Both are full
  /// width — the reveal expands to deliver a note as prose, so
  /// right-aligning it the way Lift's mark is would break the reveal —
  /// and two full-width things cannot share the same band.
  Widget _buildCoachMark(BuildContext context) {
    return Positioned(
      left: AppSpacing.lg,
      right: AppSpacing.lg,
      bottom:
          AppSpacing.lg +
          MediaQuery.paddingOf(context).bottom +
          kNavPillHeight +
          AppSpacing.md,
      // **At rest while the tour is over the shell**, so the tour's
      // coach step has a C to light and nothing plays under the veil.
      // The line the reveal would have said is said when it ends.
      child: _touring
          ? Align(
              alignment: Alignment.centerRight,
              child: WalkthroughTarget(
                id: TourSpot.coach,
                child: CoachButton(
                  hasUnread:
                      _access.isSubscribed && _note != null && !_coachSeen,
                  onTap: _openCoach,
                ),
              ),
            )
          : CoachReveal(
              // Only an observation the runner has not been shown. Once it
              // has played the mark rests, and it does not play again until
              // the coach notices something new.
              //
              // **And only for somebody who has bought it.** `_note` is
              // derived on the device from the run log, so it cost nothing to
              // compute and was shown to everybody -- which handed a free
              // runner the coach's reading of them, the thing
              // `coach_access.dart` says the subscription is. The mark itself
              // stays: it is the door to the gate sheet, and a door is not
              // the room.
              note: _access.isSubscribed && !_noteDelivered ? _note : null,
              // The locked line, once, for a runner who has not bought the
              // coach. The mark alone was silent furniture: it is the door to
              // the gate sheet and nothing on screen said so, so the only way
              // to find out what it cost was to press an unlabelled C.
              //
              // Gated on `_noteDelivered` alongside the paid line, and on the
              // same flag deliberately — the two share one "has this bar
              // already played" budget, so a runner who pays mid-session does
              // not get the locked sign and then the observation.
              locked: !_access.isSubscribed && !_noteDelivered,
              hasUnread: _access.isSubscribed && _note != null && !_coachSeen,
              // Not while the launch animation is over the screen: a line
              // said behind it was a line nobody read.
              ready: LaunchCurtain.settledOf(context),
              // Two sentences, on a screen the runner has only just been
              // shown. The default is sized for a remark in passing.
              duration: kCoachLineDuration,
              onTap: _openCoach,
              onFinished: () {
                if (mounted) setState(() => _noteDelivered = true);
              },
            ),
    );
  }
}
