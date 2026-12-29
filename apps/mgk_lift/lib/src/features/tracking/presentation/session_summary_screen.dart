import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../../coaching/domain/coach_note.dart';
import '../../coaching/presentation/coach_note_block.dart';
import '../../health/presentation/figure_tiles.dart';
import '../../stats/presentation/exercise_stats_screen.dart';
import '../../sync/presentation/backup_messages.dart';
import '../../sync/presentation/backup_scheduler.dart';
import '../data/exercise_lookup.dart';
import '../domain/previous_performance.dart';
import '../domain/session.dart';
import '../domain/session_summary.dart';
import 'feel_choice.dart';
import 'session_header.dart';
import 'session_lines.dart';
import 'set_foot.dart';
import 'summary_lines.dart';
import 'today_words.dart';

/// What a session was, shown once, immediately after it ends.
///
/// **This is the screen that was missing.** Finishing a session popped straight
/// back to Track, so the last thing a lifter saw of an hour's work was the
/// button that ended it. Everything they had just done was in the database and
/// nowhere on screen, and the only way to look at it was to go and find the
/// session again on Profile.
///
/// It reads as a record rather than a celebration: the total lifted, the
/// session as the sheet it was logged on with each lift held against last
/// time, what that means for the next one, and one question (decision 0014).
///
/// **Pushed with `pushReplacement`, not on top.** The session screen underneath
/// is showing a session that no longer exists: its clock would tick, and its
/// Finish button would call `finish()` on a recorder with nothing open. Backing
/// out of this therefore lands on Today, which is where the lifter is going
/// anyway.
class SessionSummaryScreen extends StatefulWidget {
  const SessionSummaryScreen({
    super.key,
    required this.session,
    this.massUnit = MassUnit.kilograms,
    this.log = const <Session>[],
    this.backup,
    this.onOpenCoach,
    this.onEdit,
    this.onDelete,
    this.onOpenMovement,
    this.coachNote,
    this.noteAfter,
    this.onAskCoach,
    this.onFeel,
  });

  /// What the session means for the next one, from the coach. Null says
  /// nothing, which is most sessions and everybody who has not bought the
  /// coach. Never shown from the log: it is about the next session as it stood
  /// then, and that session has since happened.
  final CoachNote? coachNote;

  /// Works that note out from the session, and again when how it felt is
  /// answered, because the answer can change what the next one opens with.
  /// Stands in for [coachNote] when that is not given.
  final CoachNote? Function(Session session)? noteAfter;

  /// Sends the note's question to the coach.
  final ValueChanged<String>? onAskCoach;

  /// Keeps the answer to "How did it feel?", or null for one taken back. Null
  /// does not ask, and neither does a session opened from the log.
  final Future<void> Function(SessionFeel? feel)? onFeel;

  /// Opened from the log rather than from Finish: the same layout, read, with
  /// **Edit** and **Delete** at its foot. Either being set is what makes it the
  /// history's view of the session.
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  bool get fromHistory => onEdit != null || onDelete != null;

  /// The session as it was finished. Must have ended — see [SessionSummary.of].
  final Session session;

  /// What the lifter works in. Storage stays kilograms regardless.
  final MassUnit massUnit;

  /// The finished sessions **before** this one, which is what makes a personal
  /// best possible to detect and what "last time" is read from. An empty log is
  /// a real state — a first session — and reads as no bests and no comparisons
  /// rather than as an error.
  final List<Session> log;

  /// Whether this session is backed up, under its name. Null is a build with
  /// no server, where there is nothing to say beyond the log.
  final BackupHooks? backup;

  /// Opens the coach, from the mark at the top. **Null hides the mark** rather
  /// than showing one that leads nowhere — there is no coach in an offline
  /// build.
  final VoidCallback? onOpenCoach;

  /// Opens a movement's stats (R9), from its name. Null opens them here, over
  /// this session and [log]; the shell passes its own, over the whole log as
  /// it changes, for a session opened from the history.
  final ValueChanged<String>? onOpenMovement;

  @override
  State<SessionSummaryScreen> createState() => _SessionSummaryScreenState();
}

class _SessionSummaryScreenState extends State<SessionSummaryScreen> {
  static final ExerciseLookup _lookup = ExerciseLookup();

  late final SessionSummary _summary = SessionSummary.of(
    widget.session,
    log: widget.log,
  );

