import 'package:flutter/foundation.dart';

import '../data/adaptation_service.dart';
import '../data/coach_client.dart';
import '../data/coach_errors.dart';
import '../data/coach_memory_repository.dart';
import '../domain/coach_lookup.dart';
import '../domain/coach_memory.dart';
import '../domain/training_plan.dart';
import 'chat_entry.dart';

/// What the runner has to settle before the coach may answer.
enum CoachRefusalKind { subscription, permission }

/// A turn that was refused, and the question it was refused on.
class CoachRefusal {
  const CoachRefusal(this.kind, this.question);

  final CoachRefusalKind kind;
  final String question;
}

/// Drives the open coach conversation — the one a runner can ask anything, as
/// opposed to the slot-filling intake in `onboarding_controller.dart`.
///
/// Three things are deliberate here.
///
/// **The brief is written per turn, not once.** It is a snapshot of what the app
/// knows — the plan, the last runs, the projections — and a run recorded between
/// two questions must change the answer to the second. It is handed the message
/// being sent, because the recall tier of the coach's memory needs a question to
/// answer. Asking for it lazily also keeps the controller free of the
/// repository: it takes a function, so a test hands it a string and the shell
/// hands it `CoachBrief.write`.
///
/// **A conversation is a session, not a lifetime.** It ends when
/// [sessionWindow] passes with nothing said, which is what makes reopening the
/// app the next morning a new conversation instead of the eleventh page of the
/// last one. This is the fix for a real answer from the first field test: asked
/// to look at a previous run, the coach said *"You ran 10 km in 60 minutes
/// yesterday"* about a run logged through this chat a week earlier. Nothing was
/// invented — there was only ever one transcript, so week-old context was still
/// in front of the model and read as current. See ADR-0025.
///
/// **An intent is handed over, never acted on.** When the coach comes back
/// wanting to change the week, this calls [onAdaptRequest] with the request in
/// the runner's own words. What comes back is a *validated* revision, which is
/// attached to the coach's reply as a [ChatProposal] and waits there. Nothing
/// is written until [applyProposal] — the model proposes, the validator
/// disposes, the runner approves (CLAUDE.md rule 2).
///
/// **The approval lives in the conversation.** It used to be a modal sheet
/// thrown over the screen, which meant a runner who asked for a change in a
/// sentence had to leave the conversation to agree to it, and the transcript
/// kept no record of what they had agreed. The decision now stays where the
/// reasoning was, and is still there next week when they wonder why Sunday
/// moved.
///
/// **A failure keeps the runner's message.** The turn that failed stays in the
/// transcript with the real reason beside it, so a rate-limited runner can see
/// what they asked and send it again when the window clears, rather than
/// retyping it against a generic error.
///
/// **Memory is tiered, and this is where both tiers are written.** Every turn
/// is appended to the verbatim transcript as it happens, so a force-quit
/// mid-sentence keeps what was said. The small rolling summary is rewritten
/// when the sheet closes — it costs a model call against an allowance of six an
/// hour, and summarising per turn would both spend that in ten minutes and
/// produce a copy of a copy. Closing the sheet is a *fold*, not the end of the
/// conversation: reopening it two minutes later carries on where it left off,
/// and only the turns since the last fold are ever handed to the summariser.
class ChatController extends ChangeNotifier {
  ChatController({
    required CoachChatClient client,
    required Future<String> Function(String message) brief,
    this.lookUp,
    this.onAdaptRequest,
    this.onLogRunRequest,
    this.onEditRunRequest,
    this.onSetGoalRequest,
    this.onApplyRun,
    this.onApplyRevision,
    this.onApplyGoal,
    this.sessionWindow = coachSessionWindow,
    DateTime Function()? now,
    CoachMemoryRepository? memory,
    CoachSummariseClient? summariser,
    Future<bool> Function()? maySummarise,
    String Function()? newConversationId,
  }) : _client = client,
       _brief = brief,
       _memory = memory,
       _summariser = summariser,
       _maySummarise = maySummarise,
       _now = now ?? DateTime.now,
       _newConversationId =
           newConversationId ??
           (() => 'coach-${DateTime.now().microsecondsSinceEpoch}');

  final CoachChatClient _client;
  final Future<String> Function(String message) _brief;

  /// Answers what the coach asks to look up. Null, or a client that cannot ask,
  /// is a coach that answers from the brief alone.
  final LookupAnswerer? lookUp;

  /// Where the transcript and the rolling summary live. Null keeps the
  /// conversation to this session, which is what a build with no database does.
  final CoachMemoryRepository? _memory;

