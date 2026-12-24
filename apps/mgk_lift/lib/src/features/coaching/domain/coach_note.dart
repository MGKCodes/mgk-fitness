import 'package:meta/meta.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../stats/domain/training_stats.dart';
import '../../tracking/domain/progression.dart';
import '../../tracking/domain/session.dart';

/// What a note is about, in the order one is chosen over another.
enum CoachNoteKind {
  /// Back to a lift after weeks away, so it opens a step lighter.
  returning,

  /// A lift that has gone several sessions without getting past a set.
  stalled,

  /// A weight coming down, because the first set fell short twice.
  back,

  /// A weight going up, because every set reached its reps.
  up,

  /// A weight that earned a rise and is held, because the session was all out.
  held,

  /// A rep or two from the weight going up.
  close,
}

/// One thing the coach says first, and the evidence for it.
///
/// ## Worked out by the app, not asked of the model
///
/// The coach waited to be asked, and nobody asked: it sat behind its mark with
/// everything the log knew, while the app's own rule quietly decided that a
/// bench press went up today. A note is that rule said out loud, at the two
/// moments it matters: before a session and after one.
///
/// It is arithmetic over the log, so it costs nothing, works with no signal,
/// says the same thing twice running, and can be tested. Everything in it is a
/// figure the lifter can check against their own sets. What the model is for is
/// the conversation a note starts ([ask]).
@immutable
class CoachNote {
  const CoachNote({
    required this.kind,
    required this.headline,
    required this.detail,
    this.ask,
  });

  final CoachNoteKind kind;

  /// One line, in the coach's voice.
  final String headline;

  /// The sets behind it.
  final String detail;

  /// A question the lifter can send the coach with one tap, in their own
  /// words and complete in itself. Null when the note is the whole of it.
  ///
  /// **The lifter's question, not the coach's line carried over.** The coach
  /// function takes no history from the app: a client that could supply what
  /// the coach had said could put words in its mouth. So the conversation
  /// starts with a question that needs nothing before it, and the coach
  /// answers it from the same log the note was worked out from.
  final String? ask;
}

/// A movement as a session asks for it: how many sets, of how many reps.
@immutable
class AskedMovement {
  const AskedMovement(
    this.name, {
    required this.sets,
    this.reps,
    this.equipment,
  });

  final String name;
  final int sets;

  /// Null for "what you usually do", as a saved workout has it.
  final int? reps;

  /// The catalogue's, for the size of a step. See [Progression.defaultStep].
  final String? equipment;
}

/// Chooses the one note worth saying.
///
/// ## One at a time
///
/// A session of six movements has six things that could be said, and a coach
/// who says all six has said nothing. The order is [CoachNoteKind]'s: what
/// needs a decision first (back after weeks away, a lift that has stopped, a
/// weight coming down), then the good news, then the nearly.
///
/// ## Most sessions get none
///
/// Every weight holding is the ordinary case and is not remarked on. The
/// movement's own card already says why its weight is what it is.
///
/// ## The same sums as the session
///
/// Every weight here is [Progression.next]'s, asked the way the session asks
/// it, so the note cannot promise a weight the session does not open with.
abstract final class CoachNotes {
  /// The counts of sessions without moving at which a stall is said.
  ///
  /// **Said at three and at six, and not in between.** Three is the first
  /// point it is a pattern and not a bad day. Six is where the coach's own
  /// guidance says an accessory is worth replacing. Said at every count it
  /// would be on the card every week, and a stall during a hard month is a
  /// sensible outcome, not something to be reminded of.
  static const List<int> stallAt = <int>[3, 6];

  /// How many reps short, across every set, still counts as nearly there.
  static const int closeBy = 2;

  /// How many lifts are named before the rest are counted.
  static const int _named = 3;

  /// The note for a session about to start, or null.
  ///
  /// [movements] is the session as it will open, [log] every session there
  /// is, [now] the moment it opens.
  static CoachNote? before({
    required List<AskedMovement> movements,
    required List<Session> log,
    required DateTime now,
    MassUnit unit = MassUnit.kilograms,
  }) => _choose(
    <_Reading>[
      for (final m in _distinct(movements)) _Reading.of(m, log, now, unit),
    ],
    unit,
    after: false,
  );

