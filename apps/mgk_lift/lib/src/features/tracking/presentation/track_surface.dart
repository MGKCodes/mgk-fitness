import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../../coaching/domain/coach_note.dart';
import '../../onboarding/domain/walkthrough_spot.dart';
import '../../planning/domain/standing_plan.dart';
import '../../stats/domain/training_stats.dart';
import '../../sync/presentation/backup_messages.dart';
import '../../sync/presentation/backup_scheduler.dart';
import '../domain/progression.dart';
import '../domain/session.dart';
import '../domain/template_movement.dart';
import 'today_lines.dart';
import 'today_opening.dart';
import 'today_week.dart';
import 'today_words.dart';

/// **Today** — the front page, and the part that has to work in a basement.
///
/// This is the surface a lifter opens standing at a rack. Everything here is
/// offline-first: the on-device database owns a session in progress, and
/// Supabase is backup and cross-device store, never the source of truth for a
/// set being logged right now. A gym with no signal is the normal case, not the
/// edge case.
///
/// **Rebuilt for 3.0.0 in Lift's own look** (decision 0012). It opens on the
/// day itself:
///
/// - the day's name in the black cut over the photograph;
/// - the session as a sheet, a square to a set, with the weight each lift
///   opens at;
/// - what the coach noticed about it, for a subscriber;
/// - the one button that acts on it.
///
/// The week (TR4) and the last session (TR6) are under that, for whoever
/// scrolls. The saved workouts are not here (TR3): *Start a session* opens
/// them.
class TrackSurface extends StatelessWidget {
  const TrackSurface({
    super.key,
    this.onStartSession,
    this.onOpenLibrary,
    this.openSession,
    this.log = const <Session>[],
    this.plan,
    this.today,
    this.onStartPlanned,
    this.movedDay,
    this.onOpenSession,
    this.onOpenPlan,
    this.backup,
    this.onBackupAction,
    this.isSignedIn = false,
    this.opensWith,
    this.massUnit = MassUnit.kilograms,
    this.noteFor,
    this.onAskCoach,
  });

  /// What a planned day's session opens with: its lifts in order, each with the
  /// sets and weight `Progression.next` gives it.
  ///
  /// Handed in and not worked out here, because the caller is also what starts
  /// the session: asked in one place, the sheet cannot promise a weight the
  /// session does not open with. Null shows the plan's sets and reps with no
  /// weights.
  final List<OpeningLift> Function(String day)? opensWith;

  /// The unit weights are shown in.
  final MassUnit massUnit;

  /// What the coach has to say about a planned day before it is started, or
  /// null for nothing. Asked only for the day this screen is offering, and
  /// only while it is still to do.
  ///
  /// **Null for anybody who has not bought the coach.** The caller decides
  /// that, and what is in a note (`CoachNotes.before`); this only places it.
  final CoachNote? Function(String day)? noteFor;

  /// Sends a note's question to the coach.
  final ValueChanged<String>? onAskCoach;

  /// Where backup stands. A notice appears **only when something needs the
  /// lifter** — see [trackBackupMessage]; null or all well shows nothing.
  final BackupStatus? backup;

  /// What the notice's action does — retry, sign in, or review in Settings.
  final ValueChanged<BackupAction>? onBackupAction;

  /// Whether an account is signed in, so the first session's line promises a
  /// backup only to somebody who has one. A new lifter is signed out, and a
  /// session logged then stays on the phone until they sign in.
  final bool isSignedIn;

  /// Resumes the open session, and starts a blank one in a build with no
  /// library to choose from. Null while the recorder is not wired up, which
  /// reads as an unavailable action rather than an error.
  final VoidCallback? onStartSession;

  /// Opens *Your workouts*, which is what *Start a session* does (TR2): a
  /// saved workout or a blank session is one more tap from there. Null is a
  /// build with no on-device database, and the button starts a blank session
  /// instead.
  final VoidCallback? onOpenLibrary;

  /// The open session — usually because the app was killed mid-workout. The
  /// one state where the lifter has genuinely lost their place, so the screen
  /// says what they were doing, not only that something is open.
  final Session? openSession;

  /// Finished sessions, for the week and the last one.
  final List<Session> log;