  /// Rewrites the rolling summary. Separate from [_client] because a build can
  /// have a coach that talks without one that remembers.
  final CoachSummariseClient? _summariser;

  /// Whether the runner currently allows their words to go to the AI provider.
  /// Asked immediately before every summary request.
  ///
  /// **Null is a no.** A summary is a request nobody sees being made, so a
  /// controller built without an answer sends none.
  final Future<bool> Function()? _maySummarise;

  /// How long a conversation stays open with nothing said in it. Injected so a
  /// test can make a session lapse without waiting half an hour.
  final Duration sessionWindow;

  final String Function() _newConversationId;
  final DateTime Function() _now;

  /// The conversation being written to, created on the first message rather
  /// than at construction — opening the app and saying nothing should not leave
  /// an empty conversation behind.
  String? _conversationId;

  /// The conversation currently being written to, or null before anything has
  /// been said in this session. Read by the brief, which drops this
  /// conversation's own turns from recall rather than handing the coach what it
  /// is already being sent as history.
  String? get conversationId => _conversationId;

  /// When the last turn landed, in this session or in the one restored from
  /// disk. What [endStaleConversation] measures the session window against, and
  /// held here rather than re-read so returning to the foreground costs no
  /// query.
  DateTime? _lastTurnAt;

  /// Turns appended since the summary was last rewritten. Guards the model call
  /// at the end: nothing new means nothing to summarise, and paying to be told
  /// the memory is unchanged is the one thing the surface refuses anyway.
  ///
  /// Also the *slice*: the unfolded turns are the last [_unsummarised] of the
  /// conversation, which is how a fold can happen twice in one conversation
  /// without handing the summariser anything it has already seen.
  int _unsummarised = 0;

  /// Conversations that ended while the runner's permission was missing, and
  /// how many of each one's last turns were never folded. Summarised with the
  /// next conversation once the permission is given again. Kept for as long as
  /// the app runs, like [_unsummarised].
  final List<({String id, int turns})> _owed = <({String id, int turns})>[];

  /// True while a summary is being written, so two closes cannot race into two
  /// model calls.
  bool _summarising = false;

  /// Turns a request in the runner's words into a validated revision, or null
  /// when none could be produced. **Proposes only** — it must not write.
  ///
  /// Null when there is nothing to adapt: a build with no plan client, or a
  /// runner with no plan.
  final Future<ChatProposal?> Function(String request)? onAdaptRequest;

  /// Turns "I did 5k in 26 minutes this morning" into a validated run to
  /// confirm. Null means the build cannot log runs from conversation, and the
  /// intent is then ignored rather than half-honoured.
  final Future<RunProposal?> Function(String request)? onLogRunRequest;

  /// Resolves "yesterday's run was actually 6k" to a validated run to confirm.
  /// Null when the day matched no run, or more than one.
  final Future<RunProposal?> Function(String request)? onEditRunRequest;

  /// Turns "I've entered Manchester on 5 April" into a validated target to
  /// confirm. Null when the build cannot change a goal from conversation, and
  /// the intent is then ignored rather than half-honoured — which is the safe
  /// half to be missing, since honouring it supersedes a plan.
  final Future<GoalProposal?> Function(String request)? onSetGoalRequest;

  /// Writes a confirmed run — added, or corrected in place. Takes the whole
  /// proposal rather than the draft, because whether there is a run to correct
  /// is what decides between the two, and only the proposal knows.
  final Future<bool> Function(RunProposal proposal)? onApplyRun;

  /// Writes an approved revision. Returns whether it was stored, so a failed
  /// write leaves the offer standing rather than pretending it took.
  final Future<bool> Function(TrainingWeek week)? onApplyRevision;

  /// Rebuilds the plan around an approved target. Returns whether it took —
  /// and the failure case matters more here than anywhere else, because a card
  /// that said "done" over a plan that did not change would leave the runner
  /// training for the wrong race with nothing on screen disagreeing.
  final Future<bool> Function(GoalProposal proposal)? onApplyGoal;

  /// What the dock draws: the messages, plus anything the app has attached to
  /// them. [messages] stays the wire view of the same list.
  final List<ChatEntry> _entries = <ChatEntry>[];
  bool _busy = false;
  bool _proposing = false;

  /// [ask] is closing the old conversation and has not sent its question yet.
  bool _opening = false;
  String? _error;
  CoachRefusal? _refusal;

  /// The question the last turn was refused on, until something else is said.
  /// Asked again as it was, it is the same question and not a second one.
  String? _refused;

