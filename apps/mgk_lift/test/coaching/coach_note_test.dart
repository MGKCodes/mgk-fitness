import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/coaching/domain/coach_note.dart';
import 'package:mgk_lift/src/features/planning/domain/slot_history.dart';
import 'package:mgk_lift/src/features/tracking/domain/progression.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';

const bench = 'Barbell Bench Press';
const row = 'Barbell Bent Over Row';
const curl = 'Dumbbell Bicep Curl';
final DateTime now = DateTime(2026, 12, 21, 18);

/// One movement of a session, as `kg x reps` pairs.
typedef Done = (String, List<(double, int)>);

/// A session [daysAgo] days before [now].
Session _did(int daysAgo, List<Done> movements, {bool open = false}) {
  final on = now.subtract(Duration(days: daysAgo));
  return Session(
    id: 'd$daysAgo',
    name: 'Push',
    startedAt: on,
    endedAt: open ? null : on.add(const Duration(hours: 1)),
    exercises: <SessionExercise>[
      for (final (i, (name, sets)) in movements.indexed)
        SessionExercise(
          id: 'e$daysAgo-$i',
          name: name,
          orderIndex: i,
          sets: <SessionSet>[
            for (final (j, (kg, reps)) in sets.indexed)
              SessionSet(
                id: 's$daysAgo-$i-$j',
                setNumber: j + 1,
                reps: reps,
                weightKg: kg,
                isCompleted: true,
              ),
          ],
        ),
    ],
  );
}

List<(double, int)> _sets(double kg, List<int> reps) => <(double, int)>[
  for (final r in reps) (kg, r),
];

const AskedMovement askedBench = AskedMovement(
  bench,
  sets: 3,
  reps: 8,
  equipment: 'Barbell',
);
const AskedMovement askedRow = AskedMovement(
  row,
  sets: 3,
  reps: 8,
  equipment: 'Barbell',
);
const AskedMovement askedCurl = AskedMovement(
  curl,
  sets: 3,
  reps: 10,
  equipment: 'Dumbbell',
);

CoachNote? _before(
  List<Session> log, [
  List<AskedMovement> movements = const <AskedMovement>[askedBench],
]) => CoachNotes.before(movements: movements, log: log, now: now);