  /// The live block, when there is one. Null is the free tier's honest state,
  /// not a degraded one.
  final StandingPlan? plan;

  /// Injected so "what is today" is testable without waiting for Thursday.
  final DateTime? today;

  /// Starts a planned session, given the day of the split it is.
  final ValueChanged<String>? onStartPlanned;

  /// Another day's session, brought forward to today from Plan (R8, *Do it
  /// today*). It takes today's place on this screen, and says where it came
  /// from.
  final String? movedDay;

  /// Opens a finished session's own page, from *Last session*.
  final ValueChanged<Session>? onOpenSession;

  /// Opens the Plan tab, from *This week*. Only used when there is a plan to
  /// open onto: sending somebody without one to the tab that sells it, from a
  /// card about their own week, would be an advert dressed as a fact.
  final VoidCallback? onOpenPlan;

  DateTime get _now => today ?? DateTime.now();

  /// The planned day that is today's, whether by the calendar or brought
  /// forward. A moved day beats the calendar: somebody chose it.
  String? get _todays {
    final p = plan;
    if (p == null) return null;
    final moved = movedDay;
    if (moved != null && p.dayOrder.contains(moved)) return moved;
    return p.dayFor(_now);
  }

  static const AssetImage _photo = AssetImage(
    'assets/images/backgrounds/hero_sign_in.webp',
  );