  /// Counts the runners this has belonged to. Everything here that waits takes
  /// the number first, and does nothing with what it waited for once the number
  /// has moved on: the words were the last runner's, and by then the phone may
  /// have been erased and handed to somebody else (ADR-0035).
  int _runner = 0;

  bool _isStill(int runner) => runner == _runner;

  /// The transcript so far, oldest first — the wire view.
  List<ChatMessage> get messages =>
      List<ChatMessage>.unmodifiable(_entries.map((e) => e.message));

  /// The transcript as the dock shows it, proposals attached.
  List<ChatEntry> get entries => List<ChatEntry>.unmodifiable(_entries);

  /// A turn is in flight.
  bool get isBusy => _busy;

  /// What the coach is looking up for the turn in flight, or empty when it is
  /// only thinking. Set when a round is asked for, and kept until the next one
  /// or the end, because reading it takes no time and answering from it does.
  List<CoachLookup> get lookingUp => _lookingUp;
  List<CoachLookup> _lookingUp = const <CoachLookup>[];

  /// A change is being worked out. Distinct from [isBusy] because it happens
  /// *after* the reply is on screen, and the runner should see that something
  /// is still coming rather than a finished-looking answer.
  bool get isProposing => _proposing;

  /// Something is still on its way into this conversation: a reply, a change
  /// being worked out, or a question about to be sent. [ask] does nothing
  /// then, so a caller with a question keeps it for later.
  bool get isAnswering => _busy || _proposing || _opening;

  /// A user-presentable reason the last turn failed, if any. Already phrased for
  /// the runner — [CoachLimitException] carries its own wording so an allowance
  /// that has run out does not read as "something went wrong".
  String? get error => _error;

  /// Set when the last turn was refused for want of the subscription or of the
  /// runner's permission, on whichever call of the turn that came. [error] says
  /// it in words; this is for whoever can settle it, who then calls
  /// [settleRefusal].
  CoachRefusal? get refusal => _refusal;

  /// The runner has been shown what to settle, so the line saying so goes. The
  /// question stays where it was asked.
  void settleRefusal() {
    if (_refusal == null) return;
    _refusal = null;
    _error = null;
    notifyListeners();
  }

  /// Says [text] where a failed turn says why, until the next message.
  void explain(String text) {
    _error = text;
    notifyListeners();
  }

  /// Somebody else is signed in, or nobody is. Nothing said here outlives the
  /// account it was said on: not what is on screen, not a reply or a summary
  /// still on its way, not what was owed to the next summary.
  ///
  /// What is stored is left alone. It belongs to the phone's training, and
  /// [restore] picks it up again for an account that may use that.
  void accountChanged() {
    _runner++;
    _entries.clear();
    _conversationId = null;
    _lastTurnAt = null;
    _unsummarised = 0;
    _owed.clear();
    _summarising = false;
    _busy = false;
    _proposing = false;
    _opening = false;
    _lookingUp = const <CoachLookup>[];
    _error = null;
    _refusal = null;
    _refused = null;
    accountChanges.value++;
    notifyListeners();
  }

  /// Moved on by [accountChanged], for a page over the conversation that has
  /// the last account's words on it.
  final ValueNotifier<int> accountChanges = ValueNotifier<int>(0);

  /// Whether the composer should accept another message.
  bool get canSend => !_busy && !_opening;

  /// True before the first word is said either way.
  bool get isEmpty => _entries.isEmpty;

  /// Bumped when something outside the dock wants the conversation opened — a
  /// session brief handing over, say. A counter rather than a bool because the
  /// same request can be made twice and must reopen a dock the runner closed in
  /// between.
  final ValueNotifier<int> openRequests = ValueNotifier<int>(0);

  /// Opens the conversation and asks [text] — the hand-off from a surface that
  /// has said everything it can deterministically and needs judgement next, and
  /// the path a tapped suggestion takes.
  ///
  /// **Always a new session**, regardless of the window. A question the runner
  /// did not type is a question a *surface* raised — a session brief, a chip
  /// under an empty transcript, a run just finished — and it arrives with its
  /// own subject rather than as the next line of whatever was being discussed.
  /// Continuing into it is how a half-finished conversation about a sore calf
  /// becomes the context for "how has my training been going".
  ///
  /// **Never over a reply that is still coming** ([isAnswering]). Clearing the
  /// conversation then took the open question off the screen, dropped the new
  /// one, and left the answer under nothing.
  Future<void> ask(String text) async {
    openRequests.value++;
    if (isAnswering) return;
    final runner = _runner;
    _opening = true;
    try {
      await startNewSession();
    } finally {
      if (_isStill(runner)) _opening = false;
    }
    if (_isStill(runner)) await send(text);
  }

