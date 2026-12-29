import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../legal/domain/legal_copy.dart';
import '../../legal/presentation/legal_document_screen.dart';
import '../../../design/design.dart';
import '../domain/coach.dart';
import '../domain/coach_questions.dart';
import 'coach_conversation.dart';
import 'coach_history_sheet.dart';
import 'day_label.dart';

/// The conversation.
///
/// **What is on screen is what the coach remembers.** The server has always
/// kept the transcript and replayed it — that is why the coach follows a thread
/// across visits and across devices — but until [transcript] existed the screen
/// drew only what it had seen since it opened. Reopening the app gave an empty
/// screen and a coach that still knew you, which is a strange thing to hand
/// somebody: it invites them to re-explain an injury they already described,
/// and it makes the coach look like it invented the context it then uses.
///
/// The two now show the same window deliberately, not incidentally. See
/// [CoachTranscript.read] for why matching the replayed window beats showing
/// everything ever said.
///
/// **Nothing new is stored to make this work.** The rows already existed; this
/// only reads them back. What the coach keeps, and how to erase it, is Settings
/// → Coach, which the empty state points at before a first message rather than
/// after.
class CoachScreen extends StatefulWidget {
  const CoachScreen({
    super.key,
    required this.coach,
    this.transcript,
    this.opener,
    this.ask,
    this.questions,
    this.draft,
    this.asTab = false,
    this.now,
    this.massUnit = MassUnit.kilograms,
  });

  final CoachService coach;

  /// What was said before. **Null means this build cannot resume** — a preview,
  /// a test, or a signed-out session — and the screen opens on its empty state
  /// exactly as it always did.
  final CoachTranscript? transcript;

  /// A first line from the coach, so the screen is not an empty box with a
  /// cursor in it.
  ///
  /// **Ignored once there is a transcript to show.** Appended after a real
  /// conversation it would read as something the coach just said; placed before
  /// one it would rewrite how the conversation started. An opener is for an
  /// empty screen, which is the only place it is now used.
  final String? opener;

  /// A question to send as the screen opens, as though the lifter had tapped
  /// it here: the one under a coach's note on Track or the summary.
  ///
  /// **Sent as theirs, and as a new conversation.** It was read and tapped a
  /// screen ago, so it is their question; and it arrives with its own subject,
  /// like a suggestion, so it does not carry on from whatever was being talked
  /// about last. Sent after the stored conversation is drawn, so it lands under
  /// it and not above.
  final String? ask;

  /// Questions asked elsewhere while this screen stays open, each sent as
  /// [ask] is: the Coach tab, which a note on Today asks from another tab.
  final CoachQuestions? questions;

  /// What is written and not sent, when it has to outlive this screen: the
  /// Coach tab is built again whenever its conversation is read again, and a
  /// question half written is still the lifter's. Null keeps it here.
  final TextEditingController? draft;

  /// Drawn as the Coach tab rather than as a sheet: under Lift's own heading,
  /// with no handle to drag and no close, since there is nothing to go back
  /// to (decision 0013).
  final bool asTab;

  /// What the days above the turns are named against. Null is the wall clock;
  /// the plates and the preview pin it.
  final DateTime? now;

  /// What the lifter works in. Only the asked-for values read it — height and
  /// weight are offered in the system they already use everywhere else, and
  /// height follows the mass unit rather than carrying a preference of its own.
  final MassUnit massUnit;