  /// The note for a session just finished, or null: what it means for the
  /// next one.
  ///
  /// [movements] is what the session was started from, when it was started
  /// from a workout or a plan; a movement not in it is read as it was done.
  /// [log] may hold [session] or not.
  static CoachNote? after({
    required Session session,
    required List<Session> log,
    List<AskedMovement> movements = const <AskedMovement>[],
    MassUnit unit = MassUnit.kilograms,
    String? Function(String movement)? equipmentOf,
  }) {
    if (session.isInProgress) return null;
    final asked = <String, AskedMovement>{
      for (final m in movements) _key(m.name): m,
    };
    final done = <AskedMovement>[];
    for (final exercise in session.exercises) {
      // Only what was lifted today. "Today" about a movement left unticked
      // would be a sentence about a set nobody did.
      final sets = exercise.workingSets.where((s) => s.reps >= 1).length;
      if (sets == 0) continue;
      done.add(
        asked[_key(exercise.name)] ??
            AskedMovement(
              exercise.name,
              sets: sets,
              equipment: equipmentOf?.call(exercise.name),
            ),
      );
    }
    final all = <Session>[
      session,
      for (final s in log)
        if (s.id != session.id) s,
    ];
    final at = session.endedAt ?? session.startedAt;
    return _choose(
      <_Reading>[
        for (final m in _distinct(done)) _Reading.of(m, all, at, unit),
      ],
      unit,
      after: true,
    );
  }

  static CoachNote? _choose(
    List<_Reading> read,
    MassUnit unit, {
    required bool after,
  }) {
    if (read.isEmpty) return null;
    return _returning(read, unit) ??
        _stalled(read, unit) ??
        _back(read, unit, after: after) ??
        _up(read, unit, after: after) ??
        _held(read, unit, after: after) ??
        _close(read, unit, after: after);
  }

  static CoachNote? _returning(List<_Reading> read, MassUnit unit) {
    final back = <_Reading>[
      for (final r in read)
        if (r.next.call == ProgressionCall.returning) r,
    ];
    if (back.isEmpty) return null;
    // The shortest of them, so "5 weeks or more" is true of every one.
    final weeks = back
        .map((r) => r.next.weeksAway ?? Progression.gapWeeks)
        .reduce((a, b) => a < b ? a : b);
    if (back.length == 1) {
      final r = back.single;
      return CoachNote(
        kind: CoachNoteKind.returning,
        headline: '${r.name} opens a step lighter',
        detail:
            '${_moved(r, unit)}. '
            '$weeks weeks since you did it.',
        ask:
            'I am coming back to ${r.plain} after $weeks weeks. '
            'How should I ease back in?',
      );
    }
    final same = back.every((r) => r.next.weeksAway == weeks);
    return CoachNote(
      kind: CoachNoteKind.returning,
      headline: '${back.length} lifts open a step lighter',
      detail:
          '${_list(<String>[for (final r in back) r.name])}. '
          '$weeks weeks${same ? '' : ' or more'} since you did them.',
      ask:
          'I am back after $weeks weeks away. '
          'How should I ease back in?',
    );
  }

  static CoachNote? _stalled(List<_Reading> read, MassUnit unit) {
    for (final r in read) {
      final stall = r.stall;
      if (stall == null) continue;
      // A weight that is moving next time is not a lift that has stopped,
      // whatever its top set has been doing.
      final call = r.next.call;
      // Nor is one that earned its rise and is held for a session.
      if (r.next.feel != null) continue;
      if (call != ProgressionCall.hold && call != ProgressionCall.reps) {
        continue;
      }
      return CoachNote(
        kind: CoachNoteKind.stalled,
        headline: '${r.name} has not moved in ${stall.sessions} sessions',
        detail:
            'The set to beat is still '
            '${stall.bar.weight.label(unit)} × ${stall.bar.reps}.',
        ask:
            'My ${r.plain} has not moved in ${stall.sessions} sessions. '
            'What should I change?',
      );
    }
    return null;
  }

