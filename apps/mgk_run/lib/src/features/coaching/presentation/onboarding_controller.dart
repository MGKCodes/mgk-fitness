import 'package:flutter/foundation.dart';

import '../data/coach_client.dart';
import '../data/coach_service.dart';
import '../domain/intake_conversation.dart';
import '../domain/intake_slots.dart';
import '../domain/plan_shape.dart';
import 'plan_answers.dart';

/// Drives the slot-filling onboarding conversation. **Dart owns the slot
/// state** (onboarding.md): each turn the coach returns extracted slots, which
/// are merged in here; Dart decides what is still missing, when the intake is
/// complete, and when the turn cap has been hit. The model never holds state.
///
/// **The answers live here from the first question to the plan** (ADR-0056).
/// The conversation shows each one as it is understood and the summary lists
/// them all, and a correction made in either goes through [correct]. There is
/// no second copy for a form to hold.
class OnboardingController extends ChangeNotifier {
  OnboardingController({
    required CoachClient coach,
    DateTime Function() now = DateTime.now,
    int turnCap = 12,
    IntakeSlots initialSlots = const IntakeSlots(),
  }) : _coach = coach,
       _now = now,
       _turnCap = turnCap,
       _slots = initialSlots;

  final CoachClient _coach;
  final DateTime Function() _now;

  /// A hard cap so a bad extraction loop can't trap the user (onboarding.md).
  /// Counts the runner's own messages.
  ///
  /// **Sized for one question per turn.** It was 7, which fitted an intake
  /// prompt that told the model to batch two or three questions into every
  /// message. A build 12 field test met the result — four questions in one
  /// bubble — so `INTAKE_INSTRUCTIONS` now asks exactly one thing per turn,
  /// and a cap sized for batching became a cap that ends the conversation
  /// mid-question.
  ///
  /// The arithmetic, from [IntakeSlots.requiredSlots]: a block is the deepest
  /// shape at six required slots (goal, event date, weekly volume, longest
  /// run, days per week, time trial), and a runner whose shape is not yet
  /// known spends one more turn settling it. Which weekdays they can run is
  /// not a seventh: it is asked in the same breath as how many, and the prompt
  /// says so. So seven turns is the *perfect* case — every question answered
  /// cleanly, first time, nothing misheard.
  ///
  /// 12 puts five spare turns on top of that. A cap is a loop-breaker, not a
  /// budget: hitting it sends the runner to the summary with holes in their
  /// profile, each marked there for them to fill. It should be reached by
  /// a model that has stopped listening, never by a runner who asked what a
  /// time trial was.
  final int _turnCap;

  final List<IntakeMessage> _messages = <IntakeMessage>[];

  /// Seeded from the pre-account conversation where there was one: the shape
  /// was settled before sign-up, so the coach opens on what it still needs
  /// rather than asking what they are training for a second time (ADR-0018).
  IntakeSlots _slots;
  bool _busy = false;
  String? _error;

  /// The transcript so far, oldest first.
  List<IntakeMessage> get messages => List.unmodifiable(_messages);

  /// The slots gathered so far.
  IntakeSlots get slots => _slots;

  /// A coach turn is in flight.
  bool get isBusy => _busy;

  /// A user-presentable error from the last turn, if any.
  String? get error => _error;

  int get _userTurns => _messages.where((m) => m.isUser).length;

  /// Which reply each answer was last understood in.
  final Map<PlanAnswer, IntakeMessage> _heardIn = <PlanAnswer, IntakeMessage>{};

  /// The answers the runner put right by hand, which the model can only change
  /// by saying something it has not said before ([_news]).
  final Set<PlanAnswer> _corrected = <PlanAnswer>{};

  /// Everything the model has read so far, and what stood before each
  /// correction.
  final List<IntakeSlots> _said = <IntakeSlots>[];

  /// What the last reply asked for, where the coach said.
  PlanAnswer? _asking;

  /// The answers picked on the turn in flight.
  final Set<PlanAnswer> _picking = <PlanAnswer>{};

  /// The answers the runner picked rather than typed. Like one put right by
  /// hand, the model can only change it by saying something new ([_news]).
  final Set<PlanAnswer> _picked = <PlanAnswer>{};