  /// Ends the current conversation and clears the dock, so the next thing said
  /// starts a new one.
  ///
  /// Folds what has been said into the rolling summary first, so a session
  /// boundary does not lose the memory of the conversation it closes. If that
  /// fold fails, the boundary still happens and those turns are simply never
  /// folded — they are still in the transcript and still reachable through
  /// recall, so the cost is a stale summary rather than lost words. A boundary
  /// that waited for a summariser to come back would be a boundary the network
  /// could veto. A fold refused for want of the runner's permission is the
  /// exception: those turns are remembered as owed ([_owed]).
  Future<void> startNewSession() async {
    final runner = _runner;
    final permitted = await _fold();
    if (!_isStill(runner)) return;
    if (_entries.isEmpty && _conversationId == null) return;
    if (_conversationId case final String id when !permitted) {
      if (_unsummarised > 0) _owed.add((id: id, turns: _unsummarised));
    }
    _entries.clear();
    _conversationId = null;
    _refused = null;
    _unsummarised = 0;
    _lastTurnAt = null;
    notifyListeners();
  }

  /// Ends the conversation if [sessionWindow] has passed since the last thing
  /// said. Returns whether it did.
  ///
  /// Called when the app comes back to the foreground. The gap is what decides,
  /// not the fact of having been away: ten seconds in the notification centre is
  /// not a new conversation, and half an hour on the school run is.
  ///
  /// **Never while an answer is on its way.** The reply would land in the
  /// conversation after, under a question that is no longer there.
  Future<bool> endStaleConversation() async {
    final last = _lastTurnAt;
    if (last == null || isAnswering) return false;
    if (_now().difference(last) <= sessionWindow) return false;
    await startNewSession();
    return true;
  }

  /// The conversations before this one, newest first — what the "previous
  /// chats" list draws.
  ///
  /// The live conversation is excluded: "previous" means previous, and it is
  /// already on screen. Empty for a build with no memory, which is a list with
  /// nothing in it rather than an error.
  Future<List<CoachConversationSummary>> pastConversations({
    int limit = 20,
  }) async {
    final memory = _memory;
    if (memory == null) return const <CoachConversationSummary>[];
    try {
      final all = await memory.conversations(limit: limit + 1);
      return <CoachConversationSummary>[
        for (final c in all)
          if (c.id != _conversationId) c,
      ].take(limit).toList();
    } catch (_) {
      return const <CoachConversationSummary>[];
    }
  }

  /// One past conversation, read back in the order it was spoken.
  ///
  /// Read-only by construction: it returns turns rather than loading them into
  /// [entries], because reopening an old conversation to write into it is the
  /// endless transcript this feature exists to end.
  Future<List<CoachTurn>> readBack(String conversationId) async {
    final memory = _memory;
    if (memory == null) return const <CoachTurn>[];
    try {
      return await memory.transcript(conversationId);
    } catch (_) {
      return const <CoachTurn>[];
    }
  }

  /// Opens the conversation **on something the coach has already said**.
  ///
  /// The dock shows the coach's latest observation — "Longest one yet." — and
  /// tapping it used to open a blank transcript, so the coach said something
  /// interesting and forgot it the moment the runner engaged. Seeding the line
  /// as the first turn means the conversation starts mid-thought, with
  /// something to reply to.
  ///
  /// Only into an empty transcript: a conversation already under way is not
  /// interrupted with an observation, and a restored one already has its own
  /// history. Persisted like any other turn, so a reply on the next launch is
  /// not stranded above the thing it replies to.
  Future<void> openWithNote(String line) async {
    openRequests.value++;
    final trimmed = line.trim();
    if (trimmed.isEmpty || _entries.isNotEmpty) return;
    _entries.add(ChatEntry(message: ChatMessage.coach(trimmed), at: _now()));
    notifyListeners();
    await _remember(CoachRole.assistant, trimmed);
  }

  @override
  void dispose() {
    // A reply can still be on its way, and has nowhere to go.
    _runner++;
    openRequests.dispose();
    accountChanges.dispose();
    super.dispose();
  }

