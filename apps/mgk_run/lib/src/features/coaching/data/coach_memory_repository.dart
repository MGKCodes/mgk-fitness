import '../domain/coach_memory.dart';
import 'coach_memory_store.dart';

/// The coach's memory, as the rest of the app sees it.
///
/// Memory is **tiered**: a small rolling [summary] that is always loaded, and
/// the verbatim transcript that is stored but only read when something is
/// looked up ([transcript], [recall]).
///
/// **Offline-first (CLAUDE.md rule 1):** every read and every write goes to the
/// local [CoachMemoryStore] first and completes there. [CoachMemoryMirror] is
/// then poked best-effort; a failed or absent mirror can never fail a write or
/// block a read, so the coach still remembers the runner in a tunnel.
///
/// **Special-category data (rule 6):** a transcript holds the runner's own
/// words about their body. Nothing here logs, and the mirror's failures are
/// swallowed silently rather than reported with context that would carry
/// message text.
class CoachMemoryRepository {
  CoachMemoryRepository({
    required CoachMemoryStore store,
    CoachMemoryMirror? mirror,
    CoachMemoryRecall? recall,
    this.retention = const CoachMemoryRetention(),
    DateTime Function() now = DateTime.now,
  }) : _store = store,
       _mirror = mirror,
       _recall = recall ?? KeywordRecall(store),
       _now = now;

  final CoachMemoryStore _store;
  final CoachMemoryMirror? _mirror;
  final CoachMemoryRecall _recall;
  final DateTime Function() _now;

  /// How much transcript is kept. Applied on every append — see
  /// [CoachMemoryRetention] for why both bounds exist.
  final CoachMemoryRetention retention;

  /// Counts the runners this has remembered for, as `PlanRepository` does.
  int _runner = 0;

  /// The account on this phone has changed, or gone, and nothing more of what
  /// was being mirrored for it is started: the prune after a turn waits for the
  /// turn to go up, and by then would be of somebody else's memory.
  void accountChanged() => _runner++;

  // --- the always-loaded tier -------------------------------------------------

  /// What the coach remembers about this runner, or null if it has not written
  /// a summary yet.
  ///
  /// Local only — no network — because this is loaded into the context of every
  /// coach turn and must not be able to hang one.
  Future<CoachSummary?> summary() => _store.loadSummary();

  /// **Replaces** the summary with a freshly generated one.
  ///
  /// Named `replace`, not `update`, because that is the whole design: a summary
  /// is regenerated from source and overwritten. There is deliberately no way
  /// to append to it — appending would make each version a lossy re-encode of a
  /// lossy re-encode, drifting with nothing to diff against.
  ///
  /// [model] should be the `COACH_MODEL` that produced [text], so a summary
  /// that turns out to be wrong can be traced to the model and moment that
  /// wrote it.
  Future<CoachSummary> replaceSummary(
    String text, {
    String? model,
    int turnsCovered = 0,
  }) async {
    final runner = _runner;
    final summary = CoachSummary(
      text: text,
      updatedAt: _now(),
      model: model,
      turnsCovered: turnsCovered,
    );
    await _store.saveSummary(summary);
    await _uploadSummary(runner, (mirror, sent) async {
      final change = await _store.unsentSummary();
      final latest = await _store.loadSummary();
      if (change == null || latest == null) return;
      await mirror.pushSummary(latest);
      await sent(change);
    });
    return summary;
  }

  // --- the transcript ---------------------------------------------------------

  /// Appends a turn to [conversationId]'s transcript, creating the conversation
  /// if this is its first turn.
  ///
  /// The returned future completes only once the turn is **on disk**, so a
  /// force-quit straight after sending keeps it. [kind] labels the conversation
  /// (`intake` | `check_in` | `adaptation` | `coach`) and applies only when it
  /// is created — it never relabels an existing conversation.
  ///
  /// Retention is applied here, in the same call, rather than by a sweep
  /// somewhere else: pruning that only runs if something remembers to schedule
  /// it is how a table of health data quietly becomes unbounded.
  Future<CoachTurn> appendTurn({
    required String conversationId,
    required CoachRole role,
    required String text,
    String kind = coachConversationKindDefault,
  }) async {
    final runner = _runner;
    final turn = await _store.appendTurn(
      conversationId: conversationId,
      role: role,
      text: text,
      kind: kind,
      at: _now(),
    );
    await _store.prune(retention, now: _now());
    await _bestEffort(runner, () => _mirror?.pushTurn(turn, kind: kind));
    await _pushPrune(runner);
    return turn;
  }