  @override
  State<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends State<CoachScreen> with WidgetsBindingObserver {
  final List<CoachTurn> _turns = <CoachTurn>[];
  late final TextEditingController _input =
      widget.draft ?? TextEditingController();
  final ScrollController _scroll = ScrollController();

  bool _waiting = false;
  CoachFailure? _failure;

  /// The question [_failure] is about, for "Try again".
  String? _unanswered;

  /// Round the field, to know whether the keyboard is up for it.
  final FocusNode _writing = FocusNode(
    canRequestFocus: false,
    skipTraversal: true,
    debugLabel: 'Coach field',
  );

  /// How much of the screen the keyboard had taken when it last changed.
  double _keyboard = 0;
  int _counter = 0;

  /// Where the newest turn sits in a counted sequence, if it is in one.
  (int, int)? get _progress {
    if (_turns.isEmpty) return null;
    final t = _turns.last;
    final step = t.step;
    final total = t.stepsTotal;
    if (step == null || total == null) return null;
    return (step, total);
  }

  /// The value on the wheel, while a turn is asking for one. Reset on every
  /// new ask, so the previous answer never becomes the next question's default.
  double? _asked;

  /// True until the stored conversation has been read, so the screen does not
  /// flash its empty state — "It has read your log" — at somebody who has been
  /// talking to it for a month.
  bool _resuming = false;

  /// The session every turn on screen belongs to.
  ///
  /// Null until something is said, which is what makes a boundary free: a
  /// screen opened and closed without a word writes no conversation at all.
  String? _conversationId;

  @override
  void initState() {
    super.initState();
    _ask = widget.ask;
    widget.questions?.addListener(_sendAsk);
    WidgetsBinding.instance.addObserver(this);
    final transcript = widget.transcript;
    if (transcript != null) {
      _resuming = true;
      _resume(transcript).then((_) => _sendAsk());
      return;
    }
    _addOpener();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sendAsk());
  }

  /// [CoachScreen.ask], until it has been sent.
  String? _ask;

  /// Sends whatever question is waiting, once: [CoachScreen.ask], then
  /// [CoachScreen.questions].
  ///
  /// Left waiting while the stored conversation is being read, so it lands
  /// under it, and while the coach is answering, which takes one question at a
  /// time. Both call this again when they are done.
  void _sendAsk() {
    if (!mounted || _resuming || _waiting) return;
    final ask = _ask ?? widget.questions?.take();
    _ask = null;
    if (ask == null) return;
    _sendText(ask, startsSession: true);
  }