  static CoachNote? _back(
    List<_Reading> read,
    MassUnit unit, {
    required bool after,
  }) {
    for (final r in read) {
      if (r.next.call != ProgressionCall.back) continue;
      final w = r.next.weight?.label(unit);
      return CoachNote(
        kind: CoachNoteKind.back,
        headline: '${r.name} comes down ${after ? 'next time' : 'today'}',
        detail:
            '${_moved(r, unit)}. The first set came up short '
            '${after ? 'for the second session running' : 'twice running'}.',
        ask:
            'My ${r.plain} is coming down to $w. '
            'What went wrong, and how do I build back up?',
      );
    }
    return null;
  }

  static CoachNote? _up(
    List<_Reading> read,
    MassUnit unit, {
    required bool after,
  }) {
    final up = <_Reading>[
      for (final r in read)
        if (r.next.call == ProgressionCall.up) r,
    ];
    if (up.isEmpty) return null;
    final when = after ? 'next time' : 'today';
    final then = after ? 'today' : 'last time';
    if (up.length == 1) {
      final r = up.single;
      final n = r.next.sets.length;
      final all = n == 1
          ? 'the set of ${r.next.target}'
          : 'all $n sets of ${r.next.target}';
      final easy = r.next.feel == null ? '' : ', and said it was easy';
      return CoachNote(
        kind: CoachNoteKind.up,
        headline: '${r.name} goes up $when',
        detail: '${_moved(r, unit)}. You got $all $then$easy.',
      );
    }
    final easy = up.every((r) => r.next.feel != null)
        ? ', and you said it was easy'
        : '';
    final named = <String>[
      for (final r in up.take(_named))
        '${r.name} to ${r.next.weight?.label(unit)}',
    ];
    final rest = up.length - named.length;
    return CoachNote(
      kind: CoachNoteKind.up,
      headline: '${up.length} lifts go up $when',
      detail:
          '${_list(<String>[...named, if (rest > 0) '$rest more'])}. '
          'Each reached its reps on every set $then$easy.',
    );
  }

  /// A rise the lifter's own answer put off (decision 0014). Said, because
  /// every set was got and the weight is not going up, and nobody should have
  /// to work out why.
  static CoachNote? _held(
    List<_Reading> read,
    MassUnit unit, {
    required bool after,
  }) {
    final held = <_Reading>[
      for (final r in read)
        if (r.next.call == ProgressionCall.hold && r.next.feel != null) r,
    ];
    if (held.isEmpty) return null;
    final when = after ? 'next time' : 'today';
    final then = after ? 'today' : 'last time';
    if (held.length == 1) {
      final r = held.single;
      final n = r.next.sets.length;
      final all = n == 1
          ? 'the set of ${r.next.target}'
          : 'all $n sets of ${r.next.target}';
      return CoachNote(
        kind: CoachNoteKind.held,
        headline: '${r.name} stays at ${r.next.weight?.label(unit)} $when',
        detail: 'You got $all $then, and said it was all out.',
      );
    }
    final named = <String>[
      for (final r in held.take(_named))
        '${r.name} at ${r.next.weight?.label(unit)}',
    ];
    final rest = held.length - named.length;
    return CoachNote(
      kind: CoachNoteKind.held,
      headline: '${held.length} lifts stay where they are $when',
      detail:
          '${_list(<String>[...named, if (rest > 0) '$rest more'])}. '
          'Each reached its reps on every set $then, and you said it was '
          'all out.',
    );
  }

  static CoachNote? _close(
    List<_Reading> read,
    MassUnit unit, {
    required bool after,
  }) {
    _Reading? nearest;
    var fewest = closeBy + 1;
    for (final r in read) {
      final short = r.shortBy;
      if (short == null || short < 1 || short >= fewest) continue;
      nearest = r;
      fewest = short;
    }
    if (nearest == null) return null;
    final next = nearest.next;
    final n = next.sets.length;
    final all = n == 1
        ? 'The set of ${next.target}'
        : 'All $n sets of ${next.target}';
    return CoachNote(
      kind: CoachNoteKind.close,
      headline:
          '${nearest.name} is $fewest rep${fewest == 1 ? '' : 's'} '
          'from going up',
      detail:
          '${next.weight?.label(unit)} × ${next.lastReps.join(', ')} '
          '${after ? 'today' : 'last time'}. $all moves it up.',
    );
  }