  /// Each lift as it was last time. Leaves this session out, or "last time"
  /// would be the sets on the same row.
  late final Map<String, PreviousPerformance?> _previous =
      <String, PreviousPerformance?>{
        for (final e in widget.session.exercises)
          e.name: PreviousPerformance.of(
            widget.log,
            e.name,
            excludeSessionId: widget.session.id,
          ),
      };

  late SessionFeel? _feel = widget.session.feel;
  late CoachNote? _note =
      widget.coachNote ?? widget.noteAfter?.call(widget.session);

  void _openMovement(String name) {
    final open = widget.onOpenMovement;
    if (open != null) return open(name);
    ExerciseStatsScreen.open(
      context,
      name: name,
      log: <Session>[widget.session, ...widget.log],
      catalogue: _lookup.find(name),
      massUnit: widget.massUnit,
    );
  }

  /// Leaves the summary, then opens the coach.
  ///
  /// **In that order, and the first finished before the second starts.** The
  /// coach is a tab under this screen, so the shell has to be what is showing
  /// by the time it is asked: over this screen it would open its sheet
  /// instead. It also matches what the action means: the record has been read,
  /// and the conversation is the next thing rather than a layer over it.
  Future<void> _openCoach() async {
    final open = widget.onOpenCoach;
    if (open == null) return;
    await Navigator.of(context).maybePop();
    open();
  }

  /// Leaves the summary, then asks. The same order as [_openCoach], for the
  /// same reason.
  Future<void> _askCoach(String question) async {
    final ask = widget.onAskCoach;
    if (ask == null) return;
    await Navigator.of(context).maybePop();
    ask(question);
  }

  void _show(SessionFeel? feel) => setState(() {
    _feel = feel;
    if (widget.noteAfter case final noteAfter?) {
      _note = noteAfter(widget.session.withFeel(feel));
    }
  });

  /// Shows the answer and what it changes at once, and keeps it behind that.
  Future<void> _answer(SessionFeel? feel) async {
    final before = _feel;
    _show(feel);
    try {
      await widget.onFeel?.call(feel);
    } on Object {
      // Shown and not kept, it would promise a weight the next session does
      // not open with. Unless they have answered again since.
      if (!mounted || _feel != feel) return;
      _show(before);
      AppToast.show(context, 'That was not saved. Try again.');
    }
  }

  void _leave() => unawaited(Navigator.of(context).maybePop());

  /// A phone narrower than this has thinner margins, as in the session.
  bool get _narrow => MediaQuery.sizeOf(context).width < 360;
  double get _margin => _narrow ? AppSpacing.lg : AppSpacing.screen;
  bool get _large => MediaQuery.textScalerOf(context).scale(10) > 13;

