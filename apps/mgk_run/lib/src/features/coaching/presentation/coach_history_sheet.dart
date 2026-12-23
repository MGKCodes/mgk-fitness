import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import '../domain/coach_memory.dart';
import 'chat_controller.dart';
import 'chat_widgets.dart';
import 'coach_page.dart';

/// Takes its route away when the account on the phone changes.
///
/// A session can expire with one of these open, and it would stay over whatever
/// came next, the other account's words on it. Removed rather than popped,
/// because it need not be the top one, and at once rather than slid away.
mixin _ClosesWithTheAccount<T extends StatefulWidget> on State<T> {
  ChatController get _conversation;

  late final ValueNotifier<int> _changes = _conversation.accountChanges;

  @override
  void initState() {
    super.initState();
    _changes.addListener(_close);
  }

  @override
  void dispose() {
    _changes.removeListener(_close);
    super.dispose();
  }

  void _close() {
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    Navigator.of(context).removeRoute(route);
  }
}

/// Previous conversations with the coach, and one of them read back.
///
/// **This is where the old behaviour went.** The dock used to reopen on
/// whatever was last said, however long ago, which is what let the coach read a
/// week-old exchange as current (ADR-0025). Sessions stop that, and the cost is
/// that a runner no longer finds last week's conversation waiting for them. So
/// it is kept, and it is here — the same words, in a place that says plainly
/// they are over.
///
/// **Read-only by construction.** There is no composer, and nothing here loads
/// a past conversation back into [ChatController]: reopening an old transcript
/// to write into it is exactly the endless chat this feature ends. Saying
/// something new starts a new conversation, and the sheet says so.
///
/// Special-category data (CLAUDE.md rule 6): these are the runner's own words
/// about their body, drawn on their own screen. Nothing here logs.
class PastConversationsSheet extends StatefulWidget {
  const PastConversationsSheet({super.key, required this.controller});

  final ChatController controller;

  /// Opens the list over whatever is on screen.
  static Future<void> show(
    BuildContext context, {
    required ChatController controller,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    useSafeArea: true,
    builder: (_) => PastConversationsSheet(controller: controller),
  );

  @override
  State<PastConversationsSheet> createState() => _PastConversationsSheetState();
}

class _PastConversationsSheetState extends State<PastConversationsSheet>
    with _ClosesWithTheAccount {
  @override
  ChatController get _conversation => widget.controller;

  /// Null while loading, empty when there is nothing to show. The two are
  /// different states and a list that draws its empty message during the load
  /// tells a runner with ten conversations that they have none.
  List<CoachConversationSummary>? _conversations;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final found = await widget.controller.pastConversations();
    if (!mounted) return;
    setState(() => _conversations = found);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // The same clamped ceiling as the conversation sheet, and for the same
    // reason: a layout pass that reports no height must not take the sheet down
    // with an ArgumentError from `clamp`.
    final available = media.size.height - media.padding.top;
    final ceiling = (available - 8).clamp(0.0, double.infinity);
    final height = (available * 0.62).clamp(0.0, ceiling);

    return SizedBox(
      height: height,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheet),
          ),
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
              _header(context),
              Expanded(child: _body()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.screen,
      AppSpacing.xs,
      AppSpacing.md,
      AppSpacing.sm,
    ),
    child: Row(
      children: <Widget>[
        Expanded(child: Text('Previous conversations', style: AppType.finding)),
        AppIconButton(
          icon: Icons.close,
          tooltip: 'Close',
          onPressed: () => Navigator.of(context).maybePop(),
          size: 22,
          color: AppColors.textQuiet,
        ),
      ],
    ),
  );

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
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          0,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        child: Text(
          'Nothing here yet. Conversations you have with your coach are kept '
          'once they end, so you can read them back.',
          style: AppType.text(16, color: AppColors.textBody, line: 24),
        ),
      );
    }

    final now = DateTime.now();
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        0,
        AppSpacing.screen,
        AppSpacing.lg,
      ),
      child: RuledTable(
        rows: <RuledRow>[
          for (final conversation in conversations)
            _row(conversation, now, () => _open(context, conversation)),
        ],
      ),
    );
  }

  /// One row of the list: when it was, how long it ran, and what opened it.
  ///
  /// The opening line is what makes this a list a person recognises themselves
  /// in. A column of dates is a filing cabinet.
  RuledRow _row(
    CoachConversationSummary conversation,
    DateTime now,
    VoidCallback onTap,
  ) {
    final opening = conversation.opening?.trim();
    final quiet = AppType.text(14, color: AppColors.textLabel, line: 19);
    return RuledRow(
      height: 60,
      onTap: onTap,
      cells: <RuledCell>[
        RuledCell(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        dayLabel(conversation.lastTurnAt, now),
                        style: quiet,
                      ),
                    ),
                    Text(
                      conversation.turns == 1
                          ? '1 message'
                          : '${conversation.turns} messages',
                      style: quiet,
                    ),
                  ],
                ),
                if (opening != null && opening.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    opening,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.text(16, line: 22),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Opens one conversation, read back.
  void _open(BuildContext context, CoachConversationSummary conversation) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PastConversationScreen(
          controller: widget.controller,
          summary: conversation,
        ),
      ),
    );
  }
}

