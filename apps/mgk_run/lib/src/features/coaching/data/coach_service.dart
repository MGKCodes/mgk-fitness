import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

export 'coach_errors.dart';

import '../domain/ai_consent.dart';
import '../domain/coach_lookup.dart';
import '../domain/coach_lookup_answers.dart' show lookupUnreadable;
import '../domain/intake_conversation.dart';
import '../domain/intake_slots.dart';
import '../domain/runner_profile.dart';
import '../domain/stored_plan.dart';
import '../domain/training_plan.dart';
import '../domain/week_progress.dart';
import 'ai_consent_factory.dart';
import 'coach_errors.dart';
import 'coach_client.dart';
import '../../history/domain/run_draft.dart';
import 'coach_mappers.dart';
import 'plan_client.dart';
import 'plan_mappers.dart';

/// The single client-side entry point to the AI coach. Every call goes to the
/// `coach` Edge Function, authenticated with the user's Supabase session — the
/// provider key lives only on the server (docs/decisions/0007). The function
/// returns a structured proposal; the caller re-validates before using it.
///
/// Implements every seam: [CoachClient] (conversational intake),
/// [CoachChatClient] (the open conversation) and [WeekAwarePlanClient] — which
/// is [PlanClient] (skeleton/week generation) plus the adaptation call that
/// knows what the runner has already done this week.
class CoachService
    implements
        CoachClient,
        CoachChatClient,
        CoachLookupChatClient,
        CoachSummariseClient,
        CoachLogRunClient,
        CoachEditRunClient,
        CoachSetGoalClient,
        WeekAwarePlanClient {
  CoachService({
    SupabaseClient? client,
    AiConsentStore? consent,
    DateTime Function()? now,
  }) : this._(client ?? Supabase.instance.client, consent, now ?? DateTime.now);

  CoachService._(
    SupabaseClient client,
    AiConsentStore? consent,
    DateTime Function() now,
  ) : _client = client,
      _consent = consent ?? createAiConsentStore(client: client),
      _now = now;

  final SupabaseClient _client;

  /// The phone's clock, in the phone's zone. Injectable like every other clock
  /// in the app; see [_dayFields] for what it is sent for.
  final DateTime Function() _now;

  /// Whether the signed-in runner has agreed to their training going to the
  /// AI provider. Asked before **every** request, on every surface, and
  /// nothing is built or sent without a yes -- see [_requireConsent].
  ///
  /// Defaults to the account's own answer, read for the same client the
  /// request would go out on.
  final AiConsentStore _consent;

  /// Debug-only: the model this build asks the coach to use, or null to let the
  /// server decide. Set from the Settings model picker (`lib/src/dev/`).
  ///
  /// A static rather than a constructor argument because it is switched at
  /// runtime from a leaf of Settings, while the services that read it are built
  /// in several places (the shell, the plan orchestrator, the preview harness).
  /// Threading it through all of them to serve a debug tool would put dev
  /// plumbing in the signature of production code.
  ///
  /// Sending it is harmless on its own: the function honours a named model only
  /// when it appears in `COACH_MODEL_ALLOWLIST`, and ignores the field entirely
  /// when that secret is unset. The `kDebugMode` guard below is the second lock
  /// — a release build never sends the field at all, so a shipped app can never
  /// be the thing choosing what an account pays per token.
  static String? debugModelOverride;

  /// What day it is **where the runner is**, sent with every request.
  ///
  /// The function worked out "today" in UTC, so a runner in New York asking
  /// at 9pm, or one in Sydney at 7am, was answered about the wrong day -- a
  /// session "tomorrow" that was today, a run "yesterday" that was this
  /// morning. The phone is the only party that knows the runner's zone, so it
  /// says: the local date, and the offset that produced it, in minutes east of
  /// UTC. A server that ignores unknown fields is unaffected until it reads
  /// them.
  Map<String, dynamic> get _dayFields => _dayFieldsAt(_now());

  static Map<String, dynamic> _dayFieldsAt(DateTime now) => <String, dynamic>{
    'local_date': isoDate(now),
    'utc_offset_minutes': now.timeZoneOffset.inMinutes,
  };

  /// The model field to merge into a request body, if any.
  static Map<String, dynamic> get _modelField {
    final id = debugModelOverride;
    if (!kDebugMode || id == null || id.isEmpty) {
      return const <String, dynamic>{};
    }
    return <String, dynamic>{'model': id};
  }

  /// One onboarding turn: send the running slot state and the conversation so
  /// far, get back the coach's reply and the slots it extracted this turn. The
  /// caller merges the extraction into its [IntakeSlots] and decides when the
  /// conversation is done — the model never holds the slot state.
  @override
  Future<IntakeTurn> intake({
    required IntakeSlots slots,
    required List<IntakeMessage> history,
  }) async => intakeTurnFromResponse(
    await _invokeConversation(<String, dynamic>{
      'surface': 'intake',
      // This build hangs answers to tap under a question, so the coach is
      // asked to say which one it asked. An app that does not send this is
      // answered as it always was.
      'ready_answers': true,
      'slots': intakeSlotsToContext(slots),
      'missing': slots.missingRequired.toList(),
      'history': <Map<String, String>>[
        for (final m in history) {'role': m.role, 'text': m.text},
      ],
    }),
  );

  /// One turn of the open conversation.
  ///
  /// The brief is prose, not a struct — see `CoachBrief`. The history omits
  /// [message] because the contract keeps "what they just said" separate from
  /// "what has been said".
  @override
  Future<ChatTurn> chat({
    required String brief,
    required List<ChatMessage> history,
    required String message,
  }) async => chatTurnFromResponse(
    await _invokeConversation(<String, dynamic>{
      'surface': 'chat',
      'brief': brief,
      'history': <Map<String, String>>[
        for (final m in history) {'role': m.role, 'text': m.text},
      ],
      'message': message,
    }),
  );

  /// How long a whole turn may take, lookups and all, from the runner's message.
  ///
  /// The server's figure (README, "How long to wait"): a turn can be three
  /// calls, and three slow ones in a row are not mended by waiting longer.
  static const Duration turnTimeout = Duration(seconds: 120);

  /// How long to wait before asking again, when the server said it could not
  /// check the allowance just now.
  static const Duration retryPause = Duration(seconds: 2);

  static const String _signedOut = 'Please sign in again to use the coach.';

  static const String _tooSlow =
      'Your coach is taking longer than it should. Try again.';

  /// One turn in which the coach may ask this phone for more.
  ///
  /// The contract is the "Lookups" section of
  /// `supabase/functions/coach/README.md`. The server keeps nothing between
  /// calls, so each one is the first body again, unchanged, with every round
  /// answered so far.
  @override
  Future<ChatTurn> chatWithLookups({
    required String brief,
    required List<ChatMessage> history,
    required String message,
    required DateTime askedAt,
    required LookupAnswerer answer,
    void Function(List<CoachLookup> round)? onLookUp,
  }) {
    // Writing the brief took some of it. Clamped, because a phone's clock can
    // be set while somebody waits.
    final spent = _now().difference(askedAt);
    final left = spent.isNegative
        ? turnTimeout
        : spent > turnTimeout
        ? Duration.zero
        : turnTimeout - spent;

    // Giving up does not stop the call in hand: it finishes on the server and
    // is counted. What it does stop is another being made.
    var over = left == Duration.zero;
    return _lookupTurn(
      body: <String, dynamic>{
        'surface': 'chat',
        'brief': brief,
        'history': <Map<String, String>>[
          for (final m in history) {'role': m.role, 'text': m.text},
        ],
        'message': message,
        'can_look_up': CoachLookup.names,
        ..._dayFieldsAt(askedAt),
        ..._modelField,
      },
      today: askedAt,
      answer: answer,
      onLookUp: onLookUp,
      isOver: () => over,
    ).timeout(
      left,
      onTimeout: () {
        over = true;
        throw const CoachException(_tooSlow);
      },
    );
  }

  Future<ChatTurn> _lookupTurn({
    required Map<String, dynamic> body,
    required DateTime today,
    required LookupAnswerer answer,
    required void Function(List<CoachLookup> round)? onLookUp,
    required bool Function() isOver,
  }) async {
    final asked = <List<CoachLookup>>[];
    // What was there to look at, of those.
    final looked = <CoachLookup>{};
    final answered = <List<Map<String, Object>>>[];
    var sent = false;
    // The brief is this account's, and so is the permission it goes under.
    final account = _client.auth.currentUser?.id;
    // One in the whole turn, not one a call: each is another call against the
    // runner's allowance.
    var resent = false;

    while (true) {
      final Map<String, dynamic> data;
      final List<CoachLookup>? round;
      if (_client.auth.currentUser?.id != account) {
        throw const CoachException(_signedOut);
      }
      try {
        data = await _converse(<String, dynamic>{
          ...body,
          if (answered.isNotEmpty) 'looked_up': answered.toList(),
        }, isOver: isOver);
        sent = true;
        round = _roundIn(data, answered: asked);
      } on CoachConsentRequiredException {
        throw CoachConsentRequiredException(partWay: sent);
      } on _CoachFailure catch (e) {
        sent = true;
        if (resent || e.again == _Again.no) rethrow;
        resent = true;
        switch (e.again) {
          case _Again.no || _Again.now:
            break;
          case _Again.afterAPause:
            await Future<void>.delayed(retryPause);
          case _Again.afterSigningIn:
            try {
              await _client.auth.refreshSession();
            } catch (_) {
              throw e; // The sign-in is what is wrong, and it says so.
            }
        }
        continue;
      }

      if (round == null) {
        final turn = chatTurnFromResponse(data);
        return ChatTurn(
          reply: turn.reply,
          intent: turn.intent,
          lookedUp: _usedIn(data, looked: looked),
        );
      }
      if (isOver()) throw const CoachException(_tooSlow);

      onLookUp?.call(round);
      final answers = <Map<String, Object>>[];
      for (final lookup in round) {
        LookupAnswer found;
        try {
          found = await answer(lookup, today);
        } catch (_) {
          // Its contract is not to throw.
          found = const LookupAnswer(lookupUnreadable, looked: false);
        }
        if (found.looked) looked.add(lookup);
        answers.add(<String, Object>{...lookup.toJson(), 'text': found.text});
      }
      asked.add(round);
      answered.add(answers);
    }
  }

  /// The round [data] asks for, or null when it is the end of the turn.
  ///
  /// Something the app will not answer, a third round, and an answer with
  /// neither a reply nor a round in it are all the same thing: an answer that
  /// is not the contract. They are treated as the server treats its own
  /// (`502 coach_malformed`), which may be asked again once.
  static List<CoachLookup>? _roundIn(
    Map<String, dynamic> data, {
    required List<List<CoachLookup>> answered,
  }) {
    final raw = data['look_up'];
    if (raw == null || (raw is List && raw.isEmpty)) {
      final reply = data['reply'];
      if (reply is String && reply.trim().isNotEmpty) return null;
      throw const _CoachFailure(_problem, _Again.now);
    }
    final round = lookupRoundFrom(raw, answered: answered);
    if (round == null) throw const _CoachFailure(_problem, _Again.now);
    return round;
  }

  /// What the final answer says the coach was given. Only what this turn
  /// [looked] at: the runner is about to be told so.
  static List<CoachLookup> _usedIn(
    Map<String, dynamic> data, {
    required Set<CoachLookup> looked,
  }) {
    final raw = data['looked_up'];
    if (raw is! List) return const <CoachLookup>[];
    return <CoachLookup>{
      for (final entry in raw) ?CoachLookup.fromJson(entry),
    }.where(looked.contains).toList();
  }

  @override
  Future<String?> summarise({
    String? previous,
    required List<ChatMessage> transcript,
  }) async {
    // The *swallowing* invoker, deliberately. Summarising is housekeeping the
    // runner never asked for; a failure means the existing memory stands, and
    // there is nobody to show an error to.
    final data = await _invokeSurface('summarise', <String, dynamic>{
      if (previous != null && previous.isNotEmpty) 'previous': previous,
      'transcript': <Map<String, String>>[
        for (final m in transcript) {'role': m.role, 'text': m.text},
      ],
    });
    final summary = data?['summary'];
    return summary is String ? summary : null;
  }

  /// Reads a run out of what the runner said, as a draft to confirm.
  ///
  /// Returns null when nothing usable came back — a swallowing call, like
  /// [summarise], because the coach has already replied and the runner is not
  /// waiting on an error. The caller says so in the transcript instead.
  ///
  /// **The draft is not checked here.** `RunDraft.issues` is the check, and it
  /// runs where the result is shown: a run that fails validation must be
  /// refused in front of the runner rather than silently dropped, or the coach
  /// appears to have logged something it did not.
  @override
  Future<RunDraft?> logRun(String request) async {
    final data = await _invokeSurface('log_run', <String, dynamic>{
      'request': request,
    });
    return data == null ? null : runDraftFromResponse(data);
  }

  /// Reads a correction out of what the runner said.
  ///
  /// Swallowing like [logRun]: the coach has already replied, so a failure is
  /// said in the transcript rather than thrown. Which run this refers to is not
  /// resolved here — that needs the runner's recent runs, which live in the
  /// shell, and refusing an ambiguous day is the caller's job.
  @override
  Future<RunCorrection?> editRun(String request) async {
    final data = await _invokeSurface('edit_run', <String, dynamic>{
      'request': request,
    });
    return data == null ? null : runCorrectionFromResponse(data);
  }

  /// What the runner said about their target.
  ///
  /// Swallowing like the other two extractors: nothing usable back means no
  /// card, and the reply the coach already gave still stands. The refusal that
  /// matters for this surface is not here anyway — it is `GoalDraft`, in front
  /// of the runner, because what this returns can supersede a whole block.
  @override
  Future<GoalChange?> setGoal(String request) async {
    final data = await _invokeSurface('set_goal', <String, dynamic>{
      'request': request,
    });
    return data == null ? null : goalChangeFromResponse(data);
  }

  /// Invokes a **conversational** surface, where a failure is the runner's
  /// problem to see rather than something to retry behind their back.
  ///
  /// The opposite of [_invokeSurface]: generation can fall back on a
  /// deterministic plan, so it swallows failures and returns null. A turn of
  /// conversation has no fallback — silence in a chat is indistinguishable from
  /// being ignored — so everything here throws a message the UI can print.
  /// How long one call to the coach may take before it counts as failed.
  ///
  /// **Nothing on this path had a deadline.** The plan reveal sets
  /// `canPop: false` for the whole of its build -- correctly, there is nothing
  /// behind it to go back to -- and its only exits are the buttons on the
  /// failed and revealed states. Both need the call to *return*. A provider
  /// that accepted the connection and then said nothing produced neither, and
  /// the screen it stranded the runner on had no way out at all.
  ///
  /// Its own comment called that screen "never a dead end". This is what makes
  /// that true.
  static const Duration requestTimeout = Duration(seconds: 90);

  Future<Map<String, dynamic>> _invokeConversation(Map<String, dynamic> body) =>
      _converse(<String, dynamic>{...body, ..._dayFields, ..._modelField});

  /// One call of a conversation, with a body that is already whole.
  ///
  /// [isOver] is asked last thing before sending: a turn that has been given up
  /// on sends nothing more.
  Future<Map<String, dynamic>> _converse(
    Map<String, dynamic> body, {
    bool Function()? isOver,
  }) async {
    await _requireConsent();
    if (isOver?.call() ?? false) throw const CoachException(_tooSlow);
    final Object? data;
    try {
      final res = await _client.functions
          .invoke('coach', body: body)
          .timeout(requestTimeout);
      data = res.data;
    } on TimeoutException {
      // Surfaced rather than swallowed. The plan reveal blocks the back gesture
      // for the whole of its build, and its failure state is the only way off
      // that screen -- so a provider that goes quiet has to reach it.
      throw const _CoachFailure(_tooSlow, _Again.now);
    } on FunctionException catch (e) {
      // Non-2xx from the function; its body (with `error`) rides on `details`.
      throw await _refusalFrom(e.details, status: e.status);
    }

    if (data is! Map<String, dynamic>) {
      throw const _CoachFailure(
        'The coach returned an unexpected response.',
        _Again.now,
      );
    }
    if (data['error'] != null) throw await _refusalFrom(data);
    return data;
  }

  /// A refusal as what the caller is to do about it. The two the runner has to
  /// settle, and the limit, keep types of their own.
  Future<CoachException> _refusalFrom(Object? details, {int? status}) async {
    await _throwIfConsentRefused(details);
    _throwIfNotEntitled(details);
    final limit = _limitFrom(details);
    if (limit != null) return limit;
    final code = _codeFrom(details);
    return _CoachFailure(_messageForError(code), _againAfter(code, status));
  }

  /// The table in README, "When a call fails in the middle of a turn".
  static _Again _againAfter(String? code, int? status) => switch (code) {
    'coach_upstream' || 'coach_empty' || 'coach_malformed' => _Again.now,
    'coach_unavailable' => _Again.afterAPause,
    'coach_not_configured' => _Again.no,
    'unauthorized' => _Again.afterSigningIn,
    // The platform's own refusals carry no code of ours.
    _ when status == 401 => _Again.afterSigningIn,
    _ when status != null && status >= 500 => _Again.now,
    _ => _Again.no,
  };

  @override
  Future<PlanSkeleton?> proposeSkeleton({
    required RunnerProfile profile,
    List<String> violations = const <String>[],
  }) async {
    final data = await _invokeSurface('skeleton', <String, dynamic>{
      'profile': <String, dynamic>{
        ...runnerProfileToJson(profile),
        // The function puts the whole profile in front of the model, so the
        // length the validator will insist on goes with it.
        ...planLengthToJson(profile, comingMondayFrom(_now())),
        ...longRunShareToJson(profile),
      },
      'violations': violations,
    });
    return data == null ? null : planSkeletonFromJson(data);
  }

  @override
  Future<TrainingWeek?> proposeWeek({
    required SkeletonWeek slot,
    required RunnerProfile profile,
    List<String> violations = const <String>[],
    int? raceWeekday,
  }) async {
    final data = await _invokeSurface('week', <String, dynamic>{
      'slot': skeletonWeekToJson(slot),
      'profile': <String, dynamic>{
        ...runnerProfileToJson(profile),
        ...longRunShareToJson(profile),
      },
      'violations': violations,
      // Omitted rather than sent as null: the surface tests for a number, and
      // a key present but empty is a third state nobody wants to reason about.
      'race_weekday': ?raceWeekday,
    });
    return data == null
        ? null
        : trainingWeekFromJson(data, skeletonIndex: slot.index);
  }

  @override
  Future<TrainingWeek?> proposeAdaptation({
    required TrainingWeek week,
    required SkeletonWeek slot,
    required RunnerProfile profile,
    required String request,
  }) => _adapt(week: week, slot: slot, profile: profile, request: request);

  @override
  Future<TrainingWeek?> proposeRefit({
    required TrainingWeek week,
    required SkeletonWeek slot,
    required RunnerProfile profile,
    required String request,
    required WeekAsRun soFar,
  }) => _adapt(
    week: week,
    slot: slot,
    profile: profile,
    request: request,
    soFar: soFar,
  );

  /// The `adapt` surface. One body builder for both calls, because they are the
  /// same request with one more fact in it.
  Future<TrainingWeek?> _adapt({
    required TrainingWeek week,
    required SkeletonWeek slot,
    required RunnerProfile profile,
    required String request,
    WeekAsRun? soFar,
  }) async {
    final data = await _invokeSurface('adapt', <String, dynamic>{
      'week': trainingWeekToJson(week),
      'slot': skeletonWeekToJson(slot),
      'profile': runnerProfileToJson(profile),
      'request': request,
      // Sent only when there is something to say, the same shape as
      // `race_weekday` on the `week` surface: the surface tests for the key's
      // presence, and a key that is present but describes a week nothing has
      // happened in is a third state nobody wants to reason about — least of
      // all a model being asked what to leave alone.
      if (soFar != null && soFar.hasHistory)
        'week_so_far': weekAsRunToJson(soFar),
    });
    return data == null
        ? null
        : trainingWeekFromJson(data, skeletonIndex: slot.index);
  }

  /// Invokes a generation surface, returning the parsed JSON object or null on
  /// any failure (network, function error, non-map). The orchestrator treats
  /// null as a failed attempt and retries or falls back — generation never
  /// throws at the runner.
  ///
  /// The one exception is the runner's own rate limit or spend cap, which throws
  /// [CoachLimitException]. Collapsing that into null would both hide the reason
  /// from the runner and burn a retry on a request certain to be refused again.
  Future<Map<String, dynamic>?> _invokeSurface(
    String surface,
    Map<String, dynamic> payload,
  ) async {
    // Thrown rather than collapsed into null, like the two refusals below:
    // null means "use the deterministic path", and a missing permission is
    // not a model that failed. The generation callers still fall back, and
    // the fallback is built on the phone, so nothing leaves either way.
    await _requireConsent();
    try {
      final res = await _client.functions
          .invoke(
            'coach',
            body: <String, dynamic>{
              'surface': surface,
              ...payload,
              ..._dayFields,
              ..._modelField,
            },
          )
          .timeout(requestTimeout);
      final data = res.data;
      if (data is Map<String, dynamic> && data['error'] == null) return data;
      await _throwIfConsentRefused(data);
      _throwIfNotEntitled(data);
      final limit = _limitFrom(data);
      if (limit != null) throw limit;
      return null;
    } on TimeoutException {
      // This invoker's contract is "null means fall back to the deterministic
      // path", and a hung provider is exactly that case.
      return null;
    } on FunctionException catch (e) {
      await _throwIfConsentRefused(e.details);
      _throwIfNotEntitled(e.details);
      final limit = _limitFrom(e.details);
      if (limit != null) throw limit;
      return null;
    }
  }

  /// Refuses to send anything the runner has not agreed to send.
  ///
  /// **Here, at the one place every request passes, rather than at the screens
  /// that open the coach.** The screens ask first, and there are more of them
  /// than there were doors into the paid half when six of those went ungated
  /// for a month (see `_askCoach`). A check at each caller holds until the
  /// next caller; this one holds for all of them, including the background
  /// ones -- a summary written as the sheet closes, a week filled in ahead.
  ///
  /// A store that cannot answer is a no.
  Future<void> _requireConsent() async {
    bool granted;
    try {
      granted = await _consent.isGranted();
    } catch (_) {
      granted = false;
    }
    if (!granted) throw const CoachConsentRequiredException();
  }

  /// The server's half of [_requireConsent]: its `403 consent_required`, thrown
  /// as the same exception, so every caller treats it the way it already
  /// treats the phone's own refusal.
  ///
  /// It used to fall through to "The coach hit a problem", or on a generation
  /// surface to a quiet deterministic week, neither of which tells the runner
  /// that the answer is a question. The store is told first, so the next
  /// door into the coach asks it.
  Future<void> _throwIfConsentRefused(Object? details) async {
    if (_codeFrom(details) != 'consent_required') return;
    try {
      await _consent.refusedByAccount();
    } catch (_) {
      // Its contract is not to throw; the refusal is what matters here.
    }
    throw const CoachConsentRequiredException();
  }

  /// Turns the function's 402 into something the UI can render as a door.
  ///
  /// Collapsing it into `null` would send every caller down its "the model
  /// failed, use the deterministic path" branch, and an unentitled runner would
  /// get a silently degraded app instead of being told what it costs.
  static void _throwIfNotEntitled(Object? details) {
    if (_codeFrom(details) == 'not_entitled') {
      throw const CoachNotEntitledException();
    }
  }

  static String? _codeFrom(Object? details) {
    if (details is Map && details['error'] != null) {
      return details['error'].toString();
    }
    return null;
  }

  /// A [CoachLimitException] when the body is one of the function's two limit
  /// refusals, else null. See supabase/functions/coach — the contract is
  /// `{error, scope, retry_after_seconds}` on a 429.
  static CoachLimitException? _limitFrom(Object? details) {
    if (details is! Map) return null;
    final code = details['error']?.toString();
    if (code != 'rate_limited' && code != 'spend_cap_reached') return null;
    final retry = details['retry_after_seconds'];
    return CoachLimitException(
      scope: details['scope']?.toString() ?? code!,
      retryAfterSeconds: retry is num ? retry.round() : null,
      spendCapped: code == 'spend_cap_reached',
    );
  }

  static String _messageForError(Object? code) {
    switch (code) {
      case 'refused':
        return 'The coach could not work with that. Try rephrasing.';
      case 'coach_not_configured':
        return 'The coach is not set up yet.';
      case 'unauthorized':
        return _signedOut;
      case 'not_entitled':
        // Belt and braces: `_throwIfNotEntitled` should have caught this before
        // any caller reaches here, and a wrong message on a paywall is worse
        // than a wrong message on a fault.
        return const CoachNotEntitledException().message;
      case 'consent_required':
        // Belt and braces, as above, for `_throwIfConsentRefused`.
        return const CoachConsentRequiredException().message;
      default:
        return _problem;
    }
  }

  static const String _problem = 'The coach hit a problem. Please try again.';
}

/// Whether the same request may be sent again without the runner asking.
enum _Again { no, now, afterAPause, afterSigningIn }

/// A failure that knows whether to try again. Outside this file it is a
/// [CoachException] like any other.
class _CoachFailure extends CoachException {
  const _CoachFailure(super.message, this.again);

  final _Again again;
}
