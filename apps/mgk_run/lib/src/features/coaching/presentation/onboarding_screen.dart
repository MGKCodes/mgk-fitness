import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../data/supabase_coach_reports.dart';
import '../domain/coach_report.dart';
import '../domain/intake_conversation.dart';
import 'answer_sheets.dart';
import 'coach_conversation.dart' show CoachAnswer, CoachProblem;
import 'coach_waiting.dart';
import 'coach_page.dart' show CoachFade;
import 'coach_report_sheet.dart';
import 'onboarding_controller.dart';
import 'plan_answers.dart';
import 'plan_setup_pieces.dart';
import 'ready_answers.dart';

/// The setup conversation: the coach asks, and **each answer is shown as it was
/// understood, on a line that can be tapped to put it right** (ADR-0056).
///
/// It looks as the Coach tab does, because it is the same coach. The lines are
/// Dart's own reading of the slots and never the model's words, so what is
/// shown is what the plan will be built from. A turn that gave the coach
/// nothing new has no line: the coach asks again, and nothing is claimed.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.controller,
    required this.onReview,
    this.onExit,
    this.opening,
    this.unit = UnitSystem.metric,
    this.now = DateTime.now,
    this.reporter = const SupabaseCoachReports(),
  });

  final OnboardingController controller;

  /// Called when the questions are over and the runner goes on to the summary.
  final VoidCallback onReview;

  /// Called to leave the conversation (a close button in the bar). Null hides
  /// it: the standalone preview has nowhere to go.
  final VoidCallback? onExit;

  /// The question already answered on the way in, drawn as the first exchange.
  /// Not part of the transcript, which is what is sent to the coach.
  final ({String question, String answer})? opening;

  final UnitSystem unit;
  final DateTime Function() now;

  /// Where a reply the runner reports goes; a long press on any of the
  /// coach's replies opens the report sheet, as it does in the conversation.
  final CoachReporter reporter;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  final _scroll = ScrollController();

  /// On the newest turn, to bring it into view.
  final GlobalKey _newest = GlobalKey();

  /// On the coach's words in it.
  final GlobalKey _question = GlobalKey();

  /// On the two ways on from a race too close, which stand together or not at
  /// all.
  final GlobalKey _waysOn = GlobalKey();

  /// Replies reported from here, so each says so under it.
  final Set<IntakeMessage> _reported = <IntakeMessage>{};

  /// How much of the conversation there was, so a correction further up does
  /// not send the page to its end.
  int _seen = 0;
  bool _wasBusy = false;
  String? _lastError;
  double? _viewport;

  OnboardingController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_onChange);
    _inputFocus.addListener(_onFocus);
    _seen = _c.messages.length;
    _c.start();
    // Come back to from the summary, it opens on the last thing said.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _c.removeListener(_onChange);
    _inputFocus.removeListener(_onFocus);
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The answers to tap give way to the keyboard, and come back when it goes.
  void _onFocus() {
    if (mounted) setState(() {});
  }

  void _onChange() {
    if (!mounted) return;
    final bool more =
        _c.messages.length != _seen ||
        _c.isBusy != _wasBusy ||
        _c.error != _lastError;
    _seen = _c.messages.length;
    _wasBusy = _c.isBusy;
    _lastError = _c.error;
    // An answer put right can make its line taller. At the end of the page,
    // stay there, or the coach's question is pushed under the field.
    final bool atEnd = _scroll.hasClients && _scroll.position.extentAfter < 1;
    // A question with answers to tap is answered by tapping: the keyboard a
    // typed answer left up would be standing where they go. The field is still
    // there for anybody who would sooner type.
    if (more && hasReadyAnswers(_c.asking)) _inputFocus.unfocus();
    setState(() {});
    if (more) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showNewest());
    } else if (atEnd) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });
    }
  }

  /// Brings the newest turn into view: what was understood, then the next
  /// question. That is the end of the page, and where the two do not both fit it
  /// is what was understood that gives way, since the question is what the
  /// runner has to answer. It used to be the question, and its last line stood
  /// under the message box.
  void _showNewest() {
    if (!mounted || !_scroll.hasClients) return;
    double to = _scroll.position.maxScrollExtent;
    final RenderObject? turn = _newest.currentContext?.findRenderObject();
    if (turn != null && turn.attached && !_c.isBusy && _c.error == null) {
      final RenderAbstractViewport view = RenderAbstractViewport.of(turn);
      final double top =
          view.getOffsetToReveal(turn, 0).offset - CoachFade.padding.top;
      if (top < to) {
        // It does not all fit. The keyboard has done its work, and what was
        // heard is worth more than the keys are.
        if (_c.messages.length > 1) _inputFocus.unfocus();
        // One taller than the page by itself is read from its first line. A
        // race that was refused is settled before anything else is answered, so
        // the two ways on from it stay.
        for (final GlobalKey first in <GlobalKey>[_question, _waysOn]) {
          final RenderObject? part = first.currentContext?.findRenderObject();
          if (part == null) continue;
          final double from =
              view.getOffsetToReveal(part, 0).offset - CoachFade.padding.top;
          to = math.max(0, math.min(to, from));
        }
      }
    }
    unawaited(
      _scroll.animateTo(
        to,
        duration: AppMotion.base,
        curve: AppMotion.entrance,
      ),
    );
  }

  /// The keyboard opening for the composer takes the room the question was in,
  /// so the page moves up with it. Not for a sheet's own keyboard, which must
  /// not move the line the sheet was opened from.
  bool _onMetrics(ScrollMetricsNotification n) {
    if (n.metrics.axis != Axis.vertical || n.depth != 0) return false;
    final double? before = _viewport;
    final double now = n.metrics.viewportDimension;
    _viewport = now;
    if (before == null || now >= before || !_inputFocus.hasFocus) return false;
    if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    return false;
  }

  void _submit() {
    final text = _input.text;
    if (text.trim().isEmpty || !_c.canSend) return;
    _input.clear();
    _c.send(text);
  }

  Future<void> _report(IntakeMessage message) async {
    final sent = await reportCoachReply(
      context,
      reply: message.text,
      reporter: widget.reporter,
    );
    if (sent && mounted) setState(() => _reported.add(message));
  }

  void _fix(PlanAnswer answer) => unawaited(
    fixAnswer(
      context,
      controller: _c,
      answer: answer,
      unit: widget.unit,
      now: widget.now,
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Off the slots themselves, not off a constant: a routine needs four
    // answers and a race six (ADR-0011).
    final int required = _c.slots.requiredSlots.length;
    final int filled = required - _c.slots.missingRequired.length;

    return PlanSetupPage(
      leading: widget.onExit == null
          ? null
          : AppIconButton(
              icon: Icons.close,
              tooltip: 'Close',
              color: AppColors.textPrimary,
              onPressed: widget.onExit,
            ),
      // Nothing is required of a runner who only wants their runs recorded.
      under: required == 0
          ? null
          : SegmentProgress(
              total: required,
              completed: filled,
              semanticsLabel: '$filled of $required answers',
            ),
      body: (context, margins) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        excludeFromSemantics: true,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: _onMetrics,
          child: ConversationView(
            controller: _scroll,
            anchor: ConversationAnchor.bottom,
            padding: margins,
            children: _transcript(),
          ),
        ),
      ),
      foot: _foot(),
    );
  }

  Widget _foot() {
    if (!_c.isFinished) {
      final PlanAnswer? asking = _c.asking;
      final bool ready = hasReadyAnswers(asking) && !_inputFocus.hasFocus;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (asking != null && ready) ...<Widget>[
            ReadyAnswers(
              // A new question starts with nothing tapped.
              key: ValueKey<int>(_c.messages.length),
              controller: _c,
              asking: asking,
              now: widget.now,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          MessageComposer(
            controller: _input,
            focusNode: _inputFocus,
            hintText: ready ? 'Or type your answer' : 'Type your answer',
            enabled: _c.canSend,
            needsText: true,
            onSend: _submit,
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Out of turns with something still missing. The coach's last words may
        // be a question there is no longer a field to answer in.
        if (!_c.isBusy && _c.slots.missingRequired.isNotEmpty) ...<Widget>[
          Text(
            'That is enough questions. You can fill in the rest in the '
            'summary.',
            style: AppType.text(15, color: AppColors.textBody, line: 22),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        PillButton(
          label: 'See the summary',
          // Not while the last answer is still being read.
          onPressed: _c.isBusy ? null : widget.onReview,
        ),
      ],
    );
  }

  List<Widget> _transcript() {
    final List<IntakeMessage> messages = _c.messages;
    final IntakeMessage? last = messages.lastOrNull;
    return <Widget>[
      if (widget.opening case (
        :final String question,
        :final String answer,
      )) ...<Widget>[
        Text(question, style: AppType.answer),
        const SizedBox(height: AppSpacing.xl),
        QuestionBubble(answer),
      ],
      for (final (int i, IntakeMessage message)
          in messages.indexed) ...<Widget>[
        if (i > 0 || widget.opening != null)
          SizedBox(height: message.isUser ? AppSpacing.xl : AppSpacing.lg),
        // `Entrance` plays once, so what is on screen stays where it is and
        // only the newcomer moves.
        Entrance(
          key: ObjectKey(message),
          child: KeyedSubtree(
            key: identical(message, last) ? _newest : null,
            child: message.isUser
                ? QuestionBubble(message.text)
                : _reply(message, newest: identical(message, last)),
          ),
        ),
      ],
      if (_c.isBusy) const CoachThinking(null),
      if (_c.error case final String error) ...<Widget>[
        CoachProblem(error),
        if (_c.canRetry) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          PillButton(
            label: 'Try again',
            size: PillButtonSize.compact,
            kind: PillButtonKind.quietOnPhoto,
            onPressed: () => unawaited(_c.retry()),
          ),
        ],
      ],
    ];
  }

  /// What was understood, and then what the coach said about it.
  Widget _reply(IntakeMessage message, {required bool newest}) {
    final DateTime now = widget.now();
    final List<PlanAnswer> heard = <PlanAnswer>[
      for (final PlanAnswer answer in _c.heardIn(message))
        // One taken away since, by changing the kind of plan, has no line.
        if (answerValue(answer, _c.slots) != null ||
            (answer == PlanAnswer.race && _c.raceRemoved))
          answer,
    ];
    final bool tooClose =
        heard.contains(PlanAnswer.race) && raceIsTooClose(_c.slots, now);
    final PlanAnswer? corrected = _c.lastCorrected;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (heard.isNotEmpty) ...<Widget>[
          Semantics(
            // Said as it arrives, whole: the lines under it are buttons, and
            // are reached one at a time.
            liveRegion: newest,
            header: true,
            label:
                'What I heard. ${<String>[for (final a in heard) answerSpoken(a, _c.slots, now, unit: widget.unit)].join(' ')}',
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'What I heard',
                style: AppType.text(
                  14,
                  weight: FontWeight.w500,
                  color: AppColors.textQuiet,
                  line: 20,
                ),
              ),
            ),
          ),
          RuledTable(
            rows: <RuledRow>[
              for (final PlanAnswer answer in heard)
                answerRow(
                  answer,
                  _c.slots,
                  controller: _c,
                  now: now,
                  unit: widget.unit,
                  onTap: () => _fix(answer),
                ),
            ],
          ),
          if (corrected != null && !newest && heard.contains(corrected))
            SaidAloud(
              answerSpoken(corrected, _c.slots, now, unit: widget.unit),
            ),
          if (tooClose) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            AnswerPair(
              key: newest ? _waysOn : null,
              first: PillButton(
                label: 'Change the race',
                size: PillButtonSize.compact,
                onPressed: () => _fix(PlanAnswer.race),
              ),
              second: PillButton(
                label: 'Build without a race',
                size: PillButtonSize.compact,
                kind: PillButtonKind.quietOnPhoto,
                onPressed: _c.removeRace,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
        ],
        CoachAnswer(
          key: newest ? _question : null,
          text: message.text,
          onReport: () => unawaited(_report(message)),
          reported: _reported.contains(message),
        ),
      ],
    );
  }
}