  /// Picks up a conversation that is **still open** — one whose last turn is
  /// within [sessionWindow].
  ///
  /// This used to call `lastConversationId()` and restore whatever was last
  /// spoken in, unconditionally. That one line was the endless chat: a
  /// transcript from last Tuesday came back on Thursday, kept being appended
  /// to, and went to the model as though every word of it were current. The
  /// coach then answered *"You ran 10 km in 60 minutes yesterday"* about a run
  /// logged a week earlier — a true memory in the wrong week.
  ///
  /// The window is what keeps the good half of the old behaviour. A runner who
  /// force-quits the app and comes straight back, or who steps out to a
  /// notification, still opens on what they were saying; a runner who comes
  /// back tomorrow opens on nothing, and finds yesterday under Previous
  /// conversations. Best-effort — a memory that will not load is an empty dock,
  /// never a broken one.
  Future<void> restore() async {
    final memory = _memory;
    if (memory == null || _entries.isNotEmpty) return;
    final runner = _runner;
    try {
      final id = await memory.openConversationId(window: sessionWindow);
      if (id == null) return;
      final turns = await memory.transcript(id);
      // Something may have been said, or the runner may have gone, meanwhile.
      if (!_isStill(runner) || _entries.isNotEmpty || isAnswering) return;
      if (turns.isEmpty) return;
      _conversationId = id;
      _lastTurnAt = turns.last.at;
      // Restored turns count as already folded. The common path into a restore
      // is close the sheet (which folds), then a relaunch — re-folding them
      // would hand the summariser a copy of what it has just written, which is
      // the lossy re-encode `replaceSummary` exists to refuse. The rarer path,
      // a force-quit mid-conversation, costs one summary refresh; the words
      // themselves stay in the transcript either way.
      _unsummarised = 0;
      // Proposals are deliberately not restored. A revision offered last week
      // was validated against a week that has since been lived; re-offering it
      // would hand the runner a stale change to approve. The words stay, the
      // button does not.
      _entries.addAll(
        turns.map(
          (t) => ChatEntry(
            message: t.role == CoachRole.user
                ? ChatMessage.user(t.text)
                : ChatMessage.coach(t.text),
            at: t.at,
          ),
        ),
      );
      notifyListeners();
    } catch (_) {
      // A dock that opens empty beats one that fails to open.
    }
  }

  /// Folds what has been said since the last fold into the rolling summary.
  ///
  /// Called when the sheet closes and at a session boundary. **Idempotent and
  /// silent** — housekeeping the runner did not ask for, so a failure leaves
  /// the existing summary standing and says nothing.
  ///
  /// It no longer ends the conversation, and the distinction is the point. The
  /// sheet has several ways out and a runner who closes it and reopens it two
  /// minutes later has not changed the subject; ending the conversation there
  /// meant the visible transcript and the stored one stopped being the same
  /// thing. What ends a conversation is [startNewSession] — the window lapsing,
  /// or a surface handing over a question of its own.
  ///
  /// Only the **unfolded** turns are handed over, so folding twice in one
  /// conversation never shows the summariser a turn it has already seen. That
  /// was previously true only as a side effect of resetting the conversation
  /// id, which is exactly the thing that no longer happens here.
  ///
  /// **Nothing is sent without the runner's permission**, and this is the one
  /// place that asks: every summary goes through here, whoever ended the
  /// conversation and whatever was on screen when they did. Without it the
  /// turns stay unfolded, and are handed over once it is given again.
  Future<void> endConversation() => _fold();

  /// See [endConversation]. False when there was something to summarise and the
  /// runner's permission was missing.
  Future<bool> _fold() async {
    final memory = _memory;
    final summariser = _summariser;
    if (memory == null || summariser == null || _summarising) return true;
    final id = _conversationId;
    final covered = _unsummarised;
    final owed = _owed.length;
    final parts = <({String id, int turns})>[
      ..._owed,
      if (id != null && covered > 0) (id: id, turns: covered),
    ];
    if (parts.isEmpty) return true;

    final runner = _runner;
    _summarising = true;
    try {
      final previous = await memory.summary();
      final unfolded = <CoachTurn>[
        for (final part in parts)
          ..._last(await memory.transcript(part.id), part.turns),
      ];
      // The coach's own note opens a conversation, and with nothing said back
      // there is nothing to learn from it. The hour allows six summaries.
      if (!unfolded.any((t) => t.isUser)) return true;

      // Last, so nothing is waited for between the answer and the request.
      if (!await _permitted()) return false;
      // The yes may be the next runner's, and these are not their words.
      if (!_isStill(runner)) return true;
      final rewritten = await summariser.summarise(
        previous: previous?.text,
        transcript: <ChatMessage>[
          for (final t in unfolded)
            t.role == CoachRole.user
                ? ChatMessage.user(t.text)
                : ChatMessage.coach(t.text),
        ],
      );
      // Null means "could not rewrite" — keep what we have, and ask again.
      if (rewritten == null || !_isStill(runner)) return true;

      // An empty string is a legitimate answer meaning "nothing worth keeping".
      // It is not a reason to throw away a summary that already exists, and it
      // settles these turns: asked again, the answer would be the same.
      final text = rewritten.trim();
      if (text.isNotEmpty) {
        await memory.replaceSummary(text, turnsCovered: unfolded.length);
        if (!_isStill(runner)) return true;
      }
      _owed.removeRange(0, owed);
      // Less what was covered rather than to nothing: a reply that landed
      // while the summary was being written is not in it. And only if this is
      // still the conversation it was counted in.
      if (_conversationId == id) _unsummarised -= covered;
    } on CoachConsentRequiredException {
      // The account said no where this phone thought yes.
      return false;
    } catch (_) {
      // Silent on purpose: nothing the runner did failed.
    } finally {
      if (_isStill(runner)) _summarising = false;
    }
    return true;
  }