  PlanAnswer? _lastCorrected;
  bool _raceRemoved = false;
  PlanShape? _shapeWithRace;
  bool _canRetry = false;
  bool _ended = false;

  /// The answers understood in [reply] and in no later one.
  List<PlanAnswer> heardIn(IntakeMessage reply) => <PlanAnswer>[
    for (final PlanAnswer answer in PlanAnswer.values)
      if (identical(_heardIn[answer], reply)) answer,
  ];

  /// Whether the runner changed [answer] themselves.
  bool wasCorrected(PlanAnswer answer) => _corrected.contains(answer);

  /// What was corrected last, for saying it aloud.
  PlanAnswer? get lastCorrected => _lastCorrected;

  /// The runner took the race out. Its row stays, so that can be undone by
  /// picking a date rather than by starting again.
  bool get raceRemoved => _raceRemoved;

  /// Whether asking again could work. Not for a refusal: an allowance used up,
  /// a subscription ended or a permission taken back answers the same way twice.
  bool get canRetry => _canRetry && !_busy;

  /// Every required slot is filled and passes sanity checks.
  bool get isComplete => _slots.isComplete(_now());

  /// The runner has hit the turn cap without completing — move on to the
  /// summary with whatever was gathered.
  bool get turnCapReached => _userTurns >= _turnCap;

  /// The conversation should end: either it is done or it is capped.
  ///
  /// Once ended it stays ended. A correction that leaves something missing is
  /// put right on the summary, not by a coach that has already said goodbye.
  bool get isFinished => _ended || isComplete || turnCapReached;

  /// Whether the input should accept another message.
  bool get canSend => !_busy && !isFinished;

  /// The answer the coach's last question is waiting for, where it said which.
  /// Null while there is nothing to answer, and from a coach that did not say.
  PlanAnswer? get asking => canSend && _error == null ? _asking : null;

  /// Opens the conversation — the coach greets and asks the first questions.
  /// Safe to call once; a no-op if the transcript already has content.
  Future<void> start() async {
    if (_messages.isNotEmpty || _busy) return;
    await _turn();
  }