/// One past conversation, read back in the order it was spoken.
///
/// A page rather than a sheet over a sheet: this is somewhere a runner reads
/// rather than glances, and it can be long. It stands on the Coach tab's own
/// ground, so it reads as the same conversation, over.
class PastConversationScreen extends StatefulWidget {
  const PastConversationScreen({
    super.key,
    required this.controller,
    required this.summary,
  });

  final ChatController controller;
  final CoachConversationSummary summary;

  @override
  State<PastConversationScreen> createState() => _PastConversationScreenState();
}

class _PastConversationScreenState extends State<PastConversationScreen>
    with _ClosesWithTheAccount {
  @override
  ChatController get _conversation => widget.controller;

  List<CoachTurn>? _turns;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final turns = await widget.controller.readBack(widget.summary.id);
    if (!mounted) return;
    setState(() => _turns = turns);
  }

  @override
  Widget build(BuildContext context) {
    final turns = _turns;
    final now = DateTime.now();

    return CoachPage(
      title: dayLabel(widget.summary.lastTurnAt, now),
      onBack: () => Navigator.of(context).maybePop(),
      child: turns == null
          ? const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: CoachFade(
                    child: ListView(
                      padding: CoachFade.padding,
                      children: <Widget>[
                        for (int i = 0; i < turns.length; i++)
                          _bubble(turns, i, now),
                      ],
                    ),
                  ),
                ),
                // Said out loud rather than left to be inferred from a
                // missing composer. A runner who cannot see why they are not
                // able to type will assume it is broken.
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screen,
                    vertical: AppSpacing.sm,
                  ),
                  child: Text(
                    'This conversation has ended. Anything you say to your '
                    'coach now starts a new one.',
                    style: AppType.text(
                      14,
                      color: AppColors.textLabel,
                      line: 20,
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _bubble(List<CoachTurn> turns, int i, DateTime now) {
    final turn = turns[i];
    final previous = i == 0 ? null : turns[i - 1];
    final crossesDay = previous != null && !_sameDay(previous.at, turn.at);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (crossesDay)
          DayDivider(label: dayLabel(turn.at, now))
        else if (previous != null)
          SizedBox(height: turn.isUser ? AppSpacing.xl : AppSpacing.lg),
        // As the live conversation draws it, so one read back looks like the
        // one that was had. Selectable: nothing here takes the long press.
        if (turn.isUser)
          QuestionBubble(turn.text)
        else
          SelectableText(turn.text, style: AppType.answer),
      ],
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