  /// "62.5 kg, from 60 kg", or the weight alone when it did not change.
  static String _moved(_Reading r, MassUnit unit) {
    final w = r.next.weight?.label(unit);
    final f = r.next.from?.label(unit);
    return f == null ? '$w' : '$w, from $f';
  }

  static String _list(List<String> items) => switch (items.length) {
    0 => '',
    1 => items.single,
    _ => '${items.take(items.length - 1).join(', ')} and ${items.last}',
  };

  /// A movement in a session twice is one movement. The first asking stands.
  static List<AskedMovement> _distinct(List<AskedMovement> movements) {
    final seen = <String>{};
    return <AskedMovement>[
      for (final m in movements)
        if (seen.add(_key(m.name))) m,
    ];
  }

  static String _key(String name) => name.trim().toLowerCase();
}

/// What the log says about one movement of the session.
class _Reading {
  const _Reading(this.movement, this.next, this.stall);

  factory _Reading.of(
    AskedMovement m,
    List<Session> log,
    DateTime now,
    MassUnit unit,
  ) => _Reading(
    m,
    Progression.next(
      movement: m.name,
      sets: m.sets,
      repTarget: m.reps,
      log: log,
      now: now,
      equipment: m.equipment,
      unit: unit,
    ),
    _stallOf(log, m.name),
  );

  final AskedMovement movement;
  final NextSets next;
  final ({int sessions, TopSet bar})? stall;

  String get name => movement.name;

  /// The name as it reads in the middle of a sentence.
  String get plain => movement.name.toLowerCase();

  /// How many reps short of the weight going up, across every set asked for,
  /// or null when that is not the question (the weight is moving, or there is
  /// no target to be short of).
  int? get shortBy {
    final target = next.target;
    if (next.call != ProgressionCall.hold || target == null) return null;
    final best = <int>[...next.lastReps]..sort((a, b) => b.compareTo(a));
    var short = 0;
    for (var i = 0; i < next.sets.length; i++) {
      // A set not done is a whole set short, and that is not nearly.
      final reps = i < best.length ? best[i] : 0;
      if (reps < target) short += target - reps;
    }
    return short;
  }

  /// The stall, when the count has just reached one of
  /// [CoachNotes.stallAt].
  ///
  /// **The count is the plan screen's** (`SlotHistory.of`): sessions in a row
  /// whose top set did not beat the one before, by the rule a personal best
  /// uses. Two numbers for one fact would be two sources of it.
  ///
  /// **And not while the reps are still climbing.** The top set is the
  /// heaviest and the most reps at it, so 8, 8, 6 then 8, 8, 7 then 8, 8, 8 is
  /// the same top set three times and is exactly the progress the rule asks
  /// for. A lift doing more reps than when it last moved is on its way.
  static ({int sessions, TopSet bar})? _stallOf(
    List<Session> log,
    String movement,
  ) {
    final name = movement.trim().toLowerCase();
    final sessions = <Session>[
      for (final s in log)
        if (!s.isInProgress) s,
    ]..sort((a, b) => b.startedAt.compareTo(a.startedAt));

    final tops = <({TopSet top, int reps})>[];
    for (final session in sessions) {
      final top = TrainingStats.topSet(<Session>[session], movement);
      if (top == null) continue;
      var reps = 0;
      for (final e in session.exercises) {
        if (e.name.trim().toLowerCase() != name) continue;
        for (final s in e.workingSets) {
          if (s.weightKg > 0 && s.reps >= 1) reps += s.reps;
        }
      }
      tops.add((top: top, reps: reps));
    }

    var held = 0;
    while (held + 1 < tops.length &&
        !tops[held].top.beats(tops[held + 1].top)) {
      held++;
    }
    if (!CoachNotes.stallAt.contains(held)) return null;
    if (tops.first.reps > tops[held].reps) return null;
    return (sessions: held, bar: tops[held].top);
  }
}
