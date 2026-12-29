import 'dart:async';

import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../data/supabase_coach_reports.dart';
import '../domain/coach_report.dart';
import 'chat_controller.dart';
import 'chat_entry.dart';
import 'chat_widgets.dart';
import 'coach_check_in.dart';
import 'coach_history_sheet.dart';
import 'coach_page.dart';
import 'coach_report_sheet.dart';
import 'coach_reportable.dart';
import 'lookup_words.dart';

/// The conversation with the coach: the Coach tab, once the coach may answer.
///
/// **A tab, where it was a sheet, and before that a dock.** The dock sat on one
/// screen and spent 76pt of it; the sheet opened from anywhere and hid behind
/// an unlabelled C. In 2.0.0 the coach is one of the four things the app is.
///
/// The controller is unchanged. It never knew it was in a dock, or a sheet.
class CoachConversation extends StatefulWidget {
  const CoachConversation({
    super.key,
    required this.controller,
    this.draft,
    this.suggestions = const <String>[],
    this.unit = UnitSystem.metric,
    this.beforeSend,
    this.onRefused,
    this.reporter = const SupabaseCoachReports(),
    this.checkIn,
    this.onAdjust,
  });

  final ChatController controller;

  /// What the runner is writing, when somebody else has to keep it. Null keeps
  /// it here, for as long as this is on screen.
  final TextEditingController? draft;

  final List<String> suggestions;
  final UnitSystem unit;

  /// Asked before anything typed or tapped here is sent, and nothing is sent
  /// unless it answers true.
  ///
  /// The conversation only shows once the runner has agreed to the coach
  /// sending their training, so this is normally a quick yes. It is here so the
  /// rule belongs to the place things are sent from, rather than to however
  /// the conversation came to be on screen: a suggestion sends on one tap, and
  /// a tap should not be able to outrun a withdrawn permission. Null asks
  /// nothing, which is what a test of the conversation on its own wants.
  final Future<bool> Function()? beforeSend;

  /// Called when a turn came back refused for something the runner can settle,
  /// or when this opens on one that did. Null leaves it as a line of words.
  final ValueChanged<CoachRefusal>? onRefused;

  /// Where a reply the runner reports goes. A long press on any of the
  /// coach's replies opens the report sheet.
  final CoachReporter reporter;

  /// What the coach made of the week that has just ended, or null. At the top,
  /// above whatever is being said.
  final String? checkIn;

  /// Opens the way to change the week ahead. Null draws no button.
  final VoidCallback? onAdjust;

  @override
  State<CoachConversation> createState() => _CoachConversationState();
}

class _CoachConversationState extends State<CoachConversation> {
  late final TextEditingController _input =
      widget.draft ?? TextEditingController();
  final ScrollController _scroll = ScrollController();

  /// Replies reported from here, so each says so under it.
  final Set<ChatEntry> _reported = <ChatEntry>{};

  /// Whether the runner was reading the end, and how tall the view was, so the
  /// keyboard opening does not leave the last line behind it.
  bool _atEnd = true;

  /// The check-in that was reported, so that another is not marked as it.
  String? _reportedCheckIn;
  double? _viewport;