  @override
  Widget build(BuildContext context) {
    final status = backup;
    final notice = status == null ? null : trackBackupMessage(status);
    final now = _now;

    final finished = <Session>[
      for (final s in log)
        if (!s.isInProgress) s,
    ]..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final last = finished.isEmpty ? null : finished.first;
    final day = _TodayState.of(
      now: now,
      open: openSession,
      plan: plan,
      plannedDay: _todays,
      movedDay: movedDay,
      finished: finished,
    );

    final inset = MediaQuery.paddingOf(context);
    final top = math.max(inset.top, AppSpacing.md) + AppSpacing.xs;
    final caps = MediaQuery.textScalerOf(context).scale(LiftType.floor) * 1.25;

    return Material(
      color: AppColors.ground,
      child: LayoutBuilder(
        builder: (context, box) => _UnderClock(
          height: inset.top,
          child: SingleChildScrollView(
            child: Stack(
              children: <Widget>[
                // Goes up with the page, so nothing is read over it but the
                // day it belongs to.
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: (box.maxHeight * 0.446).clamp(240, 420),
                  child: const PhotoGround(
                    image: _photo,
                    alignment: Alignment(0, -0.1),
                    scrim: <ScrimStop>[
                      (0, 0.78),
                      (0.22, 0.42),
                      (0.5, 0.4),
                      (0.86, 0.96),
                      (1, 1),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    top,
                    AppSpacing.screen,
                    // The tabs float over this one. The shell says how much
                    // room they take, the phone's own inset included, as the
                    // bottom padding.
                    AppSpacing.xxl + inset.bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _Caps(date: shortDate(now), count: _count(day, finished)),
                      FootOf(
                        room:
                            box.maxHeight -
                            top -
                            caps -
                            inset.bottom -
                            _aboveTabs,
                        least: AppSpacing.xl,
                        most: 160,
                        child: Entrance(
                          child: _Day(
                            now: now,
                            state: day,
                            lifts: _lifts(day),
                            unit: massUnit,
                            notice: notice,
                            onBackupAction: onBackupAction,
                            onResume: onStartSession,
                            // With no library there is nothing to pick from,
                            // so starting is a blank session.
                            onPick: onOpenLibrary ?? onStartSession,
                            hasLibrary: onOpenLibrary != null,
                            onStartPlanned: onStartPlanned,
                            isSignedIn: isSignedIn,
                            note:
                                day.kind == _TodayKind.planned &&
                                    day.plannedDay != null
                                ? noteFor?.call(day.plannedDay!)
                                : null,
                            onAskCoach: onAskCoach,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                      Entrance(
                        index: 1,
                        child: TodayWeek(
                          now: now,
                          finished: finished,
                          plan: plan,
                          // A rest day has already said what is next.
                          showNext: day.kind != _TodayKind.rest,
                          onOpenPlan: onOpenPlan,
                        ),
                      ),

                      // Skipped when the day above is already showing this
                      // session: the same session twice on one screen reads
                      // as a bug, however correct both copies are.
                      if (last == null || last.id != day.done?.id) ...<Widget>[
                        const SizedBox(height: AppSpacing.xxl),
                        Entrance(
                          index: 2,
                          child: TodayLastSession(
                            session: last,
                            onOpen: onOpenSession,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Between the day's last button and the tabs, clear of the fade above them.
  static const double _aboveTabs = 24;

  /// What the planned day opens with. Without [opensWith], the plan's own sets
  /// and reps and no weight.
  List<OpeningLift> _lifts(_TodayState day) {
    final planned = day.plannedDay;
    if (day.kind != _TodayKind.planned || planned == null) {
      return const <OpeningLift>[];
    }
    if (opensWith case final opensWith?) return opensWith(planned);
    return <OpeningLift>[
      for (final slot in plan?.slots[planned] ?? const <MovementSlot>[])
        (
          movement: slot.movement,
          next: NextSets(
            sets: List<({int reps, double weightKg})>.filled(slot.sets, (
              reps: slot.reps,
              weightKg: 0,
            )),
            call: ProgressionCall.first,
          ),
        ),
    ];
  }

  /// `Session 3 of 4`: which of the week's planned sessions this one is.
  ///
  /// Null when that is not true of what is on screen: no plan, a rest day, a
  /// session that is not one of the plan's, or more done than were planned.
  /// Sessions outside the plan are not counted, so an extra one on Sunday does
  /// not make Monday's the second of four.
  String? _count(_TodayState day, List<Session> finished) {
    final plan = this.plan;
    if (plan == null) return null;

    bool isPlans(Session s) =>
        (s.templateId != null && plan.workoutIds.contains(s.templateId)) ||
        plan.dayOrder.any((d) => d.toLowerCase() == s.name.toLowerCase());
    final monday = TrainingStats.startOfWeek(_now);
    bool thisWeek(Session s) =>
        !TrainingStats.startOfWeek(s.startedAt).isBefore(monday);
    final before = finished.where((s) => thisWeek(s) && isPlans(s));

    final int number;
    switch (day.kind) {
      case _TodayKind.planned:
        number = before.length + 1;
      case _TodayKind.open:
        final open = day.open!;
        if (!isPlans(open) || !thisWeek(open)) return null;
        number = before.length + 1;
      case _TodayKind.done:
        final done = day.done!;
        if (!isPlans(done)) return null;
        number = before
            .where((s) => !s.startedAt.isAfter(done.startedAt))
            .length;
      case _TodayKind.rest || _TodayKind.free || _TodayKind.first:
        return null;
    }
    final of = plan.weekdays.length;
    return number > of ? null : 'Session $number of $of';
  }
}

/// What today is, decided once so the headline and the button cannot disagree.
enum _TodayKind {
  /// A session is open. Resuming beats everything: a second start on top of
  /// one already running is a lie about what happens.
  open,

  /// The plan has a session today and it has not been done.
  planned,

  /// Trained already today.
  done,

  /// The plan has nothing today.
  rest,

  /// No plan, nothing today, but a log.
  free,

  /// Nothing logged, ever.
  first,
}

class _TodayState {
  const _TodayState._(
    this.kind, {
    this.open,
    this.plannedDay,
    this.movedFrom,
    this.done,
    this.next,
  });

  factory _TodayState.of({
    required DateTime now,
    required Session? open,
    required StandingPlan? plan,
    required String? plannedDay,
    required String? movedDay,
    required List<Session> finished,
  }) {
    if (open != null) return _TodayState._(_TodayKind.open, open: open);

    final todays = <Session>[
      for (final s in finished)
        if (sameDay(s.startedAt, now)) s,
    ];

    if (plan != null && plannedDay != null) {
      // A planned session is named for its day, which is how it is recognised
      // as done. A day that is a saved workout is also done by any session
      // started from that workout, whatever it ended up being called.
      final planned = plannedDay.toLowerCase();
      final workout = plan.workoutFor(plannedDay);
      for (final s in todays) {
        if (s.name.toLowerCase() == planned ||
            (workout != null && s.templateId == workout)) {
          return _TodayState._(_TodayKind.done, done: s);
        }
      }
      String? movedFrom;
      if (plannedDay == movedDay) {
        final i = plan.dayOrder.indexOf(plannedDay);
        if (i >= 0 && i < plan.weekdays.length) {
          movedFrom = kWeekdays[plan.weekdays[i] - 1];
        }
      }
      return _TodayState._(
        _TodayKind.planned,
        plannedDay: plannedDay,
        movedFrom: movedFrom,
      );
    }

    if (todays.isNotEmpty) {
      return _TodayState._(_TodayKind.done, done: todays.first);
    }
    if (plan != null) {
      return _TodayState._(
        _TodayKind.rest,
        next: nextPlanned(plan, now.weekday),
      );
    }
    return _TodayState._(finished.isEmpty ? _TodayKind.first : _TodayKind.free);
  }

  final _TodayKind kind;
  final Session? open;
  final String? plannedDay;

  /// `Thursday`, when today's planned day was brought forward.
  final String? movedFrom;

  /// The session this screen is showing as done.
  final Session? done;

  final ({String day, int weekday})? next;
}

/// The date, and where the week stands, over the photograph.
class _Caps extends StatelessWidget {
  const _Caps({required this.date, required this.count});

  final String date;
  final String? count;

  @override
  Widget build(BuildContext context) {
    // Wraps rather than shrinks: at a large text size the two do not share a
    // line.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.xs,
      children: <Widget>[
        CapLabel(date, color: AppColors.textPrimary),
        if (count case final count?) CapLabel(count, color: AppColors.textSoft),
      ],
    );
  }
}

/// Darkens the strip behind the phone's clock once the page has moved under
/// it, so the two are never read on top of each other.
class _UnderClock extends StatefulWidget {
  const _UnderClock({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  State<_UnderClock> createState() => _UnderClockState();
}

class _UnderClockState extends State<_UnderClock> {
  bool _moved = false;

  bool _onScroll(ScrollNotification scroll) {
    final moved = scroll.metrics.pixels > AppSpacing.xl;
    if (moved != _moved) setState(() => _moved = moved);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.child,
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          // A little past the clock, to go out rather than stop in a line.
          height: widget.height + AppSpacing.md,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _moved ? 1 : 0,
              duration: AppMotion.fast,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: PhotoGround.gradient(
                    AppColors.ground,
                    const <ScrimStop>[(0, 0.94), (0.7, 0.9), (1, 0)],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The day: what it is, what is in it, and the button that acts on it (TR1).
/// One object, so the answer and the action cannot drift apart.
class _Day extends StatelessWidget {
  const _Day({
    required this.now,
    required this.state,
    required this.lifts,
    required this.unit,
    required this.notice,
    required this.onBackupAction,
    required this.onResume,
    required this.onPick,
    required this.hasLibrary,
    required this.onStartPlanned,
    required this.isSignedIn,
    required this.note,
    required this.onAskCoach,
  });

  final DateTime now;
  final _TodayState state;

  /// What a planned day opens with. Empty in every other state.
  final List<OpeningLift> lifts;
  final MassUnit unit;

  final BackupMessage? notice;
  final ValueChanged<BackupAction>? onBackupAction;

  /// What the coach noticed about the session on offer.
  final CoachNote? note;
  final ValueChanged<String>? onAskCoach;

  /// Whether a session logged now backs up. See [TrackSurface.isSignedIn].
  final bool isSignedIn;

  /// Whether [onPick] opens *Your workouts*, or has only a blank session to
  /// offer.
  final bool hasLibrary;

  /// Back into the open session.
  final VoidCallback? onResume;

  /// To *Your workouts*, to choose what to start.
  final VoidCallback? onPick;

  final ValueChanged<String>? onStartPlanned;

  @override
  Widget build(BuildContext context) {
    final (name, line, more) = _words(context);
    final lines = switch (state.kind) {
      _TodayKind.planned => openingLines(lifts, unit),
      _TodayKind.open => openLines(state.open!, unit),
      _TodayKind.done => doneLines(state.done!, unit),
      _ => const <SheetLine>[],
    };
    final weighed = lines.any((l) => l.end.isNotEmpty);
    final pick = onPick;

    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        // The photograph is bright in the middle, and on a short phone a full
        // day climbs into it. The day brings its own ground with it.
        const Positioned(
          left: -AppSpacing.screen,
          right: -AppSpacing.screen,
          top: 0,
          bottom: 0,
          child: _Ground(),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (notice case final notice?) ...<Widget>[
              _BackupNotice(message: notice, onAction: onBackupAction),
              const SizedBox(height: AppSpacing.lg),
            ],
            DayName(name),
            const SizedBox(height: 6),
            Text(
              line,
              style: LiftType.text(
                15,
                weight: LiftType.semi,
                color: AppColors.textSoft,
                height: 1.3,
              ),
            ),
            if (more != null) ...<Widget>[
              const SizedBox(height: 2),
              Text(
                more,
                style: LiftType.text(
                  15,
                  color: AppColors.textBody,
                  height: 1.35,
                ),
              ),
            ],
            if (lines.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              SetSheet(
                lines: lines,
                // With no weight known there is no column to head.
                endHeader: weighed ? unit.suffix : '',
                endWidth: weighed ? 52 : 0,
              ),
            ],
            if (note case final note?) ...<Widget>[
              const SizedBox(height: 14),
              _note(note),
            ],
            SizedBox(height: lines.isEmpty ? AppSpacing.xl : AppSpacing.md),
            // What the walkthrough lights first (ADR-0006), and, when this
            // button is the way to *Your workouts*, second: TR3 put the saved
            // workouts behind it. Resuming and starting the plan open no
            // workouts, so neither is lit for them.
            WalkthroughTarget(
              id: WalkthroughSpot.start,
              child: WalkthroughTarget(
                id: _opensWorkouts ? WalkthroughSpot.workouts : null,
                child: _primary(),
              ),
            ),
            // On a planned day the button starts the plan, so starting
            // something else is under it, quietly: offered, not pushed.
            if (state.kind == _TodayKind.planned && pick != null)
              WalkthroughTarget(
                id: hasLibrary ? WalkthroughSpot.workouts : null,
                child: QuietAction(
                  label: 'Start something else',
                  onPressed: pick,
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// The note in the coach's frame: what it noticed, the sets behind it, and
  /// the question, when there is one to send.
  ///
  /// The question is written out because pressing the frame sends exactly it
  /// (decision 0011). With nothing to ask, or nobody to ask it of, the frame
  /// is a statement and has no arrow.
  Widget _note(CoachNote note) {
    final ask = note.ask;
    final send = onAskCoach;
    final said = '${note.headline}. ${note.detail}';
    if (ask == null || send == null) return CoachFrame(line: said);
    return CoachFrame(line: '$said\nAsk: $ask', onTap: () => send(ask));
  }

  /// Whether the day's own button opens *Your workouts*: it picks, rather than
  /// resuming or starting the plan, in a build with a library.
  bool get _opensWorkouts =>
      hasLibrary &&
      state.kind != _TodayKind.open &&
      state.kind != _TodayKind.planned;

  /// The button, for what today is.
  Widget _primary() {
    final start = onStartPlanned;
    return switch (state.kind) {
      _TodayKind.open => SlabButton(
        label: 'Resume session',
        onPressed: onResume,
      ),
      _TodayKind.planned => SlabButton(
        label: 'Start session',
        onPressed: start == null ? null : () => start(state.plannedDay!),
      ),
      _TodayKind.done => SlabButton(
        label: 'Start another session',
        onPressed: onPick,
      ),
      // A rest day is an answer, so nothing here pushes a session. One is
      // still a tap away, offered rather than encouraged.
      _TodayKind.rest => SlabButton(
        label: 'Start a session anyway',
        filled: false,
        onPressed: onPick,
      ),
      _TodayKind.free || _TodayKind.first => SlabButton(
        label: 'Start a session',
        onPressed: onPick,
      ),
    };
  }

  /// The day's name, the line under it, and what there is to add.
  (String, String, String?) _words(BuildContext context) {
    // Short sentences side by side, as "5 lifts. 15 sets."
    String said(List<String> parts) => <String>[
      for (final p in parts) '${p[0].toUpperCase()}${p.substring(1)}.',
    ].join(' ');

    switch (state.kind) {
      case _TodayKind.open:
        final open = state.open!;
        final sets = open.completedSets;
        final count = open.exercises.length;
        final today = sameDay(open.startedAt, now);
        return (
          open.name,
          said(<String>[
            // The app knowing something the lifter has forgotten, and saying
            // so: a session a day old is still theirs to finish.
            if (!today) 'left open ${agoOf(open.startedAt, now)}',
            if (sets > 0) '${countOf(sets, 'set')} in',
            if (count > 0) countOf(count, 'lift'),
            if (today) 'started ${clockOf(context, open.startedAt)}',
          ]),
          null,
        );
      case _TodayKind.planned:
        final sets = lifts.fold<int>(0, (n, l) => n + l.next.sets.length);
        return (
          state.plannedDay!,
          said(<String>[
            if (lifts.isEmpty)
              'no lifts in it yet'
            else ...<String>[
              countOf(lifts.length, 'lift'),
              countOf(sets, 'set'),
            ],
            if (state.movedFrom != null) 'moved from ${state.movedFrom}',
          ]),
          null,
        );
      case _TodayKind.done:
        final done = state.done!;
        return (
          done.name,
          said(<String>[
            'done at ${clockOf(context, done.endedAt ?? done.startedAt)}',
            spanOf(lengthOf(done)),
            countOf(done.completedSets, 'set'),
          ]),
          null,
        );
      case _TodayKind.rest:
        final next = state.next;
        return (
          'Rest',
          next == null
              ? 'Nothing owed today.'
              : 'Next: ${next.day} on ${kWeekdays[next.weekday - 1]}.',
          null,
        );
      case _TodayKind.free:
        return (
          'Lift',
          'No session yet today.',
          hasLibrary
              ? 'Pick a workout, or start blank.'
              : 'Add movements as you go.',
        );
      case _TodayKind.first:
        // **The backup half only for somebody with an account.** This said
        // "and backs up when you are back" to everybody, which on a new
        // install, signed out, promised something that does not happen: the
        // session stays on the phone until they sign in. The walkthrough says
        // so where it lights Settings, and this screen, under the
        // walkthrough's first step, must not contradict it.
        return (
          'Lift',
          'Ready when you are.',
          isSignedIn
              ? 'Log a session set by set. It works with no signal and backs '
                    'up when you are back.'
              : 'Log a session set by set. It works with no signal.',
        );
    }
  }
}

/// The ground the day stands on, coming up through the photograph behind its
/// name and solid by the line under it.
class _Ground extends StatelessWidget {
  const _Ground();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          height: 110,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: PhotoGround.gradient(
                AppColors.ground,
                const <ScrimStop>[(0, 0), (0.6, 0.45), (1, 0.9)],
              ),
            ),
          ),
        ),
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: PhotoGround.gradient(
                AppColors.ground,
                const <ScrimStop>[(0, 0.9), (0.2, 1), (1, 1)],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The one line backup gets on Today, when it needs the lifter: a workout the
/// server refused, a sign-in that lapsed, a failure with work waiting, or work
/// waiting with no connection. Above the day's name, and gone the moment the
/// thing it is about is resolved.
class _BackupNotice extends StatelessWidget {
  const _BackupNotice({required this.message, required this.onAction});

  final BackupMessage message;
  final ValueChanged<BackupAction>? onAction;

  @override
  Widget build(BuildContext context) {
    final act = onAction;
    final label = switch (message.action) {
      BackupAction.retry => 'Retry',
      BackupAction.signIn => 'Sign in',
      BackupAction.review => 'Review',
      BackupAction.none => null,
    };
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: EdgeInsets.only(
        left: AppSpacing.md,
        right: label == null ? 12 : 0,
      ),
      decoration: BoxDecoration(
        color: AppColors.ground.withValues(alpha: 0.82),
        border: Border.all(color: AppColors.choiceEdge),
        borderRadius: CoachFrame.radius,
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.cloud_off_outlined,
            size: 18,
            color: AppColors.textLabel,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Text(
                message.text,
                style: LiftType.text(
                  14,
                  weight: LiftType.medium,
                  color: AppColors.textSoft,
                  height: 1.3,
                ),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          if (label != null && act != null)
            QuietAction(label: label, onPressed: () => act(message.action)),
        ],
      ),
    );
  }
}