  /// The last [count] turns of [transcript]: the ones written since the
  /// previous fold. `skip` on a negative count is an error, so the slice is
  /// clamped rather than trusted — a prune between the append and the fold can
  /// leave the transcript shorter than the count of what was appended to it.
  static Iterable<CoachTurn> _last(List<CoachTurn> transcript, int count) {
    final from = transcript.length - count;
    return transcript.skip(from < 0 ? 0 : from);
  }

  Future<bool> _permitted() async {
    try {
      return await _maySummarise?.call() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Sends [text] and appends the coach's reply.
  Future<void> send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || !canSend) return;

    // The contract keeps "what they just said" out of the history, so the
    // transcript is captured before the new message joins it.
    final history = _answered();

    // The turn's one "now". A turn with lookups in it can outlast midnight.
    final askedAt = _now();
    final entry = ChatEntry(message: ChatMessage.user(trimmed), at: askedAt);
    // Still the last thing said, on screen and in the transcript.
    final again =
        trimmed == _refused &&
        _entries.isNotEmpty &&
        _entries.last.isUser &&
        _entries.last.text == trimmed;
    again ? _entries.last = entry : _entries.add(entry);
    final runner = _runner;
    _busy = true;
    _error = null;
    _refusal = null;
    _refused = null;
    notifyListeners();

    // Written before the call goes out, not after it comes back: a question
    // asked into a tunnel is still a question the runner asked.
    if (again) {
      _lastTurnAt = askedAt;
    } else {
      await _remember(CoachRole.user, trimmed);
    }

    CoachIntent? intent;
    try {
      // The message goes to the brief as well as to the coach: the recall tier
      // of the memory is a search, and a search needs a query.
      final brief = await _writeBrief(trimmed);
      // It would go out as whoever is signed in now.
      if (!_isStill(runner)) return;
      final client = _client;
      final answer = lookUp;
      final turn = answer != null && client is CoachLookupChatClient
          ? await (client as CoachLookupChatClient).chatWithLookups(
              brief: brief,
              history: history,
              message: trimmed,
              askedAt: askedAt,
              answer: answer,
              onLookUp: (round) {
                if (!_isStill(runner)) return;
                _lookingUp = round;
                notifyListeners();
              },
            )
          : await client.chat(brief: brief, history: history, message: trimmed);
      if (!_isStill(runner)) return;
      _entries.add(
        ChatEntry(
          message: ChatMessage.coach(turn.reply),
          at: _now(),
          lookedUp: turn.lookedUp,
        ),
      );
      await _remember(CoachRole.assistant, turn.reply);
      intent = turn.intent;
    } on CoachException catch (e) {
      if (!_isStill(runner)) return;
      _error = e.message;
      _refusal = switch (e) {
        CoachNotEntitledException() => CoachRefusal(
          CoachRefusalKind.subscription,
          trimmed,
        ),
        CoachConsentRequiredException() => CoachRefusal(
          CoachRefusalKind.permission,
          trimmed,
        ),
        _ => null,
      };
      _refused = _refusal?.question;
    } catch (_) {
      if (!_isStill(runner)) return;
      _error = 'The coach hit a problem. Please try again.';
    } finally {
      if (_isStill(runner)) {
        _busy = false;
        _lookingUp = const <CoachLookup>[];
        notifyListeners();
      }
    }

    // After the reply is on screen, not before: the runner should read what the
    // coach said and *then* see the change it is proposing.
    if (intent == null || !_isStill(runner)) return;
    if (intent.isAdaptWeek) {
      await _proposeFor(intent.request);
    } else if (intent.isLogRun) {
      await _proposeRunFor(intent.request);
    } else if (intent.isEditRun) {
      await _proposeEditFor(intent.request);
    } else if (intent.isSetGoal) {
      await _proposeGoalFor(intent.request);
    }
  }

