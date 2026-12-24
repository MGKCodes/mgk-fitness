import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../legal/domain/legal_copy.dart';
import '../../legal/presentation/legal_document_screen.dart';
import '../../../design/design.dart';
import '../domain/coach.dart';
import '../domain/coach_questions.dart';
import 'coach_history_sheet.dart';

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
    this.asTab = false,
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

  /// Drawn as the Coach tab rather than as a sheet: under Lift's own heading,
  /// with no handle to drag and no close, since there is nothing to go back
  /// to (decision 0013).
  final bool asTab;

  /// What the lifter works in. Only the asked-for values read it — height and
  /// weight are offered in the system they already use everywhere else, and
  /// height follows the mass unit rather than carrying a preference of its own.
  final MassUnit massUnit;

  @override
  State<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends State<CoachScreen> with WidgetsBindingObserver {
  final List<CoachTurn> _turns = <CoachTurn>[];
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();

  bool _waiting = false;
  CoachFailure? _failure;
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

  /// The value under the slider, while a turn is asking for one. Reset on every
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
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() => _sendText(_input.text);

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
    final conversation = _conversationId ??= newCoachConversationId();

    setState(() {
      _turns.add(
        CoachTurn(
          id: 'u${++_counter}',
          body: text,
          fromCoach: false,
          at: DateTime.now(),
        ),
      );
      _input.clear();
      _waiting = true;
      _failure = null;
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
      });
    }
    _toBottom();
    _sendAsk();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: AppMotion.base,
        curve: AppMotion.standard,
      );
    });
  }

  /// The turns, the thinking indicator and whatever the newest turn is
  /// asking for. Lifted out of build so the top bar can be stacked over it.
  Widget _conversation(BuildContext context) {
    return _resuming && _turns.isEmpty
        // Bounded by SupabaseCoachTranscript.requestTimeout, which is
        // what keeps this from becoming a spinner nobody can leave.
        // The composer below stays live throughout.
        ? const Center(child: CircularProgressIndicator())
        : _turns.isEmpty && !_waiting
        ? CoachEmptyState(
            lead: 'It has read your log',
            detail:
                'Ask about any lift, session or week, or start with one of '
                'these.',
            // Concrete openers, because "ask me anything" is the least
            // useful prompt in software. Run's empty coach offers its own
            // three the same way.
            suggestions: _openers,
            onSuggestion: (String s) => _sendText(s, startsSession: true),
            // Said before the first message rather than discovered later.
            // The coach keeps notes about somebody's training and their
            // body; a lifter who has not been told that cannot decide what
            // to tell it. Settings is where they can read and clear it.
            footnote:
                'It also remembers you between conversations. Settings shows '
                'exactly what it has kept, and clears it.',
          )
        : ConversationView(
            controller: _scroll,
            // Room for the bar stacked over this. Without it the
            // first turn opens already underneath the blur.
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              CoachTopBar.height,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            children: <Widget>[
              for (final turn in _turns) ...<Widget>[
                // Keyed by the turn, so Entrance plays once when a
                // message ARRIVES and never again — an un-keyed list
                // reuses element state positionally and the whole
                // conversation re-zooms every time somebody speaks.
                Entrance(
                  key: ValueKey<String>(turn.id),
                  // Settling into place reads as something being
                  // said; a plain fade reads as something loading.
                  scaleFrom: 0.94,
                  offset: 8,
                  child: ConversationBubble(
                    text: turn.body,
                    fromCoach: turn.fromCoach,
                  ),
                ),
                // Only under the newest turn. Chips under an old
                // message offer to answer a question that has already
                // been answered, and tapping one would send it as
                // though it were the reply to the latest thing said.
                if (turn == _turns.last &&
                    !_waiting &&
                    turn.suggestions.isNotEmpty)
                  OptionStack(
                    options: turn.suggestions,
                    onSelected: (String o) => _sendText(o, startsSession: true),
                  ),
                if (turn == _turns.last && !_waiting && turn.ask != null)
                  _AskField(
                    ask: turn.ask!,
                    massUnit: widget.massUnit,
                    value: _asked ?? turn.ask!.initial,
                    onChanged: (v) => setState(() => _asked = v),
                    onConfirm: () {
                      final v = _asked ?? turn.ask!.initial;
                      _asked = null;
                      _sendText(_render(turn.ask!, v));
                    },
                    // Declining is an answer, not a cancel. Age,
                    // height and weight are health data collected to
                    // build a plan, and a plan can be built without
                    // any of them -- worse, but built.
                    onSkip: () {
                      _asked = null;
                      _sendText('Prefer not to say');
                    },
                  ),
              ],
              if (_waiting) const ThinkingIndicator(),
              // Attached to the message it refers to, not stranded at
              // the bottom of the screen with the question at the top.
              if (_failure case final CoachFailure failure)
                CoachFailureLine(message: failure.message),
            ],
          );
  }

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
    // The suite's coach sheet (5 October 2026): Lift's design, now in mgk_ui
    // so Run's coach is drawn by the same pieces. [CoachSheet] paints the
    // photograph and the glass behind this.
    return CoachSheetLayout(
      bar: widget.asTab
          ? _TabHeading(
              progress: _progress,
              onHistory: _openHistory,
              onDisclosure: _openDisclosure,
            )
          : CoachTopBar(
              // "[icon] Coach", as Run's says it: the icon is what tells the
              // two apps' coaches apart.
              icon: const AssetImage('assets/images/brand/app_icon.png'),
              progress: _progress,
              onHistory: _openHistory,
              onDisclosure: _openDisclosure,
              disclosureTooltip: aiDisclosure.title,
              onClose: () => Navigator.of(context).maybePop(),
            ),
      conversation: _conversation(context),
      footer: CoachComposer(
        controller: _input,
        enabled: !_waiting,
        onSend: _send,
      ),
    );
  }
}