  @override
  Widget build(BuildContext context) {
    final history = widget.fromHistory;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final side = EdgeInsets.symmetric(horizontal: _margin);

    return Scaffold(
      backgroundColor: AppColors.groundLive,
      // In the scaffold's own place for it, so what Finish did to the saved
      // workout is said above the button and never over it.
      bottomNavigationBar: history
          ? null
          : Padding(
              padding: EdgeInsets.fromLTRB(
                _margin,
                8,
                _margin,
                // The strip the phone keeps for itself is the gap.
                bottom > 0 ? bottom : 12,
              ),
              // One way out (12). Nothing is owed here: the workout was asked
              // about at Finish, and the question above is never required.
              child: SlabButton(label: 'Done', onPressed: _leave),
            ),
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _header(),
            Expanded(
              child: CustomScrollView(
                slivers: <Widget>[
                  SliverPadding(
                    padding: side,
                    sliver: SliverToBoxAdapter(child: _record()),
                  ),
                  // What comes next sits at the foot, over the button, when
                  // the session leaves room.
                  SliverPadding(
                    padding: side,
                    sliver: SliverFillRemaining(
                      hasScrollBody: false,
                      child: Column(
                        mainAxisAlignment: history
                            ? MainAxisAlignment.start
                            : MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: history ? _past(bottom) : _next(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    final history = widget.fromHistory;
    final backup = widget.backup;
    return _Header(
      title: history
          ? '${_summary.name}, ${shortDate(widget.session.startedAt)}'
          : '${_summary.name}, done',
      margin: _margin,
      history: history,
      onLeave: _leave,
      onOpenCoach: widget.onOpenCoach == null || history ? null : _openCoach,
      // At the top, where it is seen first (14): backing up, and then gone; or
      // why not, with the one thing that fixes it.
      backup: backup == null || history
          ? null
          : _BackupLine(hooks: backup, session: widget.session),
    );
  }

  /// What was done: the total, the figures and the sheet.
  Widget _record() {
    PreviousPerformance? previous(String lift) => _previous[lift];
    final lifts = widget.session.exercises;
    final compared = comparesWithLast(widget.session, previous: previous);
    final noLoad = _summary.volume == Mass.zero;
    final best = _best();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _total(),
        // Room for the tail of the comma in a total.
        const SizedBox(height: AppSpacing.md),
        // One height, though a long time is drawn smaller to fit.
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final (i, (label, figure)) in <(String, String)>[
                ('Time', _clock(_summary.duration)),
                // It leads, with no load to lead with.
                if (!noLoad) ('Sets', '${_summary.workingSets}'),
                ('Lifts', '${_summary.movements}'),
              ].indexed) ...<Widget>[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: FigureTile(
                    label: label,
                    figure: figure,
                    minHeight: 66,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (HealthTiles.any(widget.session.figures)) ...<Widget>[
          const SizedBox(height: 8),
          HealthTiles(figures: widget.session.figures),
        ],
        if (best != null) ...<Widget>[const SizedBox(height: 10), best],
        if (lifts.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          SetSheet(
            lines: finishedLines(
              widget.session,
              widget.massUnit,
              previous: previous,
            ),
            endHeader: compared ? 'vs last' : '',
            endWidth: _large ? 128 : 72,
            nameLines: 3,
            numbered: allNumbered(widget.session),
            onLine: (i) => _openMovement(lifts[i].name),
          ),
        ],
      ],
    );
  }

  /// One number leads: the load moved, or the sets for a session with no load
  /// in it, which then carries its own word so a bare "6" is not left to be
  /// guessed at.
  Widget _total() {
    final noLoad = _summary.volume == Mass.zero;
    final sets = _summary.workingSets;
    final total = noLoad
        ? sets.toDouble()
        : _summary.volume.displayValue(widget.massUnit);
    final unit = noLoad
        ? (sets == 1 ? 'set' : 'sets')
        : widget.massUnit.suffix.toUpperCase();
    // Whole numbers on the way up, so only the figure it lands on can have a
    // decimal.
    String written(double n) =>
        totalOf(n == total ? total : n.roundToDouble());
    HeroFigure hero(String figure) => HeroFigure(
      figure,
      size: 72,
      unit: unit,
      semanticsLabel:
          '${written(total)} ${noLoad ? unit : '${widget.massUnit.suffix} lifted'}',
    );
    // Counted up on arrival only. Opening last Tuesday from the log is looking
    // something up.
    if (widget.fromHistory) return hero(written(total));
    return CountUp(
      value: total,
      format: written,
      builder: (text, _) => hero(text),
    );
  }

  /// The session's new bests (R7), as the rest between sets says one. Null
  /// says nothing, which is most sessions.
  Widget? _best() {
    final bests = _summary.personalBests;
    if (bests.isEmpty) return null;
    if (bests.length == 1) {
      final b = bests.single;
      return BestNotice(
        headline: 'New best: ${b.movement}',
        detail: bestDetail(b.set, b.beat, widget.massUnit),
      );
    }
    final names = <String>[for (final b in bests) b.movement];
    return BestNotice(
      headline: '${bests.length} new bests',
      detail:
          '${names.take(names.length - 1).join(', ')} and ${names.last}, '
          'each past its best.',
    );
  }

  /// What it means for the next session.
  List<Widget> _next() => <Widget>[
    if (_note case final note?) ...<Widget>[
      const SizedBox(height: 12),
      CoachNoteBlock(
        note: note,
        onAsk: widget.onAskCoach == null ? null : _askCoach,
      ),
    ],
    if (widget.onFeel != null) ...<Widget>[
      const SizedBox(height: 12),
      FeelChoice(chosen: _feel, onChoose: _answer),
    ],
    const SizedBox(height: 4),
  ];

  /// What can be done to a session that is over.
  List<Widget> _past(double bottom) => <Widget>[
    const SizedBox(height: AppSpacing.xl),
    if (widget.onEdit != null)
      SlabButton(
        label: 'Edit session',
        filled: false,
        onPressed: widget.onEdit,
      ),
    const SizedBox(height: AppSpacing.sm),
    if (widget.onDelete != null)
      Center(
        child: AppTextButton(
          label: 'Delete session',
          onPressed: widget.onDelete,
          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
        ),
      ),
    SizedBox(height: AppSpacing.lg + bottom),
  ];

  static String _clock(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }
}

/// Which session this was, and the way out.
class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.margin,
    required this.history,
    required this.onLeave,
    required this.onOpenCoach,
    required this.backup,
  });

  /// `Push, done`, or `Push, Wed 23 Sep` from the log.
  final String title;
  final double margin;

  /// From the log there is a page to go back to, so the way out is an arrow.
  final bool history;

  /// Safe and unguarded: the session is finished and written, and nothing on
  /// this screen is owed.
  final VoidCallback onLeave;

  final VoidCallback? onOpenCoach;

  /// Where backup stands, under the name. Null says nothing.
  final Widget? backup;

  @override
  Widget build(BuildContext context) {
    final name = Semantics(
      header: true,
      label: title,
      excludeSemantics: true,
      child: Text(
        title.toUpperCase(),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: LiftType.cap(color: AppColors.textPrimary),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(
        left: history ? 8 : margin,
        // The cross is drawn in the middle of its 48, so this lines it up with
        // the edge of the sheet.
        right: history ? margin : margin - 13,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (history)
                AppIconButton(
                  onPressed: onLeave,
                  icon: backIcon(context),
                  color: AppColors.textLabel,
                  tooltip: 'Back',
                ),
              Expanded(child: name),
              if (onOpenCoach case final open?) CoachMark(onPressed: open),
              if (!history)
                AppIconButton(
                  onPressed: onLeave,
                  icon: Icons.close,
                  color: AppColors.textPrimary,
                  tooltip: 'Close',
                ),
            ],
          ),
          ?backup,
        ],
      ),
    );
  }
}

/// Where this session stands, under its name (14).
///
/// *Backing up…*, then **gone** once it has: a line that says "Backed up."
/// for as long as the screen is open is a line nobody needs. On a failure, the
/// reason and the one thing that fixes it. Signed out, *Saved on this phone.*
/// and nothing more — the account card's rule, that it reports and does not
/// sell. The words are [sessionBackupMessage]'s.
///
/// **Live.** Finish is a checkpoint, and the run it starts lands a couple of
/// seconds after this screen does, so the line changes under the lifter's eyes.
class _BackupLine extends StatelessWidget {
  const _BackupLine({required this.hooks, required this.session});

  final BackupHooks hooks;
  final Session session;

  /// The message without the reassurance every state opens with: the line is
  /// what backup is doing, and the session being on the phone is the summary's
  /// whole premise.
  static String _short(String text) {
    const saved = 'Saved on this phone. ';
    return text.startsWith(saved) ? text.substring(saved.length) : text;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<BackupStatus>(
      valueListenable: hooks.status,
      builder: (context, status, _) {
        final message = sessionBackupMessage(
          status,
          sessionId: session.id,
          finishedAt: session.endedAt ?? session.startedAt,
        );
        final done = message.text == 'Backed up.';
        return AnimatedSize(
          duration: AppMotion.base,
          curve: AppMotion.standard,
          alignment: Alignment.topCenter,
          child: done
              ? const SizedBox(width: double.infinity)
              : _line(status, message),
        );
      },
    );
  }

  Widget _line(BackupStatus status, BackupMessage message) {
    final action = switch (message.action) {
      BackupAction.retry when hooks.onRetry != null => ('Retry', hooks.onRetry),
      BackupAction.signIn when hooks.onSignIn != null => (
        'Sign in',
        hooks.onSignIn,
      ),
      _ => null,
    };
    final trouble =
        status.retrying ||
        status.state == BackupState.expired ||
        status.state == BackupState.failed;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: <Widget>[
          Icon(
            trouble
                ? Icons.cloud_off_outlined
                : status.state == BackupState.running
                ? Icons.cloud_upload_outlined
                : Icons.smartphone_outlined,
            size: 16,
            color: AppColors.textLabel,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                _short(message.text),
                style: LiftType.text(
                  14,
                  color: AppColors.textQuiet,
                  height: 1.3,
                ),
              ),
            ),
          ),
          if (action case (final label, final onTap))
            AppTextButton(
              label: label,
              onPressed: onTap,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 13),
                minimumSize: const Size(48, 48),
                textStyle: LiftType.text(15, weight: LiftType.bold),
              ),
            ),
        ],
      ),
    );
  }
}