  /// What has been said, less any question that never got an answer.
  ///
  /// A turn that failed keeps its question on screen for the runner to ask
  /// again. Sent as history too, the coach would be asked it twice.
  List<ChatMessage> _answered() => <ChatMessage>[
    for (final (i, entry) in _entries.indexed)
      if (!entry.isUser || (i + 1 < _entries.length && !_entries[i + 1].isUser))
        entry.message,
  ];

  /// Asks for a validated target and pins it to the reply that raised it.
  ///
  /// Its own method rather than a branch of [_proposeRunFor] because the
  /// refusals differ, and here they are worth saying out loud. A run that
  /// cannot be read is a small loss; a goal that cannot be read is a runner who
  /// has just told their coach they entered a race and been met with silence.
  Future<void> _proposeGoalFor(String request) async {
    final setGoal = onSetGoalRequest;
    if (setGoal == null || _entries.isEmpty) return;

    final runner = _runner;
    _proposing = true;
    notifyListeners();
    GoalProposal? proposal;
    try {
      proposal = await setGoal(request);
    } catch (_) {
      proposal = null;
    } finally {
      if (_isStill(runner)) _proposing = false;
    }
    if (!_isStill(runner)) return;

    if (proposal == null) {
      _entries.add(
        ChatEntry(
          message: const ChatMessage.coach(
            "I couldn't pin that down to a distance and a date. Tell me what "
            "you are running and when, and I'll set it up.",
          ),
          at: _now(),
        ),
      );
      notifyListeners();
      return;
    }

    final last = _entries.lastIndexWhere((e) => !e.isUser);
    if (last < 0) return;
    _entries[last] = _entries[last].withProposal(proposal);
    notifyListeners();
  }

  /// Asks for a validated correction and pins it to the reply that mentioned it.
  ///
  /// Separate from [_proposeRunFor] because the failure it has to explain is a
  /// different one: not "I could not read that as a run" but "I could not tell
  /// which run you meant", which is a question the runner can answer.
  Future<void> _proposeEditFor(String request) async {
    final edit = onEditRunRequest;
    if (edit == null || _entries.isEmpty) return;

    final runner = _runner;
    _proposing = true;
    notifyListeners();
    RunProposal? proposal;
    try {
      proposal = await edit(request);
    } catch (_) {
      proposal = null;
    } finally {
      if (_isStill(runner)) _proposing = false;
    }
    if (!_isStill(runner)) return;

    if (proposal == null) {
      _entries.add(
        ChatEntry(
          message: const ChatMessage.coach(
            "I couldn't tell which run you meant. Which day was it?",
          ),
          at: _now(),
        ),
      );
      notifyListeners();
      return;
    }

    final last = _entries.lastIndexWhere((e) => !e.isUser);
    if (last < 0) return;
    _entries[last] = _entries[last].withProposal(proposal);
    notifyListeners();
  }

  /// Asks for a validated run and pins it to the reply that mentioned it.
  ///
  /// Deliberately the same shape as [_proposeFor]: a proposal that cannot be
  /// made is said plainly rather than dropped, because the coach has just
  /// acknowledged a run and a runner who sees nothing appear will reasonably
  /// assume it was logged.
  Future<void> _proposeRunFor(String request) async {
    final log = onLogRunRequest;
    if (log == null || _entries.isEmpty) return;

    final runner = _runner;
    _proposing = true;
    notifyListeners();
    RunProposal? proposal;
    try {
      proposal = await log(request);
    } catch (_) {
      proposal = null;
    } finally {
      if (_isStill(runner)) _proposing = false;
    }
    if (!_isStill(runner)) return;

    if (proposal == null) {
      _entries.add(
        ChatEntry(
          message: const ChatMessage.coach(
            "I couldn't make that into a run. Tell me how far and how long and "
            "I'll add it.",
          ),
          at: _now(),
        ),
      );
      notifyListeners();
      return;
    }

    final last = _entries.lastIndexWhere((e) => !e.isUser);
    if (last < 0) return;
    _entries[last] = _entries[last].withProposal(proposal);
    notifyListeners();
  }

