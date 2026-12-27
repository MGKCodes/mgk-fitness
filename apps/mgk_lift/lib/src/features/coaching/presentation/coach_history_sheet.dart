import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../domain/coach.dart';
import 'coach_conversation.dart';
import 'day_label.dart';

/// Previous conversations with the coach, and one of them read back.
///
/// **This is where the old behaviour went.** The coach used to reopen on
/// whatever was last said, however long ago, which is what let it read a
/// month-old exchange as current (ADR-0002). Sessions stop that, and the cost
/// is that a lifter no longer finds last week's conversation waiting for them.
/// So it is kept, and it is here — the same words, in a place that says plainly
/// they are over.
///
/// **Read-only by construction.** There is no composer, and nothing here loads
/// a past conversation back into [CoachScreen]: reopening an old transcript to
/// write into it is exactly the endless chat this feature ends. Saying
/// something new starts a new conversation, and the sheet says so.
class PastConversationsSheet extends StatefulWidget {
  const PastConversationsSheet({
    super.key,
    required this.transcript,
    this.liveConversationId,
    this.now,
  });

  final CoachTranscript transcript;

  /// The conversation on screen behind this, left out of the list.
  ///
  /// "Previous" means previous. Listing the live one offers to open a
  /// read-only copy of what the lifter is already looking at.
  final String? liveConversationId;

  /// Passed rather than read, so a preview of this screen shows the same
  /// labels on a Saturday as it did on a Thursday.
  final DateTime? now;

  static Future<void> show(
    BuildContext context, {
    required CoachTranscript transcript,
    String? liveConversationId,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    useSafeArea: true,
    builder: (_) => PastConversationsSheet(
      transcript: transcript,
      liveConversationId: liveConversationId,
    ),
  );

  @override
  State<PastConversationsSheet> createState() => _PastConversationsSheetState();
}

class _PastConversationsSheetState extends State<PastConversationsSheet> {
  /// Null while loading, empty when there is nothing to show.
  ///
  /// **The two are different states.** A list that draws its empty message
  /// during the load tells a lifter with ten conversations that they have none.
  List<CoachConversationSummary>? _conversations;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final found = await widget.transcript.conversations(limit: 20);
    if (!mounted) return;
    setState(() {
      _conversations = <CoachConversationSummary>[
        for (final c in found)
          if (c.id != widget.liveConversationId) c,
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // A clamped ceiling: a layout pass that reports no height must not take the
    // sheet down with an ArgumentError from `clamp`.
    final available = media.size.height - media.padding.top;
    final ceiling = (available - 8).clamp(0.0, double.infinity);
    final height = (available * 0.62).clamp(0.0, ceiling);

    return SizedBox(
      height: height,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.ground,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheet),
          ),
          border: Border(top: BorderSide(color: AppColors.choiceEdge)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Padding(
                padding: EdgeInsets.only(top: AppSpacing.md),
                child: SheetHandle(bottomSpacing: 0),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.xs,
                  AppSpacing.md,
                  AppSpacing.xs,
                ),
                child: Row(
                  children: <Widget>[
                    const Expanded(
                      child: CapLabel(
                        'Previous conversations',
                        color: AppColors.textPrimary,
                      ),
                    ),
                    AppIconButton(
                      icon: Icons.close,
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).maybePop(),
                      size: 22,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
              ),
              Expanded(child: _body()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body() {
    final conversations = _conversations;
    if (conversations == null) {
      return const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (conversations.isEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          0,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        child: Text(
          'Nothing here yet. Conversations you have with your coach are kept '
          'once they end, so you can read them back.',
          style: LiftType.text(16, color: AppColors.textBody, height: 1.4),
        ),
      );
    }

    final now = widget.now ?? DateTime.now();
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        0,
        AppSpacing.screen,
        AppSpacing.lg,
      ),
      itemCount: conversations.length,
      itemBuilder: (BuildContext context, int i) => _ConversationRow(
        conversation: conversations[i],
        now: now,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PastConversationScreen(
              transcript: widget.transcript,
              summary: conversations[i],
              // The same clock the row was labelled with. Reading
              // DateTime.now() here made the title say "5 Aug" under a row
              // that said "Yesterday" -- the two disagreeing about the same
              // conversation, which is worse than either being wrong alone.
              now: now,
            ),
          ),
        ),
      ),
    );
  }
}

/// One row: when it was, how much was said, and what opened it.
class _ConversationRow extends StatelessWidget {
  const _ConversationRow({
    required this.conversation,
    required this.now,
    required this.onTap,
  });

  final CoachConversationSummary conversation;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final opening = conversation.opening?.trim();
    return PressScale(
      onTap: onTap,
      child: Semantics(
        button: true,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: const BoxDecoration(
            // A colour, so the whole row takes the press.
            color: Colors.transparent,
            border: Border(top: BorderSide(color: AppColors.hairline)),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // Side by side, or one under the other at large text.
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: AppSpacing.md,
                      children: <Widget>[
                        CapLabel(dayLabel(conversation.lastTurnAt, now)),
                        Text(
                          conversation.turns == 1
                              ? '1 message'
                              : '${conversation.turns} messages',
                          style: LiftType.text(13, color: AppColors.textLabel),
                        ),
                      ],
                    ),
                    if (opening != null && opening.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        opening,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: LiftType.text(
                          16,
                          weight: LiftType.medium,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              const Icon(
                Icons.chevron_right,
                size: 20,
                color: AppColors.textLabel,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One past conversation, read back in the order it was spoken.
///
/// **A screen rather than a sheet, and with no composer.** A sheet with a text
/// field at the bottom is an invitation to carry on, and carrying on is the one
/// thing this cannot do — the turns are over, and the coach is not holding
/// them in mind any more. The footer says that rather than leaving somebody to
/// discover it by looking for a box that is not there.
class PastConversationScreen extends StatefulWidget {
  const PastConversationScreen({
    super.key,
    required this.transcript,
    required this.summary,
    this.now,
  });

  final CoachTranscript transcript;
  final CoachConversationSummary summary;

  /// The clock the title is dated against, passed rather than read.
  ///
  /// It has to be the one the row that opened this was labelled with, or the
  /// two disagree about the same conversation.
  final DateTime? now;

  @override
  State<PastConversationScreen> createState() => _PastConversationScreenState();
}

class _PastConversationScreenState extends State<PastConversationScreen> {
  List<CoachTurn>? _turns;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final turns = await widget.transcript.fullTranscript(widget.summary.id);
    if (!mounted) return;
    setState(() => _turns = turns);
  }

  @override
  Widget build(BuildContext context) {
    final turns = _turns;
    return Scaffold(
      backgroundColor: AppColors.ground,
      appBar: AppBar(
        backgroundColor: AppColors.ground,
        title: CapLabel(
          dayLabel(widget.summary.lastTurnAt, widget.now ?? DateTime.now()),
          color: AppColors.textPrimary,
        ),
      ),
      body: SafeArea(
        child: turns == null
            ? const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : Column(
                children: <Widget>[
                  Expanded(
                    child: ConversationView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screen,
                        AppSpacing.sm,
                        AppSpacing.screen,
                        AppSpacing.sm,
                      ),
                      children: <Widget>[
                        for (final turn in turns)
                          ConversationTurn(
                            text: turn.body,
                            fromCoach: turn.fromCoach,
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screen,
                      AppSpacing.sm,
                      AppSpacing.screen,
                      AppSpacing.md,
                    ),
                    child: Text(
                      'This conversation has ended. Anything you say now starts '
                      'a new one.',
                      style: LiftType.text(
                        14,
                        color: AppColors.textLabel,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