void main() {
  group('before a session', () {
    test('nothing to go on says nothing', () {
      expect(_before(const <Session>[]), isNull);
      expect(
        CoachNotes.before(
          movements: const <AskedMovement>[],
          log: const <Session>[],
          now: now,
        ),
        isNull,
      );
    });

    test('a weight that holds, well short of its reps, says nothing', () {
      final note = _before(<Session>[
        _did(3, <Done>[
          (bench, _sets(60, <int>[8, 6, 5])),
        ]),
      ]);
      expect(note, isNull);
    });

    test('a weight going up is said, with what earned it', () {
      final note = _before(<Session>[
        _did(7, <Done>[
          (bench, _sets(57.5, <int>[8, 8, 8])),
        ]),
        _did(3, <Done>[
          (bench, _sets(60, <int>[8, 8, 8])),
        ]),
      ])!;
      expect(note.kind, CoachNoteKind.up);
      expect(note.headline, 'Barbell Bench Press goes up today');
      expect(
        note.detail,
        '62.5 kg, from 60 kg. You got all 3 sets of 8 last time.',
      );
      // Good news needs no conversation.
      expect(note.ask, isNull);
    });

    test('the weight in the note is the weight the session opens with', () {
      final log = <Session>[
        _did(7, <Done>[
          (bench, _sets(57.5, <int>[8, 8, 8])),
        ]),
        _did(3, <Done>[
          (bench, _sets(60, <int>[8, 8, 8])),
        ]),
      ];
      final opens = Progression.next(
        movement: bench,
        sets: 3,
        repTarget: 8,
        log: log,
        now: now,
        equipment: 'Barbell',
      );
      expect(_before(log)!.detail, startsWith('${opens.weight!.kilograms} kg'));
    });

    test('several going up are counted and named', () {
      final note = _before(
        <Session>[
          _did(3, <Done>[
            (bench, _sets(60, <int>[8, 8, 8])),
            (row, _sets(50, <int>[8, 8, 8])),
            (curl, _sets(12, <int>[10, 7, 6])),
          ]),
        ],
        const <AskedMovement>[askedBench, askedRow, askedCurl],
      )!;
      expect(note.headline, '2 lifts go up today');
      expect(
        note.detail,
        'Barbell Bench Press to 62.5 kg and Barbell Bent Over Row to '
        '52.5 kg. Each reached its reps on every set last time.',
      );
    });

    test('one rep short is said as nearly there', () {
      final note = _before(<Session>[
        _did(3, <Done>[
          (bench, _sets(60, <int>[8, 8, 7])),
        ]),
      ])!;
      expect(note.kind, CoachNoteKind.close);
      expect(note.headline, 'Barbell Bench Press is 1 rep from going up');
      expect(
        note.detail,
        '60 kg × 8, 8, 7 last time. All 3 sets of 8 moves it up.',
      );
    });

    test(
      'three reps short is not nearly, and a set not done is a set short',
      () {
        expect(
          _before(<Session>[
            _did(3, <Done>[
              (bench, _sets(60, <int>[8, 7, 6])),
            ]),
          ]),
          isNull,
        );
        expect(
          _before(<Session>[
            _did(3, <Done>[
              (bench, _sets(60, <int>[8, 8])),
            ]),
          ]),
          isNull,
        );
      },
    );

    test('the nearest of several is the one said', () {
      final note = _before(
        <Session>[
          _did(3, <Done>[
            (bench, _sets(60, <int>[8, 7, 7])),
            (row, _sets(50, <int>[8, 8, 7])),
          ]),
        ],
        const <AskedMovement>[askedBench, askedRow],
      )!;
      expect(note.headline, startsWith(row));
    });

    test('weeks away opens a step lighter and offers the conversation', () {
      final note = _before(<Session>[
        _did(49, <Done>[
          (bench, _sets(57.5, <int>[8, 8, 8])),
        ]),
        _did(42, <Done>[
          (bench, _sets(60, <int>[8, 8, 8])),
        ]),
      ])!;
      expect(note.kind, CoachNoteKind.returning);
      expect(note.headline, 'Barbell Bench Press opens a step lighter');
      expect(note.detail, '57.5 kg, from 60 kg. 6 weeks since you did it.');
      expect(
        note.ask,
        'I am coming back to barbell bench press after 6 weeks. '
        'How should I ease back in?',
      );
    });

    test('a whole session back after weeks is one note, not one per lift', () {
      final note = _before(
        <Session>[
          _did(49, <Done>[
            (bench, _sets(57.5, <int>[8, 8, 8])),
            (row, _sets(47.5, <int>[8, 8, 8])),
          ]),
          _did(35, <Done>[
            (bench, _sets(60, <int>[8, 8, 8])),
            (row, _sets(50, <int>[8, 8, 8])),
          ]),
        ],
        const <AskedMovement>[askedBench, askedRow],
      )!;
      expect(note.headline, '2 lifts open a step lighter');
      expect(
        note.detail,
        'Barbell Bench Press and Barbell Bent Over Row. '
        '5 weeks since you did them.',
      );
      expect(note.ask, startsWith('I am back after 5 weeks away.'));
    });

    test('a weight coming down is said, and why', () {
      final note = _before(<Session>[
        _did(14, <Done>[
          (bench, _sets(57.5, <int>[8, 8, 8])),
        ]),
        _did(7, <Done>[
          (bench, _sets(60, <int>[6, 5, 5])),
        ]),
        _did(3, <Done>[
          (bench, _sets(60, <int>[6, 5, 4])),
        ]),
      ])!;
      expect(note.kind, CoachNoteKind.back);
      expect(note.headline, 'Barbell Bench Press comes down today');
      expect(
        note.detail,
        '57.5 kg, from 60 kg. The first set came up short twice running.',
      );
      expect(note.ask, contains('coming down to 57.5 kg'));
    });
  });

  group('a lift that has stopped', () {
    /// Four sessions at 60 kg, none past 8, 7, 6.
    List<Session> stuck({List<int> latest = const <int>[8, 7, 6]}) => <Session>[
      _did(24, <Done>[
        (bench, _sets(60, <int>[8, 7, 6])),
      ]),
      _did(17, <Done>[
        (bench, _sets(60, <int>[8, 7, 6])),
      ]),
      _did(10, <Done>[
        (bench, _sets(60, <int>[8, 6, 6])),
      ]),
      _did(3, <Done>[(bench, _sets(60, latest))]),
    ];

    test('is said at three sessions, with the set to beat', () {
      final note = _before(stuck())!;
      expect(note.kind, CoachNoteKind.stalled);
      expect(note.headline, 'Barbell Bench Press has not moved in 3 sessions');
      expect(note.detail, 'The set to beat is still 60 kg × 8.');
      expect(
        note.ask,
        'My barbell bench press has not moved in 3 sessions. '
        'What should I change?',
      );
    });

    test('counts what the plan screen counts', () {
      expect(SlotHistory.of(stuck(), bench)!.sessionsAtSameTop, 3);
    });

    test('is not said at four or five', () {
      final four = <Session>[
        _did(31, <Done>[
          (bench, _sets(60, <int>[8, 7, 6])),
        ]),
        ...stuck(),
      ];
      expect(SlotHistory.of(four, bench)!.sessionsAtSameTop, 4);
      expect(_before(four), isNull);
    });

    test('is said again at six', () {
      final six = <Session>[
        _did(45, <Done>[
          (bench, _sets(60, <int>[8, 7, 6])),
        ]),
        _did(38, <Done>[
          (bench, _sets(60, <int>[8, 7, 6])),
        ]),
        _did(31, <Done>[
          (bench, _sets(60, <int>[8, 7, 6])),
        ]),
        ...stuck(),
      ];
      expect(_before(six)!.headline, endsWith('has not moved in 6 sessions'));
    });

    test('is not said while the later sets are still climbing', () {
      // The same top set four times, and exactly the progress the rule asks
      // for: this is the nearly note, not a stall.
      final note = _before(<Session>[
        _did(24, <Done>[
          (bench, _sets(60, <int>[8, 6, 5])),
        ]),
        _did(17, <Done>[
          (bench, _sets(60, <int>[8, 7, 5])),
        ]),
        _did(10, <Done>[
          (bench, _sets(60, <int>[8, 7, 6])),
        ]),
        _did(3, <Done>[
          (bench, _sets(60, <int>[8, 8, 7])),
        ]),
      ])!;
      expect(note.kind, CoachNoteKind.close);
    });

    test('comes before a weight going up elsewhere in the session', () {
      final log = <Session>[
        for (final s in stuck())
          Session(
            id: s.id,
            name: s.name,
            startedAt: s.startedAt,
            endedAt: s.endedAt,
            exercises: <SessionExercise>[
              ...s.exercises,
              ..._did(0, <Done>[
                (row, _sets(50, <int>[8, 8, 8])),
              ]).exercises,
            ],
          ),
      ];
      final note = _before(log, const <AskedMovement>[askedRow, askedBench])!;
      expect(note.kind, CoachNoteKind.stalled);
    });
  });

  group('after a session', () {
    test('says what the next one opens with', () {
      final today = _did(0, <Done>[
        (bench, _sets(60, <int>[8, 8, 8])),
      ]);
      final note = CoachNotes.after(
        session: today,
        log: <Session>[
          _did(7, <Done>[
            (bench, _sets(57.5, <int>[8, 8, 8])),
          ]),
        ],
        movements: const <AskedMovement>[askedBench],
      )!;
      expect(note.headline, 'Barbell Bench Press goes up next time');
      expect(
        note.detail,
        '62.5 kg, from 60 kg. You got all 3 sets of 8 today.',
      );
    });

    test('is the same whether the log already holds the session or not', () {
      final today = _did(0, <Done>[
        (bench, _sets(60, <int>[8, 8, 7])),
      ]);
      final before = <Session>[
        _did(7, <Done>[
          (bench, _sets(60, <int>[8, 7, 7])),
        ]),
      ];
      final a = CoachNotes.after(
        session: today,
        log: before,
        movements: const <AskedMovement>[askedBench],
      )!;
      final b = CoachNotes.after(
        session: today,
        log: <Session>[today, ...before],
        movements: const <AskedMovement>[askedBench],
      )!;
      expect(a.headline, 'Barbell Bench Press is 1 rep from going up');
      expect(a.detail, '60 kg × 8, 8, 7 today. All 3 sets of 8 moves it up.');
      expect(b.headline, a.headline);
      expect(b.detail, a.detail);
    });

    test('a movement left unticked is not spoken about', () {
      final today = _did(0, <Done>[
        (row, _sets(50, <int>[8, 6, 5])),
      ]);
      final note = CoachNotes.after(
        session: today,
        log: <Session>[
          _did(7, <Done>[
            (bench, _sets(60, <int>[8, 8, 8])),
          ]),
        ],
        movements: const <AskedMovement>[askedBench, askedRow],
      );
      expect(note, isNull);
    });

    test('a movement the workout did not ask for is read as it was done', () {
      final today = _did(0, <Done>[
        (curl, _sets(20, <int>[10, 10, 10])),
      ]);
      final note = CoachNotes.after(
        session: today,
        log: <Session>[
          _did(7, <Done>[
            (curl, _sets(18, <int>[10, 10, 10])),
          ]),
        ],
        equipmentOf: (_) => 'Dumbbell',
      )!;
      expect(note.headline, 'Dumbbell Bicep Curl goes up next time');
      expect(note.detail, startsWith('22 kg, from 20 kg.'));
    });

    test('an open session has no after', () {
      final open = _did(0, <Done>[
        (bench, _sets(60, <int>[8, 8, 8])),
      ], open: true);
      expect(CoachNotes.after(session: open, log: const <Session>[]), isNull);
    });

    test('a weight coming down next time says so', () {
      final today = _did(0, <Done>[
        (bench, _sets(60, <int>[6, 5, 4])),
      ]);
      final note = CoachNotes.after(
        session: today,
        log: <Session>[
          _did(14, <Done>[
            (bench, _sets(57.5, <int>[8, 8, 8])),
          ]),
          _did(7, <Done>[
            (bench, _sets(60, <int>[6, 5, 5])),
          ]),
        ],
        movements: const <AskedMovement>[askedBench],
      )!;
      expect(note.headline, 'Barbell Bench Press comes down next time');
      expect(
        note.detail,
        '57.5 kg, from 60 kg. The first set came up short for the second '
        'session running.',
      );
    });
  });
}
