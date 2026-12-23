import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_lookup.dart';
import 'package:mgk_run/src/features/coaching/presentation/lookup_words.dart';

/// What the phone will answer when the server asks it for something.
///
/// The server checks what the model asked, and the bounds are its bounds. They
/// are written out again here, because an answer is what leaves the phone.
final DateTime today = DateTime(2026, 12, 23, 9);

Map<String, Object?> asks(String name, [Map<String, Object?>? arguments]) =>
    <String, Object?>{
      'name': name,
      'arguments': arguments ?? <String, Object?>{},
    };

CoachLookup? read(Object? raw) => CoachLookup.fromJson(raw);

void main() {
  test('the four are read, and written back exactly as they came', () {
    for (final raw in <Map<String, Object?>>[
      asks('get_run', <String, Object?>{'date': '2026-12-21'}),
      asks('list_runs', <String, Object?>{
        'from': '2026-12-14',
        'to': '2026-12-20',
      }),
      asks('get_week', <String, Object?>{'week': 5}),
      asks('get_records'),
    ]) {
      expect(read(raw)?.toJson(), raw);
    }
    expect(CoachLookup.names, <String>[
      'get_run',
      'list_runs',
      'get_week',
      'get_records',
    ]);
  });

  test('today and the first day of all are inside', () {
    for (final date in <String>['2026-12-23', '2000-01-01']) {
      expect(read(asks('get_run', <String, Object?>{'date': date})), isNotNull);
    }
  });

  test('a day after the phone\'s own is read, and written back unchanged', () {
    for (final raw in <Map<String, Object?>>[
      asks('get_run', <String, Object?>{'date': '2026-12-25'}),
      asks('list_runs', <String, Object?>{
        'from': '2026-12-21',
        'to': '2026-12-27',
      }),
      asks('list_runs', <String, Object?>{
        'from': '2026-12-25',
        'to': '2026-12-25',
      }),
    ]) {
      expect(read(raw)?.toJson(), raw);
    }
  });

  group('is not answered', () {
    final refused = <String, Object?>{
      'a name it does not know': asks('get_heart_rate'),
      'no name': <String, Object?>{'arguments': <String, Object?>{}},
      'no arguments': <String, Object?>{'name': 'get_records'},
      'something that is not a lookup': 'get_records',
      'an argument nobody asked for': asks('get_records', <String, Object?>{
        'with_routes': true,
      }),
      'one added to a date': asks('get_run', <String, Object?>{
        'date': '2026-12-21',
        'notes': true,
      }),
      'a day that is not one': asks('get_run', <String, Object?>{
        'date': '2026-02-31',
      }),
      'a date in another shape': asks('get_run', <String, Object?>{
        'date': '21/12/2026',
      }),
      'a date with a time on it': asks('get_run', <String, Object?>{
        'date': '2026-12-21T09:00:00',
      }),
      'before any run could be': asks('get_run', <String, Object?>{
        'date': '1999-12-31',
      }),
      'a range the wrong way round': asks('list_runs', <String, Object?>{
        'from': '2026-12-20',
        'to': '2026-12-14',
      }),
      'week 0': asks('get_week', <String, Object?>{'week': 0}),
      'week 106': asks('get_week', <String, Object?>{'week': 106}),
      'half a week': asks('get_week', <String, Object?>{'week': 2.5}),
      'a week as a word': asks('get_week', <String, Object?>{'week': '5'}),
    };
    for (final MapEntry(key: what, value: raw) in refused.entries) {
      test(what, () => expect(read(raw), isNull));
    }
  });

  test('a range is 93 days at the most, and week 105 the last', () {
    Object? range(String from) => read(
      asks('list_runs', <String, Object?>{'from': from, 'to': '2026-12-23'}),
    );
    expect(range('2026-09-22'), isNotNull, reason: '93 days');
    expect(range('2026-09-21'), isNull, reason: '94 days');
    expect(read(asks('get_week', <String, Object?>{'week': 105})), isNotNull);
  });

  group('a round', () {
    final run = asks('get_run', <String, Object?>{'date': '2026-12-21'});
    final week = asks('get_week', <String, Object?>{'week': 5});
    final records = asks('get_records');

    List<CoachLookup>? round(
      Object? raw, [
      List<List<CoachLookup>> answered = const <List<CoachLookup>>[],
    ]) => lookupRoundFrom(raw, answered: answered);

    test('is up to three', () {
      expect(round(<Object?>[run, week, records]), hasLength(3));
      expect(
        round(<Object?>[
          run,
          week,
          records,
          asks('get_week', <String, Object?>{'week': 6}),
        ]),
        isNull,
      );
      expect(round(<Object?>[]), isNull);
      expect(round('get_records'), isNull);
    });

    test('is all or nothing', () {
      expect(round(<Object?>[run, asks('get_route')]), isNull);
    });

    test('never asks twice for the same thing', () {
      expect(round(<Object?>[run, run]), isNull);
      expect(
        round(
          <Object?>[records],
          <List<CoachLookup>>[
            <CoachLookup>[const RecordsLookup()],
          ],
        ),
        isNull,
      );
    });

    test('is never the third', () {
      final had = <List<CoachLookup>>[
        <CoachLookup>[const WeekLookup(1)],
        <CoachLookup>[const WeekLookup(2)],
      ];
      expect(round(<Object?>[records], had.take(1).toList()), isNotNull);
      expect(round(<Object?>[records], had), isNull);
    });
  });

  test('a lookup printed by accident says nothing about when they ran', () {
    expect('${DayLookup(DateTime(2026, 12, 21))}', 'CoachLookup(get_run)');
  });

  group('in the runner\'s words', () {
    final all = <CoachLookup>[
      DayLookup(DateTime(2026, 12, 21)),
      RunsBetween(DateTime(2026, 12, 14), DateTime(2026, 12, 20)),
      const WeekLookup(5),
      const RecordsLookup(),
    ];

    test('while it looks', () {
      expect(
        lookingUpLine(all.take(1).toList(), today: today),
        'Looking up your running on Monday 21 December',
      );
      expect(
        lookingUpLine(all.take(3).toList(), today: today),
        'Looking up your running on Monday 21 December, your running from 14 to 20 '
        'December and week 5 of your plan',
      );
    });

    test('and afterwards', () {
      expect(
        lookedAtLine(all, today: today),
        'Looked at: your running on Monday 21 December, your running from 14 to 20 '
        'December, week 5 of your plan, your best times',
      );
    });

    test('a day, two months and two years', () {
      String? line(DateTime from, DateTime to) =>
          lookedAtLine(<CoachLookup>[RunsBetween(from, to)], today: today);
      final monday = DateTime(2026, 12, 14);
      expect(
        line(monday, monday),
        'Looked at: your running on Monday 14 December',
      );
      expect(
        line(DateTime(2026, 11, 28), DateTime(2026, 12, 3)),
        'Looked at: your running from 28 November to 3 December',
      );
      expect(
        line(DateTime(2025, 12, 28), DateTime(2026, 1, 3)),
        'Looked at: your running from 28 December 2025 to 3 January 2026',
      );
      expect(
        line(DateTime(2025, 12, 1), DateTime(2025, 12, 7)),
        'Looked at: your running from 1 to 7 December 2025',
      );
    });

    test('nothing looked up is no line', () {
      expect(lookingUpLine(const <CoachLookup>[], today: today), isNull);
      expect(lookedAtLine(const <CoachLookup>[], today: today), isNull);
    });
  });
}