  /// Asks for a validated revision and pins it to the reply that explained it.
  Future<void> _proposeFor(String request) async {
    final adapt = onAdaptRequest;
    if (adapt == null || _entries.isEmpty) return;

    final runner = _runner;
    _proposing = true;
    notifyListeners();
    ChatProposal? proposal;
    // The validator's reason, when it had one worth repeating.
    String? refusal;
    try {
      proposal = await adapt(request);
    } on AdaptationRefused catch (e) {
      // The model produced a week and the validator would not stand behind it.
      // Falling back to the generic line here would tell a runner to rephrase
      // a request whose problem is not its wording — asked to move a session
      // to a day they said they were busy, no rewording will help.
      refusal = e.message;
    } catch (_) {
      proposal = null;
    } finally {
      if (_isStill(runner)) _proposing = false;
    }
    if (!_isStill(runner)) return;

    // Nothing valid came back. Said plainly rather than silently: the coach
    // offered a change and the runner is entitled to know it did not survive.
    if (proposal == null) {
      _entries.add(
        ChatEntry(
          message: ChatMessage.coach(
            refusal ??
                "I couldn't work that change out. Try telling me what you "
                    'want differently.',
          ),
          at: _now(),
        ),
      );
      notifyListeners();
      return;
    }

    final last = _entries.lastIndexWhere((e) => !e.isUser);
    if (last < 0) return;
    _entries[last] = _entries[last].withProposal(proposal);
    notifyListeners();
  }

  /// The runner said yes. Writes the week, then marks the offer in place so the
  /// transcript records the decision rather than losing it.
  Future<void> applyProposal(ChatEntry entry) async {
    final proposal = entry.proposal;
    if (proposal == null || !proposal.isPending) return;

    final index = _entries.indexOf(entry);
    if (index < 0) return;

    final runner = _runner;
    var stored = false;
    try {
      // Exhaustive by construction: a new kind of proposal will not compile
      // until it is given a way to be applied, which is the point of sealing
      // the type. A proposal that offered a change and then did nothing when
      // the runner tapped Apply is the failure worth making impossible.
      stored = switch (proposal) {
        ChatProposal(:final week) =>
          await (onApplyRevision?.call(week) ?? Future<bool>.value(false)),
        RunProposal() =>
          await (onApplyRun?.call(proposal) ?? Future<bool>.value(false)),
        GoalProposal() =>
          await (onApplyGoal?.call(proposal) ?? Future<bool>.value(false)),
      };
    } catch (_) {
      stored = false;
    }
    if (!_isStill(runner)) return;
    _entries[index] = _entries[index].withProposal(
      proposal.withState(stored ? ProposalState.applied : ProposalState.failed),
    );
    notifyListeners();
  }

  /// The runner said no. The offer stays in the transcript, marked — "I asked
  /// and decided against it" is part of the record.
  void declineProposal(ChatEntry entry) {
    final proposal = entry.proposal;
    if (proposal == null || !proposal.isPending) return;
    final index = _entries.indexOf(entry);
    if (index < 0) return;
    _entries[index] = _entries[index].withProposal(
      proposal.withState(ProposalState.declined),
    );
    notifyListeners();
  }

  /// Appends one turn to the stored transcript.
  ///
  /// Awaited rather than fired and forgotten: the repository contracts that the
  /// future completes once the turn is **on disk**, and that guarantee is worth
  /// the millisecond. Failures are swallowed — losing a line of history must
  /// never cost the runner their conversation.
  Future<void> _remember(CoachRole role, String text) async {
    // Stamped before the store is even consulted, and whether or not the write
    // lands: it is what the session window is measured against, and a build
    // with no database still has sessions. A coach that cannot remember should
    // not also lose the boundary that keeps last week out of this morning.
    _lastTurnAt = _now();
    final memory = _memory;
    if (memory == null) return;
    final runner = _runner;
    try {
      final id = _conversationId ??= _newConversationId();
      await memory.appendTurn(conversationId: id, role: role, text: text);
      if (_isStill(runner)) _unsummarised++;
    } catch (_) {
      // See above.
    }
  }

  /// The brief, or an empty one if it could not be written.
  ///
  /// A brief is context, not a precondition. Failing the whole turn because the
  /// plan store hiccuped would take the coach away at the moment a runner is
  /// most likely to be asking about it; the model simply answers with less.
  Future<String> _writeBrief(String message) async {
    try {
      return await _brief(message);
    } catch (_) {
      return '';
    }
  }
}