  /// Sends the runner's [text], then fetches the coach's reply.
  Future<void> send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || !canSend) return;
    _messages.add(IntakeMessage(role: 'user', text: trimmed));
    notifyListeners();
    await _turn();
  }

  /// Answers the coach's question with a pick instead of typed words.
  ///
  /// [said] goes into the conversation as the runner's reply, so the coach
  /// reads it and moves on. [change] goes into the slots as it was picked:
  /// what the model makes of [said] is not taken for [answer] on that turn, so
  /// a day tapped cannot be misheard.
  Future<void> pick(
    PlanAnswer answer,
    String said,
    IntakeSlots Function(IntakeSlots) change,
  ) async {
    final String words = said.trim();
    if (words.isEmpty || !canSend) return;
    final IntakeSlots before = _slots;
    _slots = change(before);
    _said.add(before);
    _picking.add(answer);
    if (_slots.eventDate != null) _raceRemoved = false;
    _messages.add(IntakeMessage(role: 'user', text: words));
    notifyListeners();
    await _turn();
  }

  /// Asks again after a turn that failed. What the runner said is already in
  /// the transcript, so nothing has to be typed twice.
  Future<void> retry() async {
    if (_error == null || !canRetry) return;
    await _turn();
  }

  /// Puts [answer] right by hand: [change] is given the slots as they are now.
  void correct(PlanAnswer answer, IntakeSlots Function(IntakeSlots) change) {
    final IntakeSlots before = _slots;
    final IntakeSlots after = change(before);
    final Set<PlanAnswer> changed = answersChanged(before, after);
    if (changed.isEmpty) return;
    _said.add(before);
    _slots = after;
    _corrected.addAll(changed);
    _lastCorrected = answer;
    if (after.shape == PlanShape.block || after.eventDate != null) {
      _raceRemoved = false;
    }
    _ended = _ended || isComplete;
    notifyListeners();
  }

  /// Takes the race out and keeps the distance: a plan with nothing to taper
  /// into (a horizon, ADR-0011).
  void removeRace() {
    final PlanShape? shape = _slots.shape;
    correct(PlanAnswer.race, (s) => asShape(s, PlanShape.horizon));
    _shapeWithRace = shape;
    _raceRemoved = true;
    notifyListeners();
  }

  /// Moves race day. After [removeRace] this is putting the race back.
  void setRace(DateTime day) {
    final bool back = _raceRemoved;
    correct(PlanAnswer.race, (s) {
      final IntakeSlots moved = withAnswer(
        s,
        PlanAnswer.race,
        IntakeSlots(eventDate: day),
      );
      return back
          ? withAnswer(
              moved,
              PlanAnswer.kind,
              IntakeSlots(shape: _shapeWithRace),
            )
          : moved;
    });
  }

  /// [extracted], less what the runner has since put right.
  ///
  /// The model returns every field it has read in the whole conversation, on
  /// every turn. So after a correction it goes on returning the old value, read
  /// again from the same old message, and merging that would undo the
  /// correction one turn later. A corrected answer therefore only takes a value
  /// that has not been heard before.
  IntakeSlots _news(IntakeSlots extracted) {
    T? news<T>(PlanAnswer answer, T? Function(IntakeSlots) of) {
      final T? value = of(extracted);
      if (value == null ||
          !(_corrected.contains(answer) || _picked.contains(answer))) {
        return value;
      }
      return _said.any((s) => sameSlotValue(of(s), value)) ? null : value;
    }

    return IntakeSlots(
      shape: news(PlanAnswer.kind, (s) => s.shape),
      commitments: news(PlanAnswer.routine, (s) => s.commitments),
      goalDistanceMeters: news(PlanAnswer.goal, (s) => s.goalDistanceMeters),
      eventDate: news(PlanAnswer.race, (s) => s.eventDate),
      currentWeeklyMeters: news(
        PlanAnswer.weekly,
        (s) => s.currentWeeklyMeters,
      ),
      longestRecentMeters: news(
        PlanAnswer.longest,
        (s) => s.longestRecentMeters,
      ),
      daysPerWeek: news(PlanAnswer.days, (s) => s.daysPerWeek),
      availableWeekdays: news(PlanAnswer.days, (s) => s.availableWeekdays),
      timeTrialDistanceMeters: news(
        PlanAnswer.recentRace,
        (s) => s.timeTrialDistanceMeters,
      ),
      timeTrialDuration: news(
        PlanAnswer.recentRace,
        (s) => s.timeTrialDuration,
      ),
      injuryNotes: news(PlanAnswer.injuries, (s) => s.injuryNotes),
    );
  }

  static PlanAnswer? _named(String? slot) {
    for (final PlanAnswer answer in PlanAnswer.values) {
      if (answer.slot == slot) return answer;
    }
    return null;
  }

  Future<void> _turn() async {
    _busy = true;
    _error = null;
    _canRetry = false;
    _asking = null;
    notifyListeners();
    try {
      final turn = await _coach.intake(slots: _slots, history: _messages);
      final reply = IntakeMessage(role: 'assistant', text: turn.reply);
      _messages.add(reply);
      // Model proposes, Dart disposes: merge overlays only the non-null slots.
      final before = _slots;
      IntakeSlots news = _news(turn.extracted);
      // What was picked on this turn is the phone's, however its words were
      // read back.
      for (final PlanAnswer answer in _picking) {
        news = withAnswer(news, answer, const IntakeSlots());
      }
      _slots = _slots.merge(news);
      _said.add(turn.extracted);
      for (final answer in answersChanged(before, _slots)) {
        _heardIn[answer] = reply;
        _corrected.remove(answer);
        _picked.remove(answer);
      }
      // A pick is shown under the reply that followed it, as a typed answer is.
      for (final PlanAnswer answer in _picking) {
        _heardIn[answer] = reply;
        _picked.add(answer);
      }
      _picking.clear();
      _asking = _named(turn.asking);
      // A date heard again after the race was taken out is the race back.
      if (_slots.eventDate != null) _raceRemoved = false;
    } on CoachException catch (e) {
      _error = e.message;
      _canRetry =
          e is! CoachLimitException &&
          e is! CoachNotEntitledException &&
          e is! CoachConsentRequiredException;
    } catch (_) {
      _error = 'The coach hit a problem. Please try again.';
      _canRetry = true;
    } finally {
      _ended = _ended || isFinished;
      _busy = false;
      notifyListeners();
    }
  }
}