  @override
  void didUpdateWidget(CoachScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.questions == widget.questions) return;
    oldWidget.questions?.removeListener(_sendAsk);
    widget.questions?.addListener(_sendAsk);
  }

  /// The session boundary, applied on the way back in.
  ///
  /// **The gap decides, not the fact of having been away.** Ten seconds in the
  /// notification centre is not a new conversation; a session in the gym is.
  /// Nothing is torn down here — the turns stay on screen, because a
  /// transcript vanishing while somebody looks at it is a worse surprise than
  /// the coach starting fresh. What changes is where the next thing said goes.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final last = _turns.isEmpty ? null : _turns.last.at;
    if (last == null) return;
    if (DateTime.now().difference(last) <= coachSessionWindow) return;
    _conversationId = null;
  }

  /// Follows the conversation up as the keyboard rises, or the keyboard would
  /// stand over the last thing said.
  ///
  /// Read from the view: the shell takes the keyboard out of [MediaQuery]
  /// before this screen sees it. Only for this screen's own field, since the
  /// tab stays built while something is written on another one.
  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final keyboard = View.of(context).viewInsets.bottom;
    final rising = keyboard > _keyboard;
    _keyboard = keyboard;
    if (!rising || !_writing.hasFocus) return;
    // At once rather than eased: the keyboard is the thing moving, and this is
    // called again for every step of it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  /// How tall the conversation was when it was last laid out.
  double? _room;

  /// Keeps the end in view as the field grows a line at a time and takes the
  /// room from the conversation. Only when the end was in view before: a
  /// lifter reading further up while they write stays where they are.
  bool _followField(ScrollMetricsNotification moved) {
    if (moved.depth != 0) return false;
    final metrics = moved.metrics;
    final taken = (_room ?? 0) - metrics.viewportDimension;
    _room = metrics.viewportDimension;
    if (taken <= 0 || !_writing.hasFocus) return false;
    if (metrics.extentAfter > taken + 1) return false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
    return false;
  }

  /// Draws the stored conversation, then scrolls to the end of it.
  ///
  /// [CoachTranscript.read] does not throw, so there is no failure branch here:
  /// a transcript that would not load arrives as an empty list and the screen
  /// opens the way it does for somebody new. That is the right fallback — the
  /// composer never depended on this, and refusing to show a screen because its
  /// history is unavailable would break the working half to report the broken
  /// one.
  Future<void> _resume(CoachTranscript transcript) async {
    // Which conversation, before what is in it. A conversation whose last turn
    // is outside the window is not restored at all — that is the whole of the
    // session boundary on a cold start, and it is why this asks "what is open"
    // rather than "what was last said in".
    final open = await transcript.openConversationId();
    final stored = open == null
        ? const <CoachTurn>[]
        : await transcript.read(open);
    if (!mounted) return;
    _conversationId = open;
    setState(() {
      // **Inserted at the front, not appended.** The composer stays live while
      // this runs, so a lifter can ask something before the history arrives —
      // and appending would then file the old conversation underneath the
      // question they just asked, which reads as the coach answering first.
      _turns.insertAll(0, stored);
      _resuming = false;
      if (_turns.isEmpty) _addOpener();
    });
    // Opening at the top of a long conversation would bury the composer and
    // the most recent thing said. The newest turn is the one being answered.
    if (stored.isNotEmpty) _toBottom();
  }

  void _addOpener() {
    final opener = widget.opener;
    if (opener == null) return;
    _turns.add(
      CoachTurn(
        id: 'opener',
        body: opener,
        fromCoach: true,
        at: DateTime.now(),
      ),
    );
  }

  @override
  void dispose() {
    widget.questions?.removeListener(_sendAsk);
    WidgetsBinding.instance.removeObserver(this);
    if (widget.draft == null) _input.dispose();
    _scroll.dispose();
    _writing.dispose();
    super.dispose();
  }

  /// Sends what was typed. Only this empties the field: a question that was
  /// tapped leaves whatever was half written where it is.
  Future<void> _send() async {
    final text = _input.text;
    if (text.trim().isEmpty || _waiting) return;
    _input.clear();
    await _sendText(text);
  }

  /// Sends [raw], whether it was typed or tapped.
  ///
  /// A chip passes the coach's exact wording rather than a paraphrase of it —
  /// the transcript is what the coach replays, so a chip that sends something
  /// other than what it displayed would put a sentence nobody saw into it.
  ///
  /// [startsSession] is true for a question the lifter did not type. A
  /// suggestion chip is a subject the *screen* raised, and it arrives with its
  /// own topic: continuing into it is how a half-finished exchange about a sore
  /// shoulder becomes the context for "how has my training been going". The
  /// wheel under a question is not one of these — it is the answer to what was
  /// just asked, and belongs to the conversation asking it.
  Future<void> _sendText(String raw, {bool startsSession = false}) async {
    final text = raw.trim();
    if (text.isEmpty || _waiting) return;

    if (startsSession) _conversationId = null;

    setState(() {
      _turns.add(
        CoachTurn(
          id: 'u${++_counter}',
          body: text,
          fromCoach: false,
          at: DateTime.now(),
        ),
      );
    });
    await _deliver(text);
  }

  /// Sends the unanswered question again, as it was. It is already on screen,
  /// so nothing is added to the conversation but the answer.
  Future<void> _tryAgain() async {
    final text = _unanswered;
    if (text == null || _waiting) return;
    await _deliver(text);
  }

  Future<void> _deliver(String text) async {
    final conversation = _conversationId ??= newCoachConversationId();
    setState(() {
      _waiting = true;
      _failure = null;
      _unanswered = null;
    });
    _toBottom();

    try {
      final reply = await widget.coach.ask(text, conversationId: conversation);
      if (!mounted) return;
      setState(() {
        _turns.add(
          CoachTurn(
            id: 'c${++_counter}',
            body: reply,
            fromCoach: true,
            at: DateTime.now(),
          ),
        );
        _waiting = false;
      });
    } on CoachException catch (e) {
      if (!mounted) return;
      // The question stays on screen. Removing it would lose what they typed,
      // and the failure is nearly always transient - the obvious next action is
      // to send the same thing again.
      setState(() {
        _waiting = false;
        _failure = e.failure;
        _unanswered = text;
      });
    }
    _toBottom();
    _sendAsk();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
        return;
      }
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: AppMotion.base,
        curve: AppMotion.standard,
      );
    });
  }

  /// The turns, the wait for an answer and whatever the newest turn is
  /// asking for, or what an empty conversation says.
  Widget _conversation() {
    // Room for the heading, which stands over this.
    final padding = EdgeInsets.fromLTRB(
      AppSpacing.screen,
      CoachHeading.heightOf(asTab: widget.asTab) + AppSpacing.xs,
      AppSpacing.screen,
      AppSpacing.sm,
    );
    if (_turns.isEmpty && !_waiting) {
      if (_resuming) {
        // Bounded by SupabaseCoachTranscript.requestTimeout, which is what
        // keeps this from becoming a spinner nobody can leave. The field below
        // stays live throughout.
        return const Center(child: CircularProgressIndicator());
      }
      return ConversationOpening(
        lead: 'It has read your log',
        detail:
            'Ask about any lift, session or week, or start with one of these.',
        // Concrete openers, because "ask me anything" is the least useful
        // prompt in software.
        questions: _openers,
        onQuestion: (s) => _sendText(s, startsSession: true),
        // Said before the first message rather than discovered later. The
        // coach keeps notes about somebody's training and their body, and a
        // lifter who has not been told that cannot decide what to tell it.
        footnote:
            'It also remembers you between conversations. Settings shows '
            'exactly what it has kept, and clears it.',
        padding: padding,
      );
    }
    final last = _turns.lastOrNull;
    return ConversationView(
      controller: _scroll,
      padding: padding,
      children: <Widget>[
        for (final (i, turn) in _turns.indexed) ...<Widget>[
          if (_dayAbove(i) case final day?)
            Padding(
              padding: EdgeInsets.only(
                top: i == 0 ? 0 : AppSpacing.sm,
                bottom: AppSpacing.md,
              ),
              child: CapLabel(day),
            ),
          // Keyed by the turn, so Entrance plays once when a message ARRIVES
          // and never again: an un-keyed list reuses element state by position
          // and the whole conversation would move every time somebody speaks.
          Entrance(
            key: ValueKey<String>(turn.id),
            // A block settles into place. Text on the ground only rises.
            scaleFrom: turn.fromCoach ? 1 : 0.94,
            offset: 8,
            child: ConversationTurn(text: turn.body, fromCoach: turn.fromCoach),
          ),
        ],
        // Only under the newest turn. Tags under an old message offer to
        // answer a question that has already been answered.
        if (last != null && !_waiting) ...<Widget>[
          if (last.suggestions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.lg),
              child: ConversationTags(
                options: last.suggestions,
                onSelected: (o) => _sendText(o, startsSession: true),
              ),
            ),
          if (last.ask case final ask?) _askFor(ask),
        ],
        if (_waiting) const ConversationWait(),
        // Attached to the message it refers to, not stranded at the bottom of
        // the screen with the question at the top.
        if (_failure case final failure?)
          ConversationFailure(
            message: failure.message,
            onRetry: _canTryAgain(failure) ? _tryAgain : null,
          ),
      ],
    );
  }

  /// Whether sending the same question again could go differently. The others
  /// are answers about the account, and stay the same however often it is sent.
  static bool _canTryAgain(CoachFailure failure) => switch (failure) {
    CoachFailure.serverError || CoachFailure.unavailable => true,
    CoachFailure.signedOut ||
    CoachFailure.notEntitled ||
    CoachFailure.limitReached ||
    CoachFailure.consentRequired => false,
  };

  /// The day turn [i] was said on, when it is the first of that day on screen.
  String? _dayAbove(int i) {
    final now = widget.now ?? DateTime.now();
    final day = dayLabel(_turns[i].at, now);
    return i > 0 && dayLabel(_turns[i - 1].at, now) == day ? null : day;
  }

  Widget _askFor(CoachAsk ask) => _AskField(
    ask: ask,
    massUnit: widget.massUnit,
    onChanged: (v) => _asked = v,
    onConfirm: () {
      final v = _asked ?? ask.initial;
      _asked = null;
      _sendText(_render(ask, v));
    },
    // Declining is an answer, not a cancel. Age, height and weight are health
    // data collected to build a plan, and a plan can be built without any of
    // them: worse, but built.
    onSkip: () {
      _asked = null;
      _sendText('Prefer not to say');
    },
  );

  /// The questions an empty coach offers, as a lifter would ask them.
  static const List<String> _openers = <String>[
    'Why have my lifts stalled?',
    'My shoulder is sore. What should I change?',
    'Was this week enough?',
  ];

  /// Opens the past conversations. **Null where there is nowhere to look**:
  /// with no transcript wired there are none, and a control that opens an
  /// empty list is a promise the app cannot keep.
  VoidCallback? get _openHistory {
    final transcript = widget.transcript;
    if (transcript == null) return null;
    return () => PastConversationsSheet.show(
      context,
      transcript: transcript,
      liveConversationId: _conversationId,
    );
  }

  /// The disclosure, at the point of use (Guideline 5.1.2(i)). Shown
  /// mid-intake as well, unlike history: the questionnaire is where the injury
  /// notes are typed, so it is the last moment the answer is worth having.
  void _openDisclosure() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => const LegalDocumentScreen(document: aiDisclosure),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // **No Scaffold and no AppBar.** The coach is a tab of the shell, which has
    // the Scaffold, or a sheet over a session, which is dragged away. Neither
    // has a back arrow to a place you never left.
    //
    // The same conversation in both: [CoachSheet] paints the ground behind it,
    // and the shell does for the tab.
    return CoachSheetLayout(
      bar: CoachHeading(
        progress: _progress,
        onHistory: _openHistory,
        onDisclosure: _openDisclosure,
        onClose: widget.asTab ? null : () => Navigator.of(context).maybePop(),
      ),
      conversation: NotificationListener<ScrollMetricsNotification>(
        onNotification: _followField,
        child: _conversation(),
      ),
      footer: Focus(
        focusNode: _writing,
        child: ConversationField(
          controller: _input,
          enabled: !_waiting,
          onSend: _send,
        ),
      ),
    );
  }
}