/// The head of the Coach tab: the coach's mark and its name, and the two ways
/// off to the side of the conversation.
///
/// The height of [CoachTopBar], which is the room the conversation leaves at
/// its top, and solid until its foot, so a line scrolling under it goes out
/// rather than showing through the name.
class _TabHeading extends StatelessWidget {
  const _TabHeading({
    required this.progress,
    required this.onHistory,
    required this.onDisclosure,
  });

  final (int, int)? progress;
  final VoidCallback? onHistory;
  final VoidCallback onDisclosure;

  @override
  Widget build(BuildContext context) {
    final steps = progress;
    return Container(
      height: CoachTopBar.height,
      padding: const EdgeInsets.only(
        left: AppSpacing.screen,
        right: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        gradient: PhotoGround.gradient(AppColors.ground, const <ScrimStop>[
          (0, 1),
          (0.8, 1),
          (1, 0),
        ]),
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
            AppIconButton(
              icon: Icons.history,
              size: 20,
              color: AppColors.textSecondary,
              tooltip: 'Previous conversations',
              onPressed: onHistory,
            ),
          AppIconButton(
            icon: Icons.info_outline,
            size: 20,
            color: AppColors.textSecondary,
            tooltip: aiDisclosure.title,
            onPressed: onDisclosure,
          ),
        ],
      ),
    );
  }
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
    required this.value,
    required this.onChanged,
    required this.onConfirm,
    required this.onSkip,
  });

  final CoachAsk ask;

  /// What the lifter works in. Height follows it — see build.
  final MassUnit massUnit;
  final double value;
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
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          WheelPicker(
            label: label,
            min: min,
            max: max,
            initial: initial,
            format: fmt,
            onChanged: (v) => onChanged(v.toDouble()),
            onSkip: onSkip,
          ),
          const SizedBox(height: AppSpacing.xs),
          PrimaryButton(label: 'That is me', onPressed: onConfirm),
        ],
      ),
    );
  }
}