  /// The conversation still open at [window], or null when the last thing said
  /// is older than that.
  ///
  /// **This is the session boundary** (ADR-0025). It replaces an unconditional
  /// `lastConversationId()`, which is what the dock used to restore on launch —
  /// so a conversation from last Tuesday was picked back up on Thursday and the
  /// coach read week-old context as current. It once answered *"You ran 10 km
  /// in 60 minutes yesterday"* about a run logged a week earlier, which was a
  /// true memory placed in the wrong week rather than an invention. The
  /// unconditional version is deliberately gone rather than kept alongside
  /// this one: two ways to answer "which conversation?" is how the wrong one
  /// gets reached for again.
  ///
  /// A gap, not a lifecycle event. One rule covers a cold start and a trip to
  /// the home screen, and a runner who checks a notification and comes back in
  /// ten seconds keeps their conversation. Derived from the turns rather than
  /// stored as a pointer — a pointer is one more thing that can disagree with
  /// the table it points into, and the answer is one row deep. Local only:
  /// restoring the dock must not wait on a network.
  Future<String?> openConversationId({
    Duration window = coachSessionWindow,
  }) async {
    final recent = await _store.recentTurns(limit: 1);
    if (recent.isEmpty) return null;
    final last = recent.first;
    return _now().difference(last.at) > window ? null : last.conversationId;
  }

  /// The conversations spoken in most recently, newest first — the "previous
  /// chats" list.
  ///
  /// Sessions mean the dock no longer opens on last week's transcript, so this
  /// is where last week's transcript went. Local only, and bounded: the coach's
  /// memory is pruned to a rolling window ([CoachMemoryRetention]), so this
  /// lists what is kept rather than everything ever said.
  Future<List<CoachConversationSummary>> conversations({int limit = 20}) =>
      _store.recentConversations(limit: limit);

  /// A conversation's turns, in the order they were spoken. Local only.
  Future<List<CoachTurn>> transcript(String conversationId) =>
      _store.loadTurns(conversationId);

  /// The turns most relevant to [query], most relevant first — the "read it
  /// only when asked" half of tiered memory.
  ///
  /// Delegates to the injected [CoachMemoryRecall]. Today that is
  /// [KeywordRecall] and the matching is a word count; swapping in semantic
  /// search means passing a different `recall` to this constructor and changes
  /// nothing here and nothing in any caller.
  Future<List<CoachTurn>> recall(String query, {int limit = 8}) =>
      _recall.search(query, limit: limit);

  /// Sends the mirror what it is missing: a push that failed or was closed
  /// over, or everything, after a spell with backup turned off.
  ///
  /// For the runner here when it is called, and only once the memory on the
  /// phone is known to be theirs (ADR-0035). Never throws.
  Future<void> catchUp() {
    final runner = _runner;
    return _uploadSummary(
      runner,
      (mirror, sent) => mirror.catchUp(() async {
        final change = await _store.unsentSummary();
        final summary = await _store.loadSummary();
        final turns = await _store.recentTurns(
          limit: retention.maxTurns ?? 0x7fffffff,
        );
        // Pruning runs when something is said, so the phone can hold a turn
        // the server was right to let go of.
        final old = retention.victims(turns, _now()).toSet();
        final kept = <CoachTurn>[
          for (final turn in turns)
            if (!old.contains(turn)) turn,
        ];
        final conversations = kept.isEmpty
            ? const <CoachConversationSummary>[]
            : await _store.recentConversations(limit: turns.length);
        if (runner != _runner || (summary == null && kept.isEmpty)) return null;
        return MemoryOnPhone(
          summary: summary,
          unsentSummary: change,
          conversations: conversations,
          turns: kept,
        );
      }, summarySent: sent),
    );
  }

  /// How many uploads that may write the summary are on their way.
  int _summaryUploads = 0;

  /// Whether two of them have been at once since there were last none.
  bool _summaryCrossed = false;

  /// Runs an upload that may write the summary.
  ///
  /// **Two at once can land in either order**, and an older summary landing
  /// last would replace a newer one. So one that set off beside another settles
  /// nothing, and when the last of them is back the summary is looked at again.
  Future<void> _uploadSummary(
    int runner,
    Future<void> Function(
      CoachMemoryMirror mirror,
      Future<void> Function(int change) sent,
    )
    upload,
  ) async {
    final mirror = _mirror;
    if (mirror == null) return;
    final alone = _summaryUploads++ == 0;
    if (!alone) _summaryCrossed = true;
    await _bestEffort(
      runner,
      () => upload(mirror, (change) async {
        if (alone) await _store.summarySent(change);
      }),
    );
    if (--_summaryUploads > 0 || !_summaryCrossed) return;
    _summaryCrossed = false;
    if (runner == _runner) await catchUp();
  }

  // --- mirror: best effort, never load-bearing --------------------------------

  /// Re-applies the retention window on the server.
  ///
  /// Unconditional, not "only when the local prune removed something" — that is
  /// what makes it self-healing. A prune that happened while the device was
  /// offline removes nothing locally next time, so a conditional push would
  /// leave the server holding transcript rows the device erased months ago.
  Future<void> _pushPrune(int runner) async {
    final olderThan = retention.cutoff(_now());
    if (olderThan == null) return;
    await _bestEffort(runner, () => _mirror?.pushPrune(olderThan: olderThan));
  }

  /// Runs a mirror push, swallowing anything it throws. The local write has
  /// already committed, so a dead network is not an error the runner needs to
  /// see. Deliberately silent — the coach's memory is health data and
  /// CLAUDE.md rule 6 forbids logging it.
  Future<void> _bestEffort(int runner, Future<void>? Function() push) async {
    if (runner != _runner) return;
    try {
      await push();
    } catch (_) {
      // Ignored on purpose — see above.
    }
  }
}