/// The head of the conversation: the coach's mark and its name, and the ways
/// off to the side of it.
///
/// Solid until its foot, so a line scrolling under it goes out rather than
/// showing through the name.
class CoachHeading extends StatelessWidget {
  const CoachHeading({
    super.key,
    required this.onDisclosure,
    this.progress,
    this.onHistory,
    this.onClose,
  });

  /// Step and total, in a counted run of questions. The way into old
  /// conversations is hidden meanwhile: it is an invitation to abandon them.
  final (int, int)? progress;

  final VoidCallback? onHistory;
  final VoidCallback onDisclosure;

  /// Closes the sheet. Null on the tab, which has nothing to close and no
  /// handle to drag.
  final VoidCallback? onClose;

  static const double _row = 64;
  static const double _handle = 14;

  /// The room the conversation leaves at its top.
  static double heightOf({required bool asTab}) =>
      asTab ? _row : _row + _handle;

  @override
  Widget build(BuildContext context) {
    final steps = progress;
    final close = onClose;
    return Container(
      height: heightOf(asTab: close == null),
      decoration: BoxDecoration(
        gradient: PhotoGround.gradient(AppColors.ground, const <ScrimStop>[
          (0, 1),
          (0.8, 1),
          (1, 0),
        ]),
      ),
      child: Column(
        children: <Widget>[
          if (close != null)
            const SizedBox(
              height: _handle,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: SheetHandle(bottomSpacing: 0),
              ),
            ),
          SizedBox(
            height: _row,
            child: Padding(
              padding: const EdgeInsets.only(
                left: AppSpacing.screen,
                right: AppSpacing.sm,
              ),
              child: Row(
                children: <Widget>[
                  const CoachBadge(size: 28),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: CapLabel('Coach', color: AppColors.textPrimary),
                    ),
                  ),
                  if (steps != null) ...<Widget>[
                    StepProgress(step: steps.$1, total: steps.$2),
                    const SizedBox(width: AppSpacing.md),
                  ],
                  if (onHistory != null && steps == null)
                    _button(
                      Icons.history,
                      'Previous conversations',
                      onHistory!,
                    ),
                  _button(Icons.info_outline, aiDisclosure.title, onDisclosure),
                  if (close != null) _button(Icons.close, 'Close', close),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _button(IconData icon, String tooltip, VoidCallback onPressed) =>
      AppIconButton(
        icon: icon,
        size: 20,
        color: AppColors.textSecondary,
        tooltip: tooltip,
        onPressed: onPressed,
      );
}

/// What the lifter's answer reads as in the transcript.
///
/// The slider's number, said the way a person would say it — the coach replays
/// this later, and "82 kg" is a sentence where "82.0" is a reading off an
/// instrument.
String _render(CoachAsk ask, double v) => switch (ask.kind) {
  CoachAskKind.yearOfBirth => '${v.round()}',
  CoachAskKind.heightCm => '${v.round()} cm',
  CoachAskKind.weightKg => '${v.round()} kg',
};

/// `69` inches as `5' 9"`.
///
/// A single wheel of inches rather than two of feet and inches: two drums for
/// one measurement doubles the chrome to save nobody any scrolling, and the
/// combined value is what gets stored either way.
String _feetInches(int inches) => "${inches ~/ 12}' ${inches % 12}\"";

/// One asked-for value, with its wheel and its two ways out.
class _AskField extends StatelessWidget {
  const _AskField({
    required this.ask,
    required this.massUnit,
    required this.onChanged,
    required this.onConfirm,
    required this.onSkip,
  });

  final CoachAsk ask;

  /// What the lifter works in. Height follows it — see build.
  final MassUnit massUnit;
  final ValueChanged<double> onChanged;
  final VoidCallback onConfirm;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    // **Imperial follows the mass unit**, rather than carrying a preference of
    // its own. Somebody who weighs in pounds measures height in feet; a third
    // setting for the pairing would be a question nobody wants asked, and a way
    // for the two halves of one body to disagree.
    final imperial = massUnit == MassUnit.pounds;

    final (
      String label,
      int min,
      int max,
      int initial,
      String Function(int) fmt,
    ) = switch (ask.kind) {
      // A year is a year in both systems.
      CoachAskKind.yearOfBirth => (
        'Year of birth',
        ask.min.round(),
        ask.max.round(),
        ask.initial.round(),
        (v) => '$v',
      ),
      // **The wheel steps in the DISPLAY unit, not the stored one.** Over
      // centimetres, an imperial reader gets a drum where two or three rows
      // in a row read as the same inches -- the value stalls under a moving
      // finger, which is exactly the failure the wheel replaced a slider to
      // avoid.
      CoachAskKind.heightCm =>
        imperial
            ? ('Height', 51, 87, 69, _feetInches)
            : (
                'Height',
                ask.min.round(),
                ask.max.round(),
                ask.initial.round(),
                (v) => '$v cm',
              ),
      CoachAskKind.weightKg =>
        imperial
            ? ('Weight', 80, 440, 176, (v) => '$v lb')
            : (
                'Weight',
                ask.min.round(),
                ask.max.round(),
                ask.initial.round(),
                (v) => '$v kg',
              ),
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: ConversationWheel(
        label: label,
        min: min,
        max: max,
        initial: initial,
        format: fmt,
        onChanged: (v) => onChanged(v.toDouble()),
        onConfirm: onConfirm,
        onSkip: onSkip,
      ),
    );
  }
}