  ChatController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_onChange);
    // A conversation picked up where it was left opens on the last thing said.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // One with nothing in it opens on the check-in, which is read from its
      // first line.
      if (_scroll.hasClients && !(_c.isEmpty && widget.checkIn != null)) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
      // One that arrived while the runner was on another tab.
      _handOverRefusal();
    });
  }

  void _handOverRefusal() {
    if (!mounted) return;
    if (_c.refusal case final CoachRefusal refusal) {
      widget.onRefused?.call(refusal);
    }
  }

  @override
  void didUpdateWidget(CoachConversation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_onChange);
    _c.addListener(_onChange);
  }

  @override
  void dispose() {
    _c.removeListener(_onChange);
    if (widget.draft == null) _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    setState(() {});
    _handOverRefusal();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: AppMotion.base,
        curve: AppMotion.entrance,
      );
    });
  }

  Future<void> _send() async {
    final message = _input.text.trim();
    if (message.isEmpty || !_c.canSend) return;
    // Cleared only once it is going, so a runner who says "Not now" keeps what
    // they typed.
    if (!await _mayAsk() || !mounted) return;
    _input.clear();
    unawaited(_c.send(message));
  }

  /// A question the runner picked rather than typed. See [_empty] for why this
  /// is not [_send].
  Future<void> _ask(String text) async {
    if (!_c.canSend) return;
    if (!await _mayAsk() || !mounted) return;
    unawaited(_c.ask(text));
  }

  Future<bool> _mayAsk() async {
    final gate = widget.beforeSend;
    return gate == null || await gate();
  }

  Future<void> _report(ChatEntry entry) async {
    final sent = await reportCoachReply(
      context,
      reply: entry.text,
      reporter: widget.reporter,
    );
    if (sent && mounted) setState(() => _reported.add(entry));
  }

  Future<void> _reportCheckIn(String text) async {
    final sent = await reportCoachReply(
      context,
      reply: text,
      reporter: widget.reporter,
    );
    if (sent && mounted) setState(() => _reportedCheckIn = text);
  }

  List<Widget> get _checkIn => switch (widget.checkIn) {
    null => const <Widget>[],
    final String text => <Widget>[
      CoachCheckIn(
        text: text,
        onAdjust: widget.onAdjust,
        onReport: () => unawaited(_reportCheckIn(text)),
        reported: _reportedCheckIn == text,
      ),
      const SizedBox(height: AppSpacing.xl),
    ],
  };

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical) _atEnd = n.metrics.extentAfter < 1;
    return false;
  }

  bool _onMetrics(ScrollMetricsNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    final before = _viewport;
    final now = n.metrics.viewportDimension;
    _viewport = now;
    if (before == null || now >= before || !_atEnd) return false;
    if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    return false;
  }

  @override
  Widget build(BuildContext context) => CoachPage(
    // The way back to what was said before. A conversation ends when the
    // session window lapses, so opening the app no longer puts last week's
    // transcript in front of the runner. This is where it went.
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // A conversation used to end only by being left alone for half an
        // hour, which nobody can see from here. Asked for on the first phone
        // that had the tab: "there is no way to start a new conversation?"
        // Only while there is one to end, and never over a reply still coming.
        if (!_c.isEmpty)
          AppIconButton(
            icon: Icons.add_comment_outlined,
            tooltip: 'New conversation',
            size: 24,
            color: AppColors.textQuiet,
            onPressed: _c.isAnswering
                ? null
                : () => unawaited(_c.startNewSession()),
          ),
        AppIconButton(
          icon: Icons.history,
          tooltip: 'Previous conversations',
          size: 24,
          color: AppColors.textQuiet,
          onPressed: () =>
              unawaited(PastConversationsSheet.show(context, controller: _c)),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          // A tap on the page puts the keyboard away; a tab has no close
          // button to do it.
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            // Putting the keyboard away is a courtesy to a thumb. Read out, it
            // would be one nameless button the size of the conversation.
            excludeFromSemantics: true,
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: _onMetrics,
              child: NotificationListener<ScrollNotification>(
                onNotification: _onScroll,
                child: CoachFade(
                  child: _c.isEmpty && !_c.isBusy ? _empty() : _transcript(),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
          child: MessageComposer(
            controller: _input,
            enabled: _c.canSend,
            needsText: true,
            onSend: () => unawaited(_send()),
          ),
        ),
      ],
    ),
  );

  /// Settled against the composer: this is a whole screen now, and a short
  /// exchange belongs near the field the next line is typed in.
  Widget _column(List<Widget> children) => ConversationView(
    controller: _scroll,
    anchor: ConversationAnchor.bottom,
    padding: CoachFade.padding,
    children: children,
  );

  Widget _transcript() {
    final entries = _c.entries;
    final now = DateTime.now();

    // Built eagerly rather than lazily: a transcript is bounded by what has
    // been said in one conversation, and each row needs the row before it to
    // know whether it crosses a day.
    return _column(<Widget>[
      ..._checkIn,
      for (int i = 0; i < entries.length; i++)
        ..._turn(entries[i], i == 0 ? null : entries[i - 1], now),
      if (_c.isBusy || _c.isProposing)
        // The day it was asked on, as the line under the answer will have it.
        CoachThinking(
          lookingUpLine(_c.lookingUp, today: entries.lastOrNull?.at ?? now),
        ),
      // Next to the message it refers to rather than stranded above the
      // composer.
      if (_c.error case final String error) CoachProblem(error),
    ]);
  }

  Iterable<Widget> _turn(ChatEntry entry, ChatEntry? previous, DateTime now) {
    final at = entry.at;
    final crossesDay =
        at != null &&
        previous != null &&
        (previous.at == null || !_sameDay(previous.at!, at));
    return <Widget>[
      if (crossesDay)
        DayDivider(label: dayLabel(at, now))
      else if (previous != null)
        // A question starts something new; an answer belongs to what is
        // above it.
        SizedBox(height: entry.isUser ? AppSpacing.xl : AppSpacing.lg),
      if (entry.isUser)
        QuestionBubble(entry.text)
      else ...<Widget>[
        CoachAnswer(
          text: entry.text,
          onReport: () => unawaited(_report(entry)),
          reported: _reported.contains(entry),
        ),
        if (lookedAtLine(entry.lookedUp, today: at ?? now)
            case final String line)
          CoachLookedAtLine(line),
        if (entry.proposal case final CoachProposal proposal)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.lg),
            child: ProposalCard(
              proposal: proposal,
              unit: widget.unit,
              onApply: () => unawaited(_c.applyProposal(entry)),
              onDecline: () => _c.declineProposal(entry),
            ),
          ),
      ],
    ];
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Nothing said yet. Openers rather than instructions: a runner should not
  /// have to think of a question before anything has been offered.
  Widget _empty() => _column(<Widget>[
    ..._checkIn,
    Semantics(
      header: true,
      child: Text(
        // Held together, so a phone too narrow for one line breaks it in
        // the middle and not before the last word.
        'Your coach has read\u00A0your\u00A0runs',
        style: AppType.text(
          26,
          weight: FontWeight.w600,
          tracking: -0.5,
          line: 32,
        ),
      ),
    ),
    const SizedBox(height: AppSpacing.sm),
    Text(
      widget.suggestions.isEmpty
          ? 'And your plan. Ask about any of it.'
          : 'And your plan. Ask about any of it, or start with one of these.',
      style: AppType.text(16, color: AppColors.textBody, line: 24),
    ),
    if (widget.suggestions.isNotEmpty) ...<Widget>[
      const SizedBox(height: AppSpacing.lg),
      RuledTable(
        rows: <RuledRow>[
          for (final suggestion in widget.suggestions)
            RuledRow(
              height: 56,
              // `ask`, not `send`: a suggested question starts its own
              // conversation. It is a subject a surface raised rather than the
              // next line of one the runner was already having, and continuing
              // into it is how a half-finished exchange about a sore calf
              // becomes the context for "how has my training been going".
              onTap: () => unawaited(_ask(suggestion)),
              cells: <RuledCell>[
                RuledCell(
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.sm,
                    ),
                    child: Text(
                      suggestion,
                      style: AppType.text(
                        16,
                        weight: FontWeight.w500,
                        line: 22,
                      ),
                    ),
                  ),
                ),
                const RuledCell.fit(
                  Padding(
                    padding: EdgeInsets.only(left: AppSpacing.md),
                    child: Icon(
                      Icons.arrow_forward,
                      size: 18,
                      color: AppColors.textLabel,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    ],
    if (_c.error case final String error) CoachProblem(error),
  ]);
}

/// What the coach looked at before answering, under the answer: "Looked at:
/// your run on Monday 21 December".
///
/// Written here from what was asked for, never by the model. An answer from the
/// brief alone has no line, rather than one saying nothing was looked at.
class CoachLookedAtLine extends StatelessWidget {
  const CoachLookedAtLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.md),
    child: Text(
      text,
      style: AppType.text(
        14,
        weight: FontWeight.w500,
        color: AppColors.textQuiet,
        line: 20,
      ),
    ),
  );
}

/// What the coach said: plain text across the page. Only the runner's side has
/// a bubble.
class CoachAnswer extends StatelessWidget {
  const CoachAnswer({
    super.key,
    required this.text,
    required this.onReport,
    required this.reported,
  });

  final String text;

  /// A model wrote it, and Play's policy on AI-generated content wants it
  /// reportable where it is read. It takes the long press selection would.
  final VoidCallback onReport;
  final bool reported;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      LongPressToReport(
        onReport: onReport,
        child: Text(text, style: AppType.answer),
      ),
      if (reported) const ReportedNote(),
    ],
  );
}

/// The coach composing a reply: its orb, with what it is doing beside it.
class CoachThinking extends StatelessWidget {
  const CoachThinking(this.lookingUp, {super.key});

  /// What it is looking up, or null while it only thinks.
  final String? lookingUp;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.lg),
    child: Row(
      children: <Widget>[
        const CoachOrb(),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            lookingUp ?? 'Thinking…',
            style: AppType.text(15, color: AppColors.textLabel, line: 22),
          ),
        ),
      ],
    ),
  );
}

/// Why there is no answer, in the server's words where it gave any.
class CoachProblem extends StatelessWidget {
  const CoachProblem(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.lg),
    child: Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.error_outline,
              size: 18,
              color: AppColors.textQuiet,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: AppType.text(15, color: AppColors.textBody, line: 22),
            ),
          ),
        ],
      ),
    ),
  );
}
